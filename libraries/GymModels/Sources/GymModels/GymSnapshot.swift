import Foundation

/// A one-screen summary of the gym for the Home tab. Derived on demand from members, plans, payments and dues.
public struct GymSnapshot: Sendable {
    public var totalMembers: Int
    public var activeMembers: Int
    public var inactiveMembers: Int
    public var joinedThisMonth: Int
    public var collectedThisMonth: Int
    public var collectedLastMonth: Int
    /// Everything members owe today.
    public var outstanding: Int
    public var paidUp: Int
    public var partlyPaid: Int
    public var unpaid: Int
    /// Active members per plan name, largest first. Members on hand-typed fees count as "Custom".
    public var planCounts: [(name: String, count: Int)]
    /// The newest payments, newest first.
    public var recentPayments: [Payment]

    public static func make(
        members: [Member],
        plans: [MembershipPlan],
        payments: [Payment],
        dues: [MemberDues],
        now: Double,
        recentLimit: Int = 5
    ) -> GymSnapshot {
        let live = members.filter { !$0.isDeleted }
        let active = live.filter { $0.status == .active }
        let thisMonth = MemberPlanHistory.monthKey(for: now)
        let lastMonth = previousMonth(of: thisMonth)
        let valid = payments.filter { !$0.isDeleted }

        var counts: [String: Int] = [:]
        for member in active {
            let name = plans.first { $0.id == member.planId }?.name ?? "Custom"
            counts[name, default: 0] += 1
        }

        return GymSnapshot(
            totalMembers: live.count,
            activeMembers: active.count,
            inactiveMembers: live.count - active.count,
            joinedThisMonth: live.filter { MemberPlanHistory.monthKey(for: $0.joinedOn) == thisMonth }.count,
            collectedThisMonth: valid.filter { MemberPlanHistory.monthKey(for: $0.paidOn) == thisMonth }.reduce(0) { $0 + $1.amount },
            collectedLastMonth: valid.filter { MemberPlanHistory.monthKey(for: $0.paidOn) == lastMonth }.reduce(0) { $0 + $1.amount },
            outstanding: dues.filter { $0.balance > 0 }.reduce(0) { $0 + $1.balance },
            paidUp: dues.filter { $0.status == .paid }.count,
            partlyPaid: dues.filter { $0.status == .partial }.count,
            unpaid: dues.filter { $0.status == .unpaid }.count,
            planCounts: counts.map { (name: $0.key, count: $0.value) }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name },
            recentPayments: Array(valid.sorted { $0.paidOn > $1.paidOn }.prefix(recentLimit))
        )
    }

    /// "2026-01" -> "2025-12".
    static func previousMonth(of key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else { return key }
        let index = year * 12 + (month - 1) - 1
        let m = index % 12 + 1
        return String(index / 12) + "-" + (m < 10 ? "0" : "") + String(m)
    }
}
