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
    func saveAdjustment(_ adjustment: MemberBillAdjustment) async throws
}

public final actor MemberBillAdjustmentLocalStorage: MemberBillAdjustmentStorageProtocol {
    private let database: GymDatabase
    /// Called after every local write, so the change can be mirrored to Firestore. Not called for remote changes.
    private let onSave: (@Sendable (MemberBillAdjustment) -> Void)?

    public init(database: GymDatabase, onSave: (@Sendable (MemberBillAdjustment) -> Void)? = nil) {
        self.database = database
        self.onSave = onSave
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
}
