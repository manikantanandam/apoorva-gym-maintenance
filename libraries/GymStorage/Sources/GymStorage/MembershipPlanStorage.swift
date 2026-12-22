import Foundation
import GymModels
import SkipSQLPlus

public protocol MembershipPlanStorageProtocol: Sendable {
    /// Plans of `gymId` that are not deleted, sorted by name.
    func getPlans(gymId: String) async throws -> [MembershipPlan]
    func getPlan(id: String) async throws -> MembershipPlan?
    func savePlan(_ plan: MembershipPlan) async throws
    /// Soft delete: sets `deletedAt` so a later sync can propagate it.
    func markAsDeleted(id: String) async throws
}

public final actor MembershipPlanLocalStorage: MembershipPlanStorageProtocol {
    private let database: GymDatabase
    /// Called after every local write, so the change can be mirrored to Firestore. Not called for remote changes.
    private let onSave: (@Sendable (MembershipPlan) -> Void)?
    /// Deletes wait for Firestore first (see `saveDeletion`). Nil keeps them local.
    private let remoteWrite: (@Sendable (MembershipPlan) async -> RemoteWriteResult)?

    public init(database: GymDatabase, onSave: (@Sendable (MembershipPlan) -> Void)? = nil, remoteWrite: (@Sendable (MembershipPlan) async -> RemoteWriteResult)? = nil) {
        self.database = database
        self.onSave = onSave
        self.remoteWrite = remoteWrite
    }

    public func getPlans(gymId: String) async throws -> [MembershipPlan] {
        let plans: [MembershipPlan] = try await database.withContext { context in
            try context.fetchAll(MembershipPlan.self, where: MembershipPlan.gymIdCol.equals(SQLValue(gymId)))
        }
        return plans
            .filter { !$0.isDeleted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func getPlan(id: String) async throws -> MembershipPlan? {
        try await database.withContext { context in
            try context.fetch(MembershipPlan.self, primaryKeys: [.text(id)])
        }
    }

    public func savePlan(_ plan: MembershipPlan) async throws {
        _ = try await database.withContext { context in
            try context.save(plan)
        }
        onSave?(plan)
    }

    public func markAsDeleted(id: String) async throws {
        guard var plan = try await getPlan(id: id) else { return }
        let now = Date().timeIntervalSince1970
        plan.deletedAt = now
        plan.updatedAt = now
        try await saveDeletion(plan)
    }

    /// Firestore first, then the local copy: a delete the server refuses changes nothing here, and one it accepts (or
    /// holds for when we're back online) is applied locally without a second push.
    private func saveDeletion(_ plan: MembershipPlan) async throws {
        guard let remoteWrite else { return try await savePlan(plan) }
        if case .rejected(let message) = await remoteWrite(plan) { throw RemoteWriteError.rejected(message) }
        _ = try await database.withContext { context in
            try context.save(plan)
        }
    }
}
