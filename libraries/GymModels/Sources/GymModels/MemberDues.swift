import Foundation

public enum DueStatus: String, Codable, Sendable {
    case paid
    case partial
    case unpaid

    public var title: String {
        switch self {
        case .paid: "Paid"
        case .partial: "Partial"
        case .unpaid: "Unpaid"
        }
    }
}

/// What one member has been charged, has paid, and still owes. Derived on demand, never stored.
public struct MemberDues: Hashable, Sendable {
    public var memberId: String
    public var charged: Int
    public var paid: Int

    public init(memberId: String, charged: Int, paid: Int) {
        self.memberId = memberId
        self.charged = charged
        self.paid = paid
    }

    public var balance: Int { charged - paid }

    public var status: DueStatus {
        if balance <= 0 { return .paid }
        return paid > 0 ? .partial : .unpaid
    }
}

/// Works out dues from a member's join date, their plan history and their payments.
///
/// A charge falls due at the start of each billing cycle, beginning with the joining month. Its amount is the fee in force
/// that month (from `MemberPlanHistory`), so a later plan price change never alters a past charge.
public enum DuesCalculator {

    /// Total charged from the joining month up to and including the month of `now`.
    public static func charged(member: Member, history: [MemberPlanHistory], now: Double) -> Int {
        let last = monthIndex(MemberPlanHistory.monthKey(for: now))
        var index = monthIndex(MemberPlanHistory.monthKey(for: member.joinedOn))
        var total = 0
        while index <= last {
            let (cycle, fee) = terms(for: monthKey(index), member: member, history: history)
            total += fee.total
            index += cycle.months
        }
        return total
    }

    public static func dues(member: Member, history: [MemberPlanHistory], payments: [Payment], now: Double) -> MemberDues {
        let paid = payments.filter { !$0.isDeleted }.reduce(0) { $0 + $1.amount }
        return MemberDues(memberId: member.id, charged: charged(member: member, history: history, now: now), paid: paid)
    }

    /// The billing terms for `month`: the history entry in force, else the earliest entry (months before it were
    /// recorded later), else what the member has now.
    private static func terms(for month: String, member: Member, history: [MemberPlanHistory]) -> (BillingCycle, MemberFee) {
        if let entry = MemberPlanHistory.entry(for: month, in: history) ?? history.min(by: { $0.month < $1.month }) {
            return (entry.billingCycle, entry.fee)
        }
        return (member.billingCycle, member.fee)
    }

    /// Months counted from year 0, so adding a cycle length is plain addition.
    private static func monthIndex(_ key: String) -> Int {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else { return 0 }
        return year * 12 + (month - 1)
    }

    private static func monthKey(_ index: Int) -> String {
        let month = index % 12 + 1
        return String(index / 12) + "-" + (month < 10 ? "0" : "") + String(month)
    }
}
