import Foundation
import GymModels
import SkipSQLPlus

public protocol MemberStorageProtocol: Sendable {
    /// Members of `gymId` that are not deleted, sorted by name.
    func getMembers(gymId: String) async throws -> [Member]
    func getMember(id: String) async throws -> Member?
    func saveMember(_ member: Member) async throws
    /// Soft delete: sets `deletedAt` so a later sync can propagate it.
    func markAsDeleted(id: String) async throws
}

public final actor MemberLocalStorage: MemberStorageProtocol {
    private let database: GymDatabase

    public init(database: GymDatabase) {
        self.database = database
    }

    public func getMembers(gymId: String) async throws -> [Member] {
        let members: [Member] = try await database.withContext { context in
            try context.fetchAll(Member.self, where: Member.gymIdCol.equals(SQLValue(gymId)))
        }
        return members
            .filter { !$0.isDeleted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func getMember(id: String) async throws -> Member? {
        try await database.withContext { context in
            try context.fetch(Member.self, primaryKeys: [.text(id)])
        }
    }

    public func saveMember(_ member: Member) async throws {
        _ = try await database.withContext { context in
            try context.insert(member, upsert: true)
        }
    }

    public func markAsDeleted(id: String) async throws {
        guard var member = try await getMember(id: id) else { return }
        let now = Date().timeIntervalSince1970
        member.deletedAt = now
        member.updatedAt = now
        try await saveMember(member)
    }
}
