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

    public init(database: GymDatabase) {
        self.database = database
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
            try context.insert(plan, upsert: true)
        }
    }

    public func markAsDeleted(id: String) async throws {
        guard var plan = try await getPlan(id: id) else { return }
        let now = Date().timeIntervalSince1970
        plan.deletedAt = now
        plan.updatedAt = now
        try await savePlan(plan)
    }
}
