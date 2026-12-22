import Foundation
import GymModels
import SkipSQLPlus

public protocol MemberDiscountStorageProtocol: Sendable {
    /// Discounts of one member that are not deleted, oldest first.
    func getDiscounts(memberId: String) async throws -> [MemberDiscount]
    /// Discounts of every member of `gymId` that are not deleted, oldest first.
    func getDiscounts(gymId: String) async throws -> [MemberDiscount]
    func getDiscount(id: String) async throws -> MemberDiscount?
    func saveDiscount(_ discount: MemberDiscount) async throws    /// Soft delete: sets `deletedAt`, with Firestore first when a remote is attached.
    func markAsDeleted(id: String) async throws
}

public final actor MemberDiscountLocalStorage: MemberDiscountStorageProtocol {
    private let database: GymDatabase
    /// Called after every local write, so the change can be mirrored to Firestore. Not called for remote changes.
    private let onSave: (@Sendable (MemberDiscount) -> Void)?
    /// Deletes wait for Firestore first (see `saveDeletion`). Nil keeps them local.
    private let remoteWrite: (@Sendable (MemberDiscount) async -> RemoteWriteResult)?

    public init(database: GymDatabase, onSave: (@Sendable (MemberDiscount) -> Void)? = nil, remoteWrite: (@Sendable (MemberDiscount) async -> RemoteWriteResult)? = nil) {
        self.database = database
        self.onSave = onSave
        self.remoteWrite = remoteWrite
    }

    public func getDiscounts(memberId: String) async throws -> [MemberDiscount] {
        let items: [MemberDiscount] = try await database.withContext { context in
            try context.fetchAll(MemberDiscount.self, where: MemberDiscount.memberIdCol.equals(SQLValue(memberId)))
        }
        return items.filter { !$0.isDeleted }.sorted { $0.fromMonth < $1.fromMonth }
    }

    public func getDiscounts(gymId: String) async throws -> [MemberDiscount] {
        let items: [MemberDiscount] = try await database.withContext { context in
            try context.fetchAll(MemberDiscount.self, where: MemberDiscount.gymIdCol.equals(SQLValue(gymId)))
        }
        return items.filter { !$0.isDeleted }.sorted { $0.fromMonth < $1.fromMonth }
    }

    public func getDiscount(id: String) async throws -> MemberDiscount? {
        try await database.withContext { context in
            try context.fetch(MemberDiscount.self, primaryKeys: [.text(id)])
        }
    }

    public func saveDiscount(_ discount: MemberDiscount) async throws {
        _ = try await database.withContext { context in
            try context.save(discount)
        }
        onSave?(discount)
    }

    public func markAsDeleted(id: String) async throws {
        guard var discount = try await getDiscount(id: id) else { return }
        let now = Date().timeIntervalSince1970
        discount.deletedAt = now
        discount.updatedAt = now
        guard let remoteWrite else { return try await saveDiscount(discount) }
        // Firestore first, then the local copy: a delete the server refuses changes nothing here.
        if case .rejected(let message) = await remoteWrite(discount) { throw RemoteWriteError.rejected(message) }
        _ = try await database.withContext { context in
            try context.save(discount)
        }
    }
}
