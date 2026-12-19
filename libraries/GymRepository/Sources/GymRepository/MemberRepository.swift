import Foundation
import GymModels
import GymStorage
import GymServices

public enum MemberError: Error, Equatable, Sendable {
    case nameRequired
    case invalidFee
}

/// What the Add member form collects. Fees are per billing cycle, in paise.
public struct NewMember: Sendable {
    public var name: String
    public var phone: String
    public var notes: String?
    public var joinedOn: Double
    public var billingCycle: BillingCycle
    public var fee: MemberFee

    public init(
        name: String,
        phone: String = "",
        notes: String? = nil,
        joinedOn: Double = Date().timeIntervalSince1970,
        billingCycle: BillingCycle = .monthly,
        fee: MemberFee = MemberFee()
    ) {
        self.name = name
        self.phone = phone
        self.notes = notes
        self.joinedOn = joinedOn
        self.billingCycle = billingCycle
        self.fee = fee
    }
}

public protocol MemberRepositoryProtocol: Sendable {
    func members() async throws -> [Member]
    @discardableResult
    func addMember(_ details: NewMember) async throws -> Member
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

    private let sync: any MemberSyncing

    public init(storage: any MemberStorageProtocol, gymId: String, sync: any MemberSyncing = NoOpMemberSync()) {
        self.storage = storage
        self.gymId = gymId
        self.sync = sync
    }

    public func members() async throws -> [Member] {
        try await storage.getMembers(gymId: gymId)
    }

    public func addMember(_ details: NewMember) async throws -> Member {
        let trimmedName = details.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw MemberError.nameRequired }
        guard details.fee.cardio >= 0, details.fee.strength >= 0, details.fee.personal >= 0 else {
            throw MemberError.invalidFee
        }
        let trimmedNotes = details.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let member = Member(
            gymId: gymId,
            name: trimmedName,
            phone: details.phone.trimmingCharacters(in: .whitespacesAndNewlines),
            joinedOn: details.joinedOn,
            notes: (trimmedNotes?.isEmpty ?? true) ? nil : trimmedNotes,
            billingCycle: details.billingCycle,
            fee: details.fee
        )
        try await storage.saveMember(member)
        sync.push(member)
        return member
    }

    public func deleteMember(id: String) async throws {
        try await storage.markAsDeleted(id: id)
        if let deleted = try await storage.getMember(id: id) { sync.push(deleted) }
    }
}
