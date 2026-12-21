import Foundation

/// A correction to one billing cycle's fees, e.g. a wrong rate or a month waived. It replaces what the plan would charge for
/// the cycle that starts in `month`; discounts still apply on top. The plan history and the original amount are left as
/// they were, so the adjustment can be reverted and the change can be explained later.
public struct MemberBillAdjustment: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var gymId: String
    public var memberId: String
    /// First month of the billing cycle being corrected, "yyyy-MM" in UTC.
    public var month: String
    /// What the cycle is charged instead, whole units of the gym's currency.
    public var fee: MemberFee
    /// What the plan would have charged, kept for the audit trail.
    public var originalTotal: Int
    public var reason: String
    public var createdAt: Double
    public var updatedAt: Double
    public var deletedAt: Double?

    public init(
        gymId: String,
        memberId: String,
        month: String,
        fee: MemberFee,
        originalTotal: Int,
        reason: String,
        createdAt: Double = Date().timeIntervalSince1970,
        updatedAt: Double = Date().timeIntervalSince1970,
        deletedAt: Double? = nil
    ) {
        // One adjustment per member per cycle: editing again replaces it.
        self.id = "\(memberId)_\(month)"
        self.gymId = gymId
        self.memberId = memberId
        self.month = month
        self.fee = fee
        self.originalTotal = originalTotal
        self.reason = reason
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    public var isDeleted: Bool { deletedAt != nil }
}

/// What one bill would be, for the Edit bill screen.
public struct BillTerms: Sendable {
    /// First month of the cycle the tapped month belongs to.
    public var cycleStart: String
    public var months: Int
    /// What the member's plan charges for the cycle.
    public var planFee: MemberFee
    /// The current correction, if the cycle has one.
    public var adjustment: MemberBillAdjustment?

    public init(cycleStart: String, months: Int, planFee: MemberFee, adjustment: MemberBillAdjustment?) {
        self.cycleStart = cycleStart
        self.months = months
        self.planFee = planFee
        self.adjustment = adjustment
    }
}
