import Foundation
import GymModels
import GymStorage

public enum MembershipPlanError: Error, Equatable, Sendable {
    case nameRequired
    case invalidFee
    case notFound
}

/// What the Add plan form collects. Fees are per billing cycle, in whole rupees.
public struct NewMembershipPlan: Sendable {
    public var name: String
    public var billingCycle: BillingCycle
    public var fee: MemberFee

    public init(name: String, billingCycle: BillingCycle = .monthly, fee: MemberFee = MemberFee()) {
        self.name = name
        self.billingCycle = billingCycle
        self.fee = fee
    }
}

public protocol MembershipPlanRepositoryProtocol: Sendable {
    func plans() async throws -> [MembershipPlan]
    @discardableResult
    func addPlan(_ details: NewMembershipPlan) async throws -> MembershipPlan
    @discardableResult
    func updatePlan(id: String, _ details: NewMembershipPlan) async throws -> MembershipPlan
    /// Inactive plans stay on existing memberships but can't be sold again.
    func setActive(id: String, _ isActive: Bool) async throws
    /// Soft delete: the plan is marked deleted, not removed.
    func deletePlan(id: String) async throws
}

/// Offline-first: reads and writes go to local SQLite. Firestore sync happens in the storage layer (`SyncEngine`).
public final class MembershipPlanRepository: MembershipPlanRepositoryProtocol {
    private let storage: any MembershipPlanStorageProtocol
    private let gymId: String

    public init(storage: any MembershipPlanStorageProtocol, gymId: String) {
        self.storage = storage
        self.gymId = gymId
    }

    public func plans() async throws -> [MembershipPlan] {
        try await storage.getPlans(gymId: gymId)
    }

    public func addPlan(_ details: NewMembershipPlan) async throws -> MembershipPlan {
        let cleaned = try validated(details)
        let plan = MembershipPlan(
            gymId: gymId,
            name: cleaned.name,
            billingCycle: cleaned.billingCycle,
            fee: cleaned.fee
        )
        try await storage.savePlan(plan)
        return plan
    }

    public func updatePlan(id: String, _ details: NewMembershipPlan) async throws -> MembershipPlan {
        let cleaned = try validated(details)
        guard var plan = try await storage.getPlan(id: id), !plan.isDeleted else { throw MembershipPlanError.notFound }
        plan.name = cleaned.name
        plan.billingCycle = cleaned.billingCycle
        plan.fee = cleaned.fee
        plan.updatedAt = Date().timeIntervalSince1970
        try await storage.savePlan(plan)
        return plan
    }

    public func setActive(id: String, _ isActive: Bool) async throws {
        guard var plan = try await storage.getPlan(id: id), !plan.isDeleted else { throw MembershipPlanError.notFound }
        plan.isActive = isActive
        plan.updatedAt = Date().timeIntervalSince1970
        try await storage.savePlan(plan)
    }

    public func deletePlan(id: String) async throws {
        try await storage.markAsDeleted(id: id)
    }

    /// Trims the name and rejects a blank name, a negative fee.
    private func validated(_ details: NewMembershipPlan) throws -> NewMembershipPlan {
        var cleaned = details
        cleaned.name = details.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.name.isEmpty else { throw MembershipPlanError.nameRequired }
        guard details.fee.cardio >= 0, details.fee.strength >= 0, details.fee.personal >= 0 else {
            throw MembershipPlanError.invalidFee
        }
        return cleaned
    }
}
