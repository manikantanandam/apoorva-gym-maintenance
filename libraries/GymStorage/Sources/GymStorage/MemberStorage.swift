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
    /// Called after every local write, so the change can be mirrored to Firestore. Not called for remote changes.
    private let onSave: (@Sendable (Member) -> Void)?
    /// Deletes wait for Firestore first (see `saveDeletion`). Nil keeps them local.
    private let remoteWrite: (@Sendable (Member) async -> RemoteWriteResult)?

    public init(database: GymDatabase, onSave: (@Sendable (Member) -> Void)? = nil, remoteWrite: (@Sendable (Member) async -> RemoteWriteResult)? = nil) {
        self.database = database
        self.onSave = onSave
        self.remoteWrite = remoteWrite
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
            try context.save(member)
        }
        onSave?(member)
    }

    public func markAsDeleted(id: String) async throws {
        guard var member = try await getMember(id: id) else { return }
        let now = Date().timeIntervalSince1970
        member.deletedAt = now
        member.updatedAt = now
        try await saveDeletion(member)
    }

    /// Firestore first, then the local copy: a delete the server refuses changes nothing here, and one it accepts (or
    /// holds for when we're back online) is applied locally without a second push.
    private func saveDeletion(_ member: Member) async throws {
        guard let remoteWrite else { return try await saveMember(member) }
        if case .rejected(let message) = await remoteWrite(member) { throw RemoteWriteError.rejected(message) }
        _ = try await database.withContext { context in
            try context.save(member)
        }
    }
}
