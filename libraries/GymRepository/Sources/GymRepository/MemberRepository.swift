import Foundation
import GymModels
import GymStorage
import GymServices

public enum MemberError: Error, Equatable, Sendable {
    case nameRequired
    case invalidFee
    case notFound
    /// The chosen start isn't the start of one of the member's billing cycles.
    case invalidEffectiveMonth
    /// The change would re-bill a cycle that already has payments. Start it from a later cycle.
    case billPaid
}

/// What the Add member form collects. Fees are per billing cycle, in whole rupees.
public struct NewMember: Sendable {
    public var name: String
    public var phone: String
    public var notes: String?
    public var joinedOn: Double
    public var billingCycle: BillingCycle
    public var fee: MemberFee
    /// The chosen plan, or nil for custom fees.
    public var planId: String?
    /// For a plan change: the first month of the billing cycle it starts from ("yyyy-MM"), or nil for the current month.
    public var effectiveMonth: String?
    /// For a plan change: why it is happening, and who is making it.
    public var changeReason: String?
    public var changedBy: String?

    public init(
        name: String,
        phone: String = "",
        notes: String? = nil,
        joinedOn: Double = Date().timeIntervalSince1970,
        billingCycle: BillingCycle = .monthly,
        fee: MemberFee = MemberFee(),
        planId: String? = nil,
        effectiveMonth: String? = nil,
        changeReason: String? = nil,
        changedBy: String? = nil
    ) {
        self.name = name
        self.phone = phone
        self.notes = notes
        self.joinedOn = joinedOn
        self.billingCycle = billingCycle
        self.fee = fee
        self.planId = planId
        self.effectiveMonth = effectiveMonth
        self.changeReason = changeReason
        self.changedBy = changedBy
    }
}

public protocol MemberRepositoryProtocol: Sendable {
    func members() async throws -> [Member]
    @discardableResult
    func addMember(_ details: NewMember) async throws -> Member
    /// Replaces the editable fields of an existing member. Status and creation time are kept.
    @discardableResult
    func updateMember(id: String, _ details: NewMember) async throws -> Member
    func setStatus(id: String, _ status: MemberStatus) async throws
    /// The member's plan and fees month by month, oldest first. A month with no entry continues the one before it.
    func planHistory(memberId: String) async throws -> [MemberPlanHistory]
    /// Soft delete: the member is marked deleted, not removed.
    func deleteMember(id: String) async throws
}

public extension MemberRepositoryProtocol {
    @discardableResult
    func addMember(name: String, phone: String, notes: String?) async throws -> Member {
        try await addMember(NewMember(name: name, phone: phone, notes: notes))
    }
}

/// Offline-first: reads and writes go to local SQLite. Firestore sync will be layered on later.
public final class MemberRepository: MemberRepositoryProtocol {
    private let storage: any MemberStorageProtocol
    private let gymId: String

    private let planStorage: any MembershipPlanStorageProtocol
    private let historyStorage: any MemberPlanHistoryStorageProtocol
    private let sync: any MemberSyncing
    /// Used only to refuse a plan change that would re-bill a paid cycle. Without them the check is skipped.
    private let paymentStorage: (any PaymentStorageProtocol)?
    private let discountStorage: (any MemberDiscountStorageProtocol)?
    private let adjustmentStorage: (any MemberBillAdjustmentStorageProtocol)?

    public init(
        storage: any MemberStorageProtocol,
        planStorage: any MembershipPlanStorageProtocol,
        historyStorage: any MemberPlanHistoryStorageProtocol,
        gymId: String,
        sync: any MemberSyncing = NoOpMemberSync(),
        paymentStorage: (any PaymentStorageProtocol)? = nil,
        discountStorage: (any MemberDiscountStorageProtocol)? = nil,
        adjustmentStorage: (any MemberBillAdjustmentStorageProtocol)? = nil
    ) {
        self.storage = storage
        self.planStorage = planStorage
        self.historyStorage = historyStorage
        self.gymId = gymId
        self.sync = sync
        self.paymentStorage = paymentStorage
        self.discountStorage = discountStorage
        self.adjustmentStorage = adjustmentStorage
    }

    public func planHistory(memberId: String) async throws -> [MemberPlanHistory] {
        try await historyStorage.getHistory(memberId: memberId)
    }

    public func members() async throws -> [Member] {
        try await storage.getMembers(gymId: gymId)
    }

    public func addMember(_ details: NewMember) async throws -> Member {
        let cleaned = try validated(details)
        let member = Member(
            gymId: gymId,
            name: cleaned.name,
            phone: cleaned.phone,
            joinedOn: cleaned.joinedOn,
            notes: cleaned.notes,
            billingCycle: cleaned.billingCycle,
            fee: cleaned.fee,
            planId: cleaned.planId
        )
        try await storage.saveMember(member)
        try await recordPlan(of: member)
        sync.push(member)
        return member
    }

    public func updateMember(id: String, _ details: NewMember) async throws -> Member {
        let cleaned = try validated(details)
        guard var member = try await storage.getMember(id: id), !member.isDeleted else { throw MemberError.notFound }
        let before = member
        member.name = cleaned.name
        member.phone = cleaned.phone
        member.joinedOn = cleaned.joinedOn
        member.notes = cleaned.notes
        member.billingCycle = cleaned.billingCycle
        let planChanged = member.planId != cleaned.planId || member.fee != cleaned.fee || member.billingCycle != cleaned.billingCycle
        member.fee = cleaned.fee
        member.planId = cleaned.planId
        member.updatedAt = Date().timeIntervalSince1970
        var entry: MemberPlanHistory?
        if planChanged {
            let planEntry = try await planChangeEntry(for: member, before: before, details: cleaned)
            try await ensurePlanChangeAllowed(member: member, adding: planEntry, discounts: try await endedDiscounts(for: member.id, from: planEntry.month))
            entry = planEntry
        }
        try await storage.saveMember(member)
        if let entry {
            try await historyStorage.saveEntry(entry)
            // A discount belongs to the plan it was given on, so it stops where the new plan starts. Add it again if it still applies.
            if let discountStorage {
                let now = Date().timeIntervalSince1970
                let old = try await discountStorage.getDiscounts(memberId: member.id)
                for var discount in endedDiscounts(for: member.id, from: entry.month, among: old) {
                    discount.updatedAt = now
                    try await discountStorage.saveDiscount(discount)
                }
            }
        }
        sync.push(member)
        return member
    }

    public func setStatus(id: String, _ status: MemberStatus) async throws {
        guard var member = try await storage.getMember(id: id), !member.isDeleted else { throw MemberError.notFound }
        member.status = status
        member.updatedAt = Date().timeIntervalSince1970
        try await storage.saveMember(member)
        sync.push(member)
    }

    /// A new history entry for a plan change. Each change is its own entry, so earlier ones stay as the audit trail.
    /// It starts from `details.effectiveMonth`, which must begin one of the member's billing cycles, or from this month.
    private func planChangeEntry(for member: Member, before: Member, details: NewMember) async throws -> MemberPlanHistory {
        var month = MemberPlanHistory.monthKey(for: Date().timeIntervalSince1970)
        if let effective = details.effectiveMonth {
            let starts = DuesCalculator.cycleChoices(
                member: before,
                history: try await historyStorage.getHistory(memberId: member.id),
                adjustments: try await adjustmentStorage?.getAdjustments(memberId: member.id) ?? [],
                now: Date().timeIntervalSince1970
            ).map { $0.startMonth }
            guard starts.contains(effective) else { throw MemberError.invalidEffectiveMonth }
            month = effective
        }
        var planName: String?
        if let planId = member.planId, let plan = try await planStorage.getPlan(id: planId) { planName = plan.name }
        let reason = details.changeReason?.trimmingCharacters(in: .whitespacesAndNewlines)
        return MemberPlanHistory(
            id: UUID().uuidString,
            gymId: gymId,
            memberId: member.id,
            month: month,
            planId: member.planId,
            planName: planName,
            billingCycle: member.billingCycle,
            fee: member.fee,
            reason: (reason?.isEmpty ?? true) ? nil : reason,
            changedBy: details.changedBy
        )
    }

    /// The member's discounts as they are once a plan starting in `month` replaces the old one. Discounts that began
    /// earlier end the month before; ones that start in or after `month` are removed.
    private func endedDiscounts(for memberId: String, from month: String, among discounts: [MemberDiscount]) -> [MemberDiscount] {
        discounts.compactMap { discount in
            guard !discount.isDeleted, discount.toMonth == nil || (discount.toMonth ?? "") >= month else { return nil }
            var changed = discount
            if discount.fromMonth >= month {
                changed.deletedAt = Date().timeIntervalSince1970
            } else {
                changed.toMonth = MemberDiscount.month(before: month)
            }
            return changed
        }
    }

    /// Same, read from storage: the full list after the change, for the paid-bill check.
    private func endedDiscounts(for memberId: String, from month: String) async throws -> [MemberDiscount]? {
        guard let discountStorage else { return nil }
        let all = try await discountStorage.getDiscounts(memberId: memberId)
        let changed = endedDiscounts(for: memberId, from: month, among: all)
        return all.filter { discount in !changed.contains { $0.id == discount.id } } + changed.filter { !$0.isDeleted }
    }

    /// A bill with payments keeps the plan it was paid on.
    private func ensurePlanChangeAllowed(member: Member, adding entry: MemberPlanHistory, discounts newDiscounts: [MemberDiscount]?) async throws {
        guard let paymentStorage, let discountStorage, let adjustmentStorage else { return }
        let history = try await historyStorage.getHistory(memberId: member.id)
        let touches = DuesCalculator.planChangeTouchesPaidCycle(
            member: member,
            oldHistory: history,
            newHistory: history + [entry],
            discounts: try await discountStorage.getDiscounts(memberId: member.id),
            newDiscounts: newDiscounts,
            adjustments: try await adjustmentStorage.getAdjustments(memberId: member.id),
            payments: try await paymentStorage.getPayments(memberId: member.id),
            now: Date().timeIntervalSince1970
        )
        if touches { throw MemberError.billPaid }
    }

    /// Writes this month's history entry with the plan name and fees as they are now.
    /// Later plan edits don't touch it, so past months keep what the member was really charged.
    private func recordPlan(of member: Member) async throws {
        var planName: String?
        if let planId = member.planId, let plan = try await planStorage.getPlan(id: planId) { planName = plan.name }
        let entry = MemberPlanHistory(
            gymId: gymId,
            memberId: member.id,
            month: MemberPlanHistory.monthKey(for: Date().timeIntervalSince1970),
            planId: member.planId,
            planName: planName,
            billingCycle: member.billingCycle,
            fee: member.fee
        )
        try await historyStorage.saveEntry(entry)
    }

    /// Trims text and rejects a blank name or a negative fee. Blank notes become nil.
    private func validated(_ details: NewMember) throws -> NewMember {
        var cleaned = details
        cleaned.name = details.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.name.isEmpty else { throw MemberError.nameRequired }
        guard details.fee.cardio >= 0, details.fee.strength >= 0, details.fee.personal >= 0 else {
            throw MemberError.invalidFee
        }
        cleaned.phone = details.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = details.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.notes = (trimmedNotes?.isEmpty ?? true) ? nil : trimmedNotes
        return cleaned
    }

    public func deleteMember(id: String) async throws {
        try await storage.markAsDeleted(id: id)
        if let deleted = try await storage.getMember(id: id) { sync.push(deleted) }
    }
}
