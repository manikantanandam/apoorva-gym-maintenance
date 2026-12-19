import Foundation
import GymModels
import GymStorage
import GymServices

public enum MemberError: Error, Equatable, Sendable {
    case nameRequired
    case invalidFee
    case notFound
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

    public init(
        name: String,
        phone: String = "",
        notes: String? = nil,
        joinedOn: Double = Date().timeIntervalSince1970,
        billingCycle: BillingCycle = .monthly,
        fee: MemberFee = MemberFee(),
        planId: String? = nil
    ) {
        self.name = name
        self.phone = phone
        self.notes = notes
        self.joinedOn = joinedOn
        self.billingCycle = billingCycle
        self.fee = fee
        self.planId = planId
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

    public init(
        storage: any MemberStorageProtocol,
        planStorage: any MembershipPlanStorageProtocol,
        historyStorage: any MemberPlanHistoryStorageProtocol,
        gymId: String,
        sync: any MemberSyncing = NoOpMemberSync()
    ) {
        self.storage = storage
        self.planStorage = planStorage
        self.historyStorage = historyStorage
        self.gymId = gymId
        self.sync = sync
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
        member.name = cleaned.name
        member.phone = cleaned.phone
        member.joinedOn = cleaned.joinedOn
        member.notes = cleaned.notes
        member.billingCycle = cleaned.billingCycle
        let planChanged = member.planId != cleaned.planId || member.fee != cleaned.fee || member.billingCycle != cleaned.billingCycle
        member.fee = cleaned.fee
        member.planId = cleaned.planId
        member.updatedAt = Date().timeIntervalSince1970
        try await storage.saveMember(member)
        if planChanged { try await recordPlan(of: member) }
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
