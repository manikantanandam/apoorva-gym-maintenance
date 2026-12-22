import Foundation
import GymModels
import SkipSQLPlus

public protocol MemberBillAdjustmentStorageProtocol: Sendable {
    /// Adjustments of one member that are not reverted.
    func getAdjustments(memberId: String) async throws -> [MemberBillAdjustment]
    /// Adjustments of every member of `gymId` that are not reverted.
    func getAdjustments(gymId: String) async throws -> [MemberBillAdjustment]
    func getAdjustment(id: String) async throws -> MemberBillAdjustment?
    /// Inserts the adjustment, or replaces the member's adjustment for the same cycle.
    func saveAdjustment(_ adjustment: MemberBillAdjustment) async throws    /// Soft delete: sets `deletedAt`, with Firestore first when a remote is attached.
    func markAsDeleted(id: String) async throws
}

public final actor MemberBillAdjustmentLocalStorage: MemberBillAdjustmentStorageProtocol {
    private let database: GymDatabase
    /// Called after every local write, so the change can be mirrored to Firestore. Not called for remote changes.
    private let onSave: (@Sendable (MemberBillAdjustment) -> Void)?
    /// Deletes wait for Firestore first (see `saveDeletion`). Nil keeps them local.
    private let remoteWrite: (@Sendable (MemberBillAdjustment) async -> RemoteWriteResult)?

    public init(database: GymDatabase, onSave: (@Sendable (MemberBillAdjustment) -> Void)? = nil, remoteWrite: (@Sendable (MemberBillAdjustment) async -> RemoteWriteResult)? = nil) {
        self.database = database
        self.onSave = onSave
        self.remoteWrite = remoteWrite
    }

    public func getAdjustments(memberId: String) async throws -> [MemberBillAdjustment] {
        let items: [MemberBillAdjustment] = try await database.withContext { context in
            try context.fetchAll(MemberBillAdjustment.self, where: MemberBillAdjustment.memberIdCol.equals(SQLValue(memberId)))
        }
        return items.filter { !$0.isDeleted }.sorted { $0.month < $1.month }
    }

    public func getAdjustments(gymId: String) async throws -> [MemberBillAdjustment] {
        let items: [MemberBillAdjustment] = try await database.withContext { context in
            try context.fetchAll(MemberBillAdjustment.self, where: MemberBillAdjustment.gymIdCol.equals(SQLValue(gymId)))
        }
        return items.filter { !$0.isDeleted }.sorted { $0.month < $1.month }
    }

    public func getAdjustment(id: String) async throws -> MemberBillAdjustment? {
        try await database.withContext { context in
            try context.fetch(MemberBillAdjustment.self, primaryKeys: [.text(id)])
        }
    }

    public func saveAdjustment(_ adjustment: MemberBillAdjustment) async throws {
        _ = try await database.withContext { context in
            try context.save(adjustment)
        }
        onSave?(adjustment)
    }

    public func markAsDeleted(id: String) async throws {
        guard var adjustment = try await getAdjustment(id: id) else { return }
        let now = Date().timeIntervalSince1970
        adjustment.deletedAt = now
        adjustment.updatedAt = now
        guard let remoteWrite else { return try await saveAdjustment(adjustment) }
        // Firestore first, then the local copy: a delete the server refuses changes nothing here.
        if case .rejected(let message) = await remoteWrite(adjustment) { throw RemoteWriteError.rejected(message) }
        _ = try await database.withContext { context in
            try context.save(adjustment)
        }
    }
}
