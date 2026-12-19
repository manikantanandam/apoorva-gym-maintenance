import Foundation

/// A fee template the gym defines, e.g. "Monthly standard". Choosing one when adding a member fills the member's billing cycle and fees. Dates are epoch seconds (UTC). Money is whole units of the gym's currency (`Gym.currency`).
public struct MembershipPlan: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var gymId: String
    public var name: String
    public var billingCycle: BillingCycle
    public var fee: MemberFee
    public var isActive: Bool
    public var createdAt: Double
    public var updatedAt: Double
    public var deletedAt: Double?

    public init(
        id: String = UUID().uuidString,
        gymId: String,
        name: String,
        billingCycle: BillingCycle = .monthly,
        fee: MemberFee = MemberFee(),
        isActive: Bool = true,
        createdAt: Double = Date().timeIntervalSince1970,
        updatedAt: Double = Date().timeIntervalSince1970,
        deletedAt: Double? = nil
    ) {
        self.id = id
        self.gymId = gymId
        self.name = name
        self.billingCycle = billingCycle
        self.fee = fee
        self.isActive = isActive
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    public var isDeleted: Bool { deletedAt != nil }

    /// Price of one billing cycle.
    public var price: Int { fee.total }
}
