import Foundation
import SkipFuse
import Observation
import GymModels
import GymRepository
import ManiLogger

private let logger = AppLogger(category: .ui)

@MainActor
@Observable
public final class PlansViewModel {
    public private(set) var plans: [MembershipPlan] = []
    public var errorMessage: String?
    /// The gym's currency, set by the app shell from `Gym.currency`.
    public var currency = "INR"

    private let repository: any MembershipPlanRepositoryProtocol

    public init(repository: any MembershipPlanRepositoryProtocol) {
        self.repository = repository
    }

    /// Plans that can be picked for a new member.
    public var activePlans: [MembershipPlan] { plans.filter { $0.isActive } }

    public func load() async {
        do {
            plans = try await repository.plans()
        } catch {
            logger.error("Loading plans failed: \(error.localizedDescription)")
            errorMessage = "Could not load plans."
        }
    }

    /// Returns true when the plan was saved, so the caller can dismiss its form.
    func addPlan(_ details: NewMembershipPlan) async -> Bool {
        await save { try await self.repository.addPlan(details) }
    }

    func updatePlan(id: String, _ details: NewMembershipPlan) async -> Bool {
        await save { try await self.repository.updatePlan(id: id, details) }
    }

    private func save(_ action: () async throws -> MembershipPlan) async -> Bool {
        do {
            _ = try await action()
            await load()
            return true
        } catch MembershipPlanError.nameRequired {
            errorMessage = "Enter the plan name."
            return false
        } catch MembershipPlanError.invalidFee {
            errorMessage = "Fees can't be negative."
            return false
        } catch {
            logger.error("Saving plan failed: \(error.localizedDescription)")
            errorMessage = "Could not save the plan."
            return false
        }
    }

    func setActive(id: String, _ isActive: Bool) async {
        do {
            try await repository.setActive(id: id, isActive)
            await load()
        } catch {
            logger.error("Changing plan status failed: \(error.localizedDescription)")
            errorMessage = "Could not update the plan."
        }
    }

    func deletePlan(id: String) async {
        do {
            try await repository.deletePlan(id: id)
            await load()
        } catch {
            logger.error("Deleting plan failed: \(error.localizedDescription)")
            errorMessage = "Could not delete the plan."
        }
    }

    /// "₹500" for INR, "500 USD" for other codes.
    func formatted(_ amount: Int) -> String {
        currency == "INR" ? "₹\(amount)" : "\(amount) \(currency)"
    }
}
