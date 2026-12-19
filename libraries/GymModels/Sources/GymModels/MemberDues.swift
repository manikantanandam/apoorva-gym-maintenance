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

/// One month of a member's history. `status` is nil when nothing was charged for the month.
public struct MonthDue: Identifiable, Hashable, Sendable {
    /// "yyyy-MM" in UTC.
    public var month: String
    /// The charge of the cycle covering this month, and how much of it has been paid.
    public var charged: Int
    public var paid: Int
    public var status: DueStatus?
    /// The first month of the cycle covering this month. Differs from `month` inside quarterly, half-yearly and yearly cycles.
    public var cycleStart: String?

    public var id: String { month }
}

/// A billing cycle that is not fully paid. A monthly cycle is one month; longer cycles span `months` months.
public struct PendingCycle: Identifiable, Hashable, Sendable {
    /// First month of the cycle, "yyyy-MM" in UTC.
    public var startMonth: String
    public var months: Int
    public var charged: Int
    public var paid: Int

    public var id: String { startMonth }
    public var balance: Int { charged - paid }
}

/// Works out dues from a member's join date, their plan history and their payments.
///
/// A charge falls due at the start of each billing cycle, beginning with the joining month. Its amount is the fee in force
/// that month (from `MemberPlanHistory`), so a later plan price change never alters a past charge.
public enum DuesCalculator {

    /// One billing cycle's charge: it starts at `start` (a month index) and covers `months` months.
    struct Cycle {
        var start: Int
        var months: Int
        var amount: Int
    }

    /// Every cycle from the joining month up to and including the month of `now`, oldest first.
    static func cycles(member: Member, history: [MemberPlanHistory], now: Double) -> [Cycle] {
        let last = monthIndex(MemberPlanHistory.monthKey(for: now))
        var index = monthIndex(MemberPlanHistory.monthKey(for: member.joinedOn))
        var result: [Cycle] = []
        while index <= last {
            let (cycle, fee) = terms(for: monthKey(index), member: member, history: history)
            result.append(Cycle(start: index, months: cycle.months, amount: fee.total))
            index += cycle.months
        }
        return result
    }

    /// Total charged from the joining month up to and including the month of `now`.
    public static func charged(member: Member, history: [MemberPlanHistory], now: Double) -> Int {
        cycles(member: member, history: history, now: now).reduce(0) { $0 + $1.amount }
    }

    /// Each cycle with how much of it the payments cover. Payments go to the oldest charge first.
    static func settle(member: Member, history: [MemberPlanHistory], payments: [Payment], now: Double) -> [(cycle: Cycle, paid: Int)] {
        var remaining = payments.filter { !$0.isDeleted }.reduce(0) { $0 + $1.amount }
        var settled: [(cycle: Cycle, paid: Int)] = []
        for cycle in cycles(member: member, history: history, now: now) {
            let applied = min(max(remaining, 0), cycle.amount)
            remaining -= applied
            settled.append((cycle, applied))
        }
        return settled
    }

    /// Cycles that still have something owing, oldest first. This is the breakdown behind the lump-sum balance.
    public static func pending(member: Member, history: [MemberPlanHistory], payments: [Payment], now: Double) -> [PendingCycle] {
        settle(member: member, history: history, payments: payments, now: now)
            .filter { $0.paid < $0.cycle.amount }
            .map { PendingCycle(startMonth: monthKey($0.cycle.start), months: $0.cycle.months, charged: $0.cycle.amount, paid: $0.paid) }
    }

    /// The 12 months of `year`, each with whether it is paid. Payments are applied to the oldest charge first, so an
    /// old unpaid month stays unpaid until enough has been paid to cover it. A month inside a multi-month cycle
    /// shows that cycle's status. Months before joining or after the current cycle have no status.
    public static func monthly(member: Member, history: [MemberPlanHistory], payments: [Payment], year: Int, now: Double) -> [MonthDue] {
        let settled = settle(member: member, history: history, payments: payments, now: now)
        return (1...12).map { month in
            let index = year * 12 + (month - 1)
            let key = monthKey(index)
            guard let found = settled.first(where: { index >= $0.cycle.start && index < $0.cycle.start + $0.cycle.months }) else {
                return MonthDue(month: key, charged: 0, paid: 0, status: nil, cycleStart: nil)
            }
            let status: DueStatus = found.paid >= found.cycle.amount ? .paid : (found.paid > 0 ? .partial : .unpaid)
            return MonthDue(month: key, charged: found.cycle.amount, paid: found.paid, status: status, cycleStart: monthKey(found.cycle.start))
        }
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
