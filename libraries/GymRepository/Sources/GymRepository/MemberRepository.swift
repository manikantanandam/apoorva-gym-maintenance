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
    /// The chosen plan doesn't exist or was deleted.
    case planNotFound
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
    /// Puts the member on `planId` from the billing cycle starting in `fromMonth`, until their next plan entry. Offers are
    /// kept. Refused when the plan's months would run over a cycle that already has a payment.
    func setPlan(memberId: String, planId: String, fromMonth: String, reason: String?, changedBy: String?) async throws
    /// Pauses the member from the billing cycle starting in `fromMonth`: nothing is billed until their next plan entry.
    /// Refused on a paid cycle.
    func pause(memberId: String, fromMonth: String, reason: String?, changedBy: String?) async throws
    /// Puts the member on `planId` (nil pauses them) from `fromMonth`, replacing the plan on every later unpaid cycle too.
    /// Cycles with a payment are never changed.
    func setPlanForUnpaid(memberId: String, planId: String?, fromMonth: String, reason: String?, changedBy: String?) async throws
}

public extension MemberRepositoryProtocol {
    @discardableResult
    func addMember(name: String, phone: String, notes: String?) async throws -> Member {
        try await addMember(NewMember(name: name, phone: phone, notes: notes))
    }
}

/// Offline-first: reads and writes go to local SQLite. Firestore sync happens in the storage layer (`SyncEngine`).
public final class MemberRepository: MemberRepositoryProtocol {
    private let storage: any MemberStorageProtocol
    private let gymId: String

    private let planStorage: any MembershipPlanStorageProtocol
    private let historyStorage: any MemberPlanHistoryStorageProtocol
    /// Used only to refuse a plan change that would re-bill a paid cycle. Without them the check is skipped.
    private let paymentStorage: (any PaymentStorageProtocol)?
    private let discountStorage: (any MemberDiscountStorageProtocol)?
    private let adjustmentStorage: (any MemberBillAdjustmentStorageProtocol)?

    public init(
        storage: any MemberStorageProtocol,
        planStorage: any MembershipPlanStorageProtocol,
        historyStorage: any MemberPlanHistoryStorageProtocol,
        gymId: String,
        paymentStorage: (any PaymentStorageProtocol)? = nil,
        discountStorage: (any MemberDiscountStorageProtocol)? = nil,
        adjustmentStorage: (any MemberBillAdjustmentStorageProtocol)? = nil
    ) {
        self.storage = storage
        self.planStorage = planStorage
        self.historyStorage = historyStorage
        self.gymId = gymId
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
        // An effective month with nothing else changed restarts the same plan from that cycle.
        let planChanged = member.planId != cleaned.planId || member.fee != cleaned.fee || member.billingCycle != cleaned.billingCycle || cleaned.effectiveMonth != nil
        member.fee = cleaned.fee
        member.planId = cleaned.planId
        member.updatedAt = Date().timeIntervalSince1970
        var entry: MemberPlanHistory?
        if planChanged {
            let planEntry = try await planChangeEntry(for: member, before: before, details: cleaned)
            try await ensurePlanChangeAllowed(member: member, adding: [planEntry], discounts: try await endedDiscounts(for: member.id, from: planEntry.month))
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
        return member
    }

    public func setPlan(memberId: String, planId: String, fromMonth: String, reason: String?, changedBy: String?) async throws {
        try await writePlan(memberId: memberId, planId: planId, fromMonth: fromMonth, throughUnpaid: false, reason: reason, changedBy: changedBy)
    }

    public func pause(memberId: String, fromMonth: String, reason: String?, changedBy: String?) async throws {
        try await writePlan(memberId: memberId, planId: nil, fromMonth: fromMonth, throughUnpaid: false, reason: reason, changedBy: changedBy)
    }

    public func setPlanForUnpaid(memberId: String, planId: String?, fromMonth: String, reason: String?, changedBy: String?) async throws {
        try await writePlan(memberId: memberId, planId: planId, fromMonth: fromMonth, throughUnpaid: true, reason: reason, changedBy: changedBy)
    }

    /// Writes the plan (or a pause, when `planId` is nil) from `fromMonth`. With `throughUnpaid`, later entries that sit
    /// on unpaid cycles are replaced by the same plan too, so one save fixes every unpaid cycle from there on.
    private func writePlan(memberId: String, planId: String?, fromMonth: String, throughUnpaid: Bool, reason: String?, changedBy: String?) async throws {
        guard var member = try await storage.getMember(id: memberId), !member.isDeleted else { throw MemberError.notFound }
        var plan: MembershipPlan?
        if let planId {
            guard let found = try await planStorage.getPlan(id: planId), !found.isDeleted else { throw MemberError.planNotFound }
            plan = found
        }
        let history = try await historyStorage.getHistory(memberId: memberId)
        let now = Date().timeIntervalSince1970
        let adjustments = try await adjustmentStorage?.getAdjustments(memberId: memberId) ?? []
        let boundaries = DuesCalculator.cycleChoices(member: member, history: history, adjustments: adjustments, now: now).map { $0.startMonth }
        guard boundaries.contains(fromMonth) else { throw MemberError.invalidEffectiveMonth }
        var firstPaid: String?
        if let paymentStorage, let discountStorage {
            let discounts = try await discountStorage.getDiscounts(memberId: memberId)
            let payments = try await paymentStorage.getPayments(memberId: memberId)
            // The plan's whole length must clear every paid cycle, not only the first one. A pause is one month at a time.
            let open = DuesCalculator.startChoices(
                member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments,
                cycleMonths: plan?.billingCycle.months ?? 1, now: now
            ).map { $0.startMonth }
            guard open.contains(fromMonth) else { throw MemberError.billPaid }
            firstPaid = DuesCalculator.cycleChoices(member: member, history: history, adjustments: adjustments, discounts: discounts, payments: payments, now: now)
                .first { $0.isPaid && $0.startMonth > fromMonth }?.startMonth
        }
        let trimmedReason = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
        func entry(at month: String) -> MemberPlanHistory {
            MemberPlanHistory(
                id: UUID().uuidString, gymId: gymId, memberId: memberId, month: month,
                planId: plan?.id, planName: plan?.name, billingCycle: plan?.billingCycle ?? .monthly, fee: plan?.fee ?? MemberFee(),
                reason: (trimmedReason?.isEmpty ?? true) ? nil : trimmedReason, changedBy: changedBy, isPaused: plan == nil
            )
        }
        var entries = [entry(at: fromMonth)]
        if throughUnpaid {
            // A newer entry in the same month wins, so these replace the old ones without deleting anything.
            let later = Set(history.map { $0.month }).filter { $0 > fromMonth && (firstPaid == nil || $0 < (firstPaid ?? "")) }
            entries += later.sorted().map { entry(at: $0) }
        }
        try await ensurePlanChangeAllowed(member: member, adding: entries, discounts: nil)
        for item in entries { try await historyStorage.saveEntry(item) }
        // Only a plan in force now lives on the member; filling an earlier cycle or pausing leaves it alone.
        let latest = (history + entries).max { ($0.month, $0.createdAt) < ($1.month, $1.createdAt) }
        let isLatest = latest.map { last in entries.contains { $0.id == last.id } } ?? false
        if let plan, isLatest {
            member.planId = plan.id
            member.fee = plan.fee
            member.billingCycle = plan.billingCycle
            member.updatedAt = now
            try await storage.saveMember(member)
        }
    }

    public func setStatus(id: String, _ status: MemberStatus) async throws {
        guard var member = try await storage.getMember(id: id), !member.isDeleted else { throw MemberError.notFound }
        member.status = status
        member.updatedAt = Date().timeIntervalSince1970
        try await storage.saveMember(member)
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
    private func ensurePlanChangeAllowed(member: Member, adding entries: [MemberPlanHistory], discounts newDiscounts: [MemberDiscount]?) async throws {
        guard let paymentStorage, let discountStorage, let adjustmentStorage else { return }
        let history = try await historyStorage.getHistory(memberId: member.id)
        let touches = DuesCalculator.planChangeTouchesPaidCycle(
            member: member,
            oldHistory: history,
            newHistory: history + entries,
            discounts: try await discountStorage.getDiscounts(memberId: member.id),
            newDiscounts: newDiscounts,
            adjustments: try await adjustmentStorage.getAdjustments(memberId: member.id),
            payments: try await paymentStorage.getPayments(memberId: member.id),
            now: Date().timeIntervalSince1970
        )
        if touches { throw MemberError.billPaid }
    }

    /// Writes the joining month's history entry with the plan name and fees as they are now.
    /// Later plan edits don't touch it, so past months keep what the member was really charged.
    private func recordPlan(of member: Member) async throws {
        var planName: String?
        if let planId = member.planId, let plan = try await planStorage.getPlan(id: planId) { planName = plan.name }
        let entry = MemberPlanHistory(
            gymId: gymId,
            memberId: member.id,
            // From the joining month, so every cycle since the member joined has a plan of its own.
            month: MemberPlanHistory.monthKey(for: member.joinedOn),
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
    }
}
