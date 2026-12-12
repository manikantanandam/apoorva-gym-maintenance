import Foundation
import GymModels
import GymStorage

public enum MemberError: Error, Equatable, Sendable {
    case nameRequired
}

public protocol MemberRepositoryProtocol: Sendable {
    func members() async throws -> [Member]
    @discardableResult
    func addMember(name: String, phone: String, notes: String?) async throws -> Member
    func deleteMember(id: String) async throws
}

/// Offline-first: reads and writes go to local SQLite. Firestore sync will be layered on later.
public final class MemberRepository: MemberRepositoryProtocol {
    private let storage: any MemberStorageProtocol
    private let orgId: String

    public init(storage: any MemberStorageProtocol, orgId: String) {
        self.storage = storage
        self.orgId = orgId
    }

    public func members() async throws -> [Member] {
        try await storage.getMembers(orgId: orgId)
    }

    public func addMember(name: String, phone: String, notes: String?) async throws -> Member {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw MemberError.nameRequired }
        let trimmedNotes = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        let member = Member(
            orgId: orgId,
            name: trimmedName,
            phone: phone.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: (trimmedNotes?.isEmpty ?? true) ? nil : trimmedNotes
        )
        try await storage.saveMember(member)
        return member
    }

    public func deleteMember(id: String) async throws {
        try await storage.markAsDeleted(id: id)
    }
}
