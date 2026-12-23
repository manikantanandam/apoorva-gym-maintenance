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
    /// Why the plan changed, e.g. "Moved to yearly for the discount". Nil for the joining entry.
    public var reason: String?
    /// Who made the change (their email), or nil when unknown.
    public var changedBy: String?
    /// True when the member is paused from `month`: no plan, no charge, until their next entry. Fees are zero then.
    public var isPaused: Bool
    /// Last day of a custom period (UTC, at the member's joining time of day), or nil for a normal entry. A custom period is
    /// a one-off cycle of any length that starts the day after the previous cycle ends; the next cycle starts the day after
    /// `customEnd`, so it moves the member's billing day. `fee` holds what the period charges.
    public var customEnd: Double?

    public init(
        id: String? = nil,
        gymId: String,
        memberId: String,
        month: String,
        planId: String? = nil,
        planName: String? = nil,
        billingCycle: BillingCycle,
        fee: MemberFee,
        createdAt: Double = Date().timeIntervalSince1970,
        reason: String? = nil,
        changedBy: String? = nil,
        isPaused: Bool = false,
        customEnd: Double? = nil
    ) {
        // The joining entry is keyed by month. A plan change passes its own id so earlier entries are kept.
        self.id = id ?? "\(memberId)_\(month)"
        self.gymId = gymId
        self.memberId = memberId
        self.month = month
        self.planId = planId
        self.planName = planName
        self.billingCycle = billingCycle
        self.fee = fee
        self.createdAt = createdAt
        self.reason = reason
        self.changedBy = changedBy
        self.isPaused = isPaused
        self.customEnd = customEnd
    }

    /// Entries saved before pausing existed have no `isPaused`; they decode as not paused.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(String.self, forKey: .id),
            gymId: try values.decode(String.self, forKey: .gymId),
            memberId: try values.decode(String.self, forKey: .memberId),
            month: try values.decode(String.self, forKey: .month),
            planId: try values.decodeIfPresent(String.self, forKey: .planId),
            planName: try values.decodeIfPresent(String.self, forKey: .planName),
            billingCycle: try values.decode(BillingCycle.self, forKey: .billingCycle),
            fee: try values.decode(MemberFee.self, forKey: .fee),
            createdAt: try values.decode(Double.self, forKey: .createdAt),
            reason: try values.decodeIfPresent(String.self, forKey: .reason),
            changedBy: try values.decodeIfPresent(String.self, forKey: .changedBy),
            isPaused: try values.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false,
            customEnd: try values.decodeIfPresent(Double.self, forKey: .customEnd)
        )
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
        entries.filter { $0.month <= month }.max { ($0.month, $0.createdAt) < ($1.month, $1.createdAt) }
    }

    /// Display name: the plan's name as it was then, or "Custom".
    public var title: String { isPaused ? "Paused" : (planName ?? "Custom") }
}
