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

    public init(database: GymDatabase, onSave: (@Sendable (MembershipPlan) -> Void)? = nil) {
        self.database = database
        self.onSave = onSave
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
        try await savePlan(plan)
    }
}
