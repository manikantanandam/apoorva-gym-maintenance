import Foundation

/// What a member was on from `month` until their next entry. The plan name, billing cycle and fees are copied
/// at the time of the change, so renaming a plan or raising its price never alters past months.
/// An entry is written only when a member joins or their plan or fees change; the months in between use the latest earlier entry.
/// Money is whole units of the gym's currency (`Gym.currency`).
public struct MemberPlanHistory: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var gymId: String
    public var memberId: String
    /// "yyyy-MM" in UTC. Sorts correctly as text.
    public var month: String
    /// The plan chosen at the time, or nil for custom fees.
    public var planId: String?
    public var planName: String?
    public var billingCycle: BillingCycle
    public var fee: MemberFee
    public var createdAt: Double

    public init(
        gymId: String,
        memberId: String,
        month: String,
        planId: String? = nil,
        planName: String? = nil,
        billingCycle: BillingCycle,
        fee: MemberFee,
        createdAt: Double = Date().timeIntervalSince1970
    ) {
        // One entry per member per month: a second change in the same month replaces the first.
        self.id = "\(memberId)_\(month)"
        self.gymId = gymId
        self.memberId = memberId
        self.month = month
        self.planId = planId
        self.planName = planName
        self.billingCycle = billingCycle
        self.fee = fee
        self.createdAt = createdAt
    }

    /// "2026-12" for the month containing `epoch`, in UTC.
    public static func monthKey(for epoch: Double) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let parts = calendar.dateComponents([.year, .month], from: Date(timeIntervalSince1970: epoch))
        let year = parts.year ?? 1970
        let month = parts.month ?? 1
        return String(year) + "-" + (month < 10 ? "0" : "") + String(month)
    }

    /// The entry in force during `month`: the latest one at or before it.
    public static func entry(for month: String, in entries: [MemberPlanHistory]) -> MemberPlanHistory? {
        entries.filter { $0.month <= month }.max { $0.month < $1.month }
    }

    /// Display name: the plan's name as it was then, or "Custom".
    public var title: String { planName ?? "Custom" }
}
