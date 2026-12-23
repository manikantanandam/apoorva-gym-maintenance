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
    /// What a discount took off the cycle covering this month.
    public var discount: Int = 0
    /// True when a bill adjustment changed the fee for the cycle covering this month.
    public var isAdjusted: Bool = false

    public var id: String { month }
}

/// A billing cycle that is not fully paid. A monthly cycle is one month; longer cycles span `months` months.
public struct PendingCycle: Identifiable, Hashable, Sendable {
    /// First month of the cycle, "yyyy-MM" in UTC.
    public var startMonth: String
    public var months: Int
    public var charged: Int
    public var paid: Int
    /// Plan in force for this cycle and how often it bills, shown as a subtitle when recording a payment.
    public var planName: String?
    public var billingCycle: BillingCycle?
    /// The cycle's real first and last day (UTC), which follow the billing day. Nil when not known, then the labels
    /// fall back to whole months.
    public var startDate: Double?
    public var endDate: Double?

    public init(startMonth: String, months: Int, charged: Int, paid: Int, planName: String? = nil, billingCycle: BillingCycle? = nil,
                startDate: Double? = nil, endDate: Double? = nil) {
        self.startMonth = startMonth
        self.months = months
        self.charged = charged
        self.paid = paid
        self.planName = planName
        self.billingCycle = billingCycle
        self.startDate = startDate
        self.endDate = endDate
    }

    public var id: String { startMonth }
    public var balance: Int { charged - paid }
}

/// One billing cycle of a member's timeline: which plan it is on, what it charges after offers, and whether it is paid.
public struct PlanTimelineRow: Identifiable, Hashable, Sendable {
    /// First and last month of the cycle, "yyyy-MM" in UTC.
    public var startMonth: String
    public var lastMonth: String
    public var months: Int
    /// The plan entry covering this cycle, or nil when no entry reaches back this far ("No plan set").
    public var planId: String?
    public var planName: String?
    public var hasPlan: Bool
    /// True when the member is paused for this cycle on purpose: no plan, nothing charged.
    public var isPaused: Bool = false
    /// Why the plan changed, from the plan history, e.g. "Moved to yearly". Who changed it is kept in the history but not shown.
    public var note: String?
    public var billingCycle: BillingCycle
    /// What the plan (or a bill adjustment) charges before offers, and what the offers took off.
    public var gross: Int
    public var discount: Int
    /// The offers (discounts) that apply to this cycle, oldest first. Each may also cover other cycles.
    public var offers: [MemberDiscount]
    public var paid: Int
    /// True for the cycle that has not begun yet.
    public var isUpcoming: Bool
    /// The cycle's first and last day (UTC epoch). Cycles run from the member's joining day, so these are not month ends.
    public var startDate: Double = 0
    public var endDate: Double = 0

    public var id: String { startMonth }
    /// Charged after offers.
    public var charged: Int { gross - discount }
    public var balance: Int { charged - paid }
    /// A cycle with a payment on it is locked: nothing that would change its bill is allowed.
    public var isLocked: Bool { paid > 0 }
    public var status: DueStatus {
        if balance <= 0 { return .paid }
        return paid > 0 ? .partial : .unpaid
    }
}

/// A run of consecutive cycles on the same plan (or the same pause), shown as one card with a line per cycle.
public struct PlanTimelineGroup: Identifiable, Hashable, Sendable {
    public var rows: [PlanTimelineRow]

    public var first: PlanTimelineRow { rows[0] }
    public var last: PlanTimelineRow { rows[rows.count - 1] }
    public var id: String { first.startMonth }
    /// How many billing cycles the card covers, the upcoming one included.
    public var cycles: Int { rows.count }
    /// Cycles that have begun; the upcoming one is not billed yet, so it isn't in the totals.
    public var billedCycles: Int { rows.filter { !$0.isUpcoming }.count }
    public var totalCharged: Int { rows.filter { !$0.isUpcoming }.reduce(0) { $0 + $1.charged } }
    /// Every offer touching a cycle in the run, once each, oldest first.
    public var offers: [MemberDiscount] {
        var seen = Set<String>()
        return rows.flatMap { $0.offers }.filter { seen.insert($0.id).inserted }.sorted { $0.fromMonth < $1.fromMonth }
    }
    /// The first cycle that can still change, where plan changes and new offers start by default.
    public var firstOpen: PlanTimelineRow? { rows.first { !$0.isLocked } }
    public var isLocked: Bool { firstOpen == nil }

    /// Clubs neighbours on the same plan, whatever their offers or paid state: a later monthly plan splits a quarterly
    /// run in two, but an offer or a payment does not. Offers and payments show on the cycle lines instead.
    public static func group(_ rows: [PlanTimelineRow]) -> [PlanTimelineGroup] {
        var groups: [PlanTimelineGroup] = []
        for row in rows {
            if let last = groups.last?.last, canClub(last, row) {
                groups[groups.count - 1].rows.append(row)
            } else {
                groups.append(PlanTimelineGroup(rows: [row]))
            }
        }
        return groups
    }

    /// What the timeline shows: the groups, minus an upcoming cycle that only repeats the plan before it. The next cycle
    /// gets a card of its own only when its plan changes (or a pause starts), so the owner can see what is scheduled.
    public static func displayed(_ rows: [PlanTimelineRow]) -> [PlanTimelineGroup] {
        var groups = group(rows)
        if let last = groups.last, last.cycles > 1, last.last.isUpcoming {
            groups[groups.count - 1].rows.removeLast()
        }
        return groups
    }

    private static func canClub(_ a: PlanTimelineRow, _ b: PlanTimelineRow) -> Bool {
        a.hasPlan == b.hasPlan && a.isPaused == b.isPaused
            && a.planId == b.planId && a.planName == b.planName
            && a.billingCycle == b.billingCycle && a.months == b.months
    }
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
        var fee: MemberFee
        /// How much the member's discounts took off this cycle.
        var discount: Int
        /// True when a bill adjustment replaced the plan's fee for this cycle.
        var adjusted: Bool
        /// What the plan charges for the cycle, before any adjustment or discount.
        var planFee: MemberFee
    }

    /// Every cycle that has begun by `now`, oldest first. A cycle begins on the member's joining day of its start month,
    /// so one that starts later this month is not charged yet.
    static func cycles(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount] = [], adjustments: [MemberBillAdjustment] = [], now: Double) -> [Cycle] {
        let last = monthIndex(MemberPlanHistory.monthKey(for: now))
        var index = monthIndex(MemberPlanHistory.monthKey(for: member.joinedOn))
        var result: [Cycle] = []
        while index <= last {
            if startDate(index, member: member, history: history) > now { break }
            let key = monthKey(index)
            let (cycle, planFee) = terms(for: key, member: member, history: history)
            let adjustment = adjustments.first { !$0.isDeleted && $0.month == key }
            let gross = adjustment?.fee ?? planFee
            // Discounts that cover the month the cycle starts come off together, never below zero. The cut is shared
            // across the services in proportion to their fees, so the service report stays consistent.
            let months = span(of: key, cycle: cycle, history: history)
            let lastKey = monthKey(index + months - 1)
            let net = MemberDiscount.net(of: gross, discounts: discounts, firstMonth: key, lastMonth: lastKey)
            let off = gross.total - net.total
            result.append(Cycle(start: index, months: months, amount: net.total, fee: net, discount: off, adjusted: adjustment != nil, planFee: planFee))
            index += months
        }
        return result
    }

    /// The day a billing cycle starting in `month` ("yyyy-MM") begins for a member who joined at `joinedOn`.
    public static func cycleStartDate(month: String, joinedOn: Double) -> Double {
        startDate(monthIndex(month), joinedOn: joinedOn)
    }

    /// The cycles a discount can start or stop at: every cycle begun by `now`, plus the next one. Each starts on the
    /// member's plan cycle boundary, so a discount lines up with the bills.
    /// With `payments`, each choice says whether its bill already has a payment (`isPaid`).
    public static func cycleChoices(member: Member, history: [MemberPlanHistory], adjustments: [MemberBillAdjustment], discounts: [MemberDiscount] = [], payments: [Payment] = [], now: Double) -> [CycleChoice] {
        let begun = cycles(member: member, history: history, adjustments: adjustments, now: now)
        let paidStarts = Set(settle(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, now: now).filter { $0.paid > 0 }.map { $0.cycle.start })
        var choices = begun.map { CycleChoice(startMonth: monthKey($0.start), lastMonth: monthKey($0.start + $0.months - 1), months: $0.months, fee: $0.fee, startDate: startDate($0.start, member: member, history: history), isPaid: paidStarts.contains($0.start)) }
        let next = (begun.last.map { $0.start + $0.months }) ?? monthIndex(MemberPlanHistory.monthKey(for: member.joinedOn))
        let key = monthKey(next)
        let (cycle, planFee) = terms(for: key, member: member, history: history)
        let fee = adjustments.first { !$0.isDeleted && $0.month == key }?.fee ?? planFee
        let nextMonths = span(of: key, cycle: cycle, history: history)
        choices.append(CycleChoice(startMonth: key, lastMonth: monthKey(next + nextMonths - 1), months: nextMonths, fee: fee, startDate: startDate(next, member: member, history: history)))
        return choices
    }

    /// The cycles a plan of `cycleMonths` months can start from. A start is dropped when the months it would bill
    /// overlap a cycle that already has a payment, so a paid August hides August for every plan, and hides July for
    /// a quarterly plan (July to September would run over it) while July stays open for a monthly one.
    public static func startChoices(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount], adjustments: [MemberBillAdjustment], payments: [Payment], cycleMonths: Int, now: Double) -> [CycleChoice] {
        let paidSpans = settle(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, now: now)
            .filter { $0.paid > 0 }
            .map { (first: $0.cycle.start, last: $0.cycle.start + $0.cycle.months - 1) }
        return cycleChoices(member: member, history: history, adjustments: adjustments, now: now).filter { choice in
            let first = monthIndex(choice.startMonth)
            let last = first + max(cycleMonths, 1) - 1
            return !paidSpans.contains { $0.first <= last && first <= $0.last }
        }
    }

    private static func offers(covering first: String, lastKey last: String, among discounts: [MemberDiscount]) -> [MemberDiscount] {
        discounts.filter { !$0.isDeleted && $0.overlaps(firstMonth: first, lastMonth: last) }.sorted { $0.fromMonth < $1.fromMonth }
    }

    private static func changeNote(_ entry: MemberPlanHistory) -> String? {
        entry.reason
    }

    /// One row per billing cycle that has begun, plus the next one, each with the plan in force at its first month.
    /// Unlike the bills themselves, a cycle before the member's first plan entry does not borrow that entry's plan:
    /// it is flagged `hasPlan == false` so the owner sets it.
    public static func timeline(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount], adjustments: [MemberBillAdjustment], payments: [Payment], now: Double) -> [PlanTimelineRow] {
        var rows: [PlanTimelineRow] = settle(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, now: now).map { item in
            let key = monthKey(item.cycle.start)
            let entry = MemberPlanHistory.entry(for: key, in: history)
            return PlanTimelineRow(
                startMonth: key,
                lastMonth: monthKey(item.cycle.start + item.cycle.months - 1),
                months: item.cycle.months,
                planId: entry?.planId,
                planName: entry?.title,
                hasPlan: entry != nil,
                isPaused: entry?.isPaused ?? false,
                note: entry.flatMap(changeNote),
                billingCycle: terms(for: key, member: member, history: history).0,
                gross: item.cycle.amount + item.cycle.discount,
                discount: item.cycle.discount,
                offers: offers(covering: key, lastKey: monthKey(item.cycle.start + item.cycle.months - 1), among: discounts),
                paid: item.paid,
                isUpcoming: false,
                startDate: startDate(item.cycle.start, member: member, history: history),
                endDate: startDate(item.cycle.start + item.cycle.months, member: member, history: history) - 86_400
            )
        }
        let next = (rows.last.map { monthIndex($0.startMonth) + $0.months }) ?? monthIndex(MemberPlanHistory.monthKey(for: member.joinedOn))
        let key = monthKey(next)
        let (cycle, planFee) = terms(for: key, member: member, history: history)
        let gross = adjustments.first { !$0.isDeleted && $0.month == key }?.fee ?? planFee
        let nextMonths = span(of: key, cycle: cycle, history: history)
        let lastKey = monthKey(next + nextMonths - 1)
        let net = MemberDiscount.net(of: gross, discounts: discounts, firstMonth: key, lastMonth: lastKey)
        let entry = MemberPlanHistory.entry(for: key, in: history)
        rows.append(PlanTimelineRow(startMonth: key, lastMonth: lastKey, months: nextMonths, planId: entry?.planId, planName: entry?.title,
                                    hasPlan: entry != nil, isPaused: entry?.isPaused ?? false, note: entry.flatMap(changeNote), billingCycle: cycle, gross: gross.total, discount: gross.total - net.total,
                                    offers: offers(covering: key, lastKey: lastKey, among: discounts), paid: 0, isUpcoming: true,
                                    startDate: startDate(next, member: member, history: history),
                                    endDate: startDate(next + nextMonths, member: member, history: history) - 86_400))
        return rows
    }

    /// True when adding `newHistory` entries would change a cycle that already has a payment. A paid bill keeps the
    /// plan it was paid on; the change can start from a later cycle instead.
    public static func planChangeTouchesPaidCycle(member: Member, oldHistory: [MemberPlanHistory], newHistory: [MemberPlanHistory], discounts: [MemberDiscount], newDiscounts: [MemberDiscount]? = nil, adjustments: [MemberBillAdjustment], payments: [Payment], now: Double) -> Bool {
        let before = settle(member: member, history: oldHistory, discounts: discounts, adjustments: adjustments, payments: payments, now: now)
        let after = settle(member: member, history: newHistory, discounts: newDiscounts ?? discounts, adjustments: adjustments, payments: payments, now: now)
        for item in before where item.paid > 0 {
            guard let match = after.first(where: { $0.cycle.start == item.cycle.start }) else { return true }
            if match.cycle.fee != item.cycle.fee || match.cycle.months != item.cycle.months { return true }
        }
        return false
    }

    /// True when swapping `old` discounts for `new` ones would change a cycle that already has a payment on it.
    /// A paid bill keeps the discount it was paid with; delete its payments first to change it.
    public static func changesPaidCycle(member: Member, history: [MemberPlanHistory], old: [MemberDiscount], new: [MemberDiscount], adjustments: [MemberBillAdjustment], payments: [Payment], now: Double) -> Bool {
        let before = settle(member: member, history: history, discounts: old, adjustments: adjustments, payments: payments, now: now)
        let after = settle(member: member, history: history, discounts: new, adjustments: adjustments, payments: payments, now: now)
        for item in before where item.paid > 0 {
            guard let match = after.first(where: { $0.cycle.start == item.cycle.start }) else { return true }
            if match.cycle.fee != item.cycle.fee { return true }
        }
        return false
    }

    /// Total charged from the joining month up to and including the month of `now`.
    public static func charged(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount] = [], adjustments: [MemberBillAdjustment] = [], now: Double) -> Int {
        cycles(member: member, history: history, discounts: discounts, adjustments: adjustments, now: now).reduce(0) { $0 + $1.amount }
    }

    /// The cycle covering `month` with what the plan charges for it, for editing that bill. Nil when no bill exists
    /// for the month (before joining, or after the current cycle).
    public static func billTerms(member: Member, history: [MemberPlanHistory], adjustments: [MemberBillAdjustment], month: String, now: Double) -> BillTerms? {
        let index = monthIndex(month)
        guard let cycle = cycles(member: member, history: history, adjustments: adjustments, now: now)
            .first(where: { index >= $0.start && index < $0.start + $0.months }) else { return nil }
        let start = monthKey(cycle.start)
        return BillTerms(cycleStart: start, months: cycle.months, planFee: cycle.planFee,
                         adjustment: adjustments.first { !$0.isDeleted && $0.month == start })
    }

    /// Each cycle with how much of it the payments cover. A payment tagged with a month goes to the cycle covering
    /// that month first. Whatever is untagged, or more than its month needed, then goes to the oldest unpaid cycle.
    static func settle(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount] = [], adjustments: [MemberBillAdjustment] = [], payments: [Payment], now: Double) -> [(cycle: Cycle, paid: Int)] {
        let all = cycles(member: member, history: history, discounts: discounts, adjustments: adjustments, now: now)
        var paid = Array(repeating: 0, count: all.count)
        var pool = 0
        for payment in payments where !payment.isDeleted {
            if let month = payment.forMonth,
               let i = all.firstIndex(where: { monthIndex(month) >= $0.start && monthIndex(month) < $0.start + $0.months }) {
                let applied = min(payment.amount, max(all[i].amount - paid[i], 0))
                paid[i] += applied
                pool += payment.amount - applied
            } else {
                pool += payment.amount
            }
        }
        for i in all.indices {
            let applied = min(max(pool, 0), max(all[i].amount - paid[i], 0))
            paid[i] += applied
            pool -= applied
        }
        return all.indices.map { (all[$0], paid[$0]) }
    }

    /// Each cycle's charge and payment split by service. A payment is shared across cardio, strength and personal
    /// training in the same proportion as the fees, so a part payment is part of each. Any rounding left over goes
    /// to the last service with a fee.
    static func settleByCategory(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount] = [], adjustments: [MemberBillAdjustment] = [], payments: [Payment], now: Double) -> [(start: Int, charged: MemberFee, paid: MemberFee)] {
        settle(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, now: now).map { item in
            let fee = item.cycle.fee
            return (item.cycle.start, fee, share(of: item.paid, fee: fee))
        }
    }

    /// `amount` spread over the services in the proportion of `fee` (all on cardio when `fee` is empty). Unlike `share`,
    /// `amount` may be more than the fee; the rounding leftover goes to the largest service.
    public static func split(_ amount: Int, like fee: MemberFee) -> MemberFee {
        guard fee.total > 0 else { return MemberFee(cardio: amount) }
        var parts = [fee.cardio, fee.strength, fee.personal].map { $0 * amount / fee.total }
        let big = parts.indices.max { [fee.cardio, fee.strength, fee.personal][$0] < [fee.cardio, fee.strength, fee.personal][$1] } ?? 0
        parts[big] += amount - parts.reduce(0, +)
        return MemberFee(cardio: parts[0], strength: parts[1], personal: parts[2])
    }

    static func share(of paid: Int, fee: MemberFee) -> MemberFee {
        guard fee.total > 0, paid > 0 else { return MemberFee() }
        let amounts = [fee.cardio, fee.strength, fee.personal]
        let total = fee.total
        let capped = min(paid, total)
        var parts = amounts.map { $0 * capped / total }
        // Rounding leftover goes one rupee at a time to the service with the largest remainder that still has room,
        // so no service is ever given more than it charges.
        var leftover = capped - parts.reduce(0, +)
        while leftover > 0 {
            var best = -1
            for i in amounts.indices where parts[i] < amounts[i] {
                if best < 0 || amounts[i] * capped % total > amounts[best] * capped % total { best = i }
            }
            guard best >= 0 else { break }
            parts[best] += 1
            leftover -= 1
        }
        return MemberFee(cardio: parts[0], strength: parts[1], personal: parts[2])
    }

    /// Cycles that still have something owing, oldest first. This is the breakdown behind the lump-sum balance.
    public static func pending(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount] = [], adjustments: [MemberBillAdjustment] = [], payments: [Payment], now: Double) -> [PendingCycle] {
        settle(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, now: now)
            .filter { $0.paid < $0.cycle.amount }
            .map { item in
                let key = monthKey(item.cycle.start)
                return PendingCycle(startMonth: key, months: item.cycle.months, charged: item.cycle.amount, paid: item.paid,
                                    planName: MemberPlanHistory.entry(for: key, in: history)?.title,
                                    billingCycle: terms(for: key, member: member, history: history).0,
                                    startDate: startDate(item.cycle.start, member: member, history: history),
                                    endDate: startDate(item.cycle.start + item.cycle.months, member: member, history: history) - 86_400)
            }
    }

    /// The 12 months of `year`, each with whether it is paid. Payments are applied to the oldest charge first, so an
    /// old unpaid month stays unpaid until enough has been paid to cover it. A month inside a multi-month cycle
    /// shows that cycle's status. Months before joining or after the current cycle have no status.
    public static func monthly(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount] = [], adjustments: [MemberBillAdjustment] = [], payments: [Payment], year: Int, now: Double) -> [MonthDue] {
        let settled = settle(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, now: now)
        return (1...12).map { month in
            let index = year * 12 + (month - 1)
            let key = monthKey(index)
            guard let found = settled.first(where: { index >= $0.cycle.start && index < $0.cycle.start + $0.cycle.months }) else {
                return MonthDue(month: key, charged: 0, paid: 0, status: nil, cycleStart: nil)
            }
            let status: DueStatus = found.paid >= found.cycle.amount ? .paid : (found.paid > 0 ? .partial : .unpaid)
            return MonthDue(month: key, charged: found.cycle.amount, paid: found.paid, status: status, cycleStart: monthKey(found.cycle.start), discount: found.cycle.discount, isAdjusted: found.cycle.adjusted)
        }
    }

    public static func dues(member: Member, history: [MemberPlanHistory], discounts: [MemberDiscount] = [], adjustments: [MemberBillAdjustment] = [], payments: [Payment], now: Double) -> MemberDues {
        let paid = payments.filter { !$0.isDeleted }.reduce(0) { $0 + $1.amount }
        return MemberDues(memberId: member.id, charged: charged(member: member, history: history, discounts: discounts, adjustments: adjustments, now: now), paid: paid)
    }

    /// The billing terms for `month`: the history entry in force, else the earliest entry (months before it were
    /// recorded later), else what the member has now.
    /// Months a cycle starting in `key` covers: the plan's length, or for a custom period the months up to the one
    /// the next cycle starts in.
    private static func span(of key: String, cycle: BillingCycle, history: [MemberPlanHistory]) -> Int {
        guard let entry = MemberPlanHistory.entry(for: key, in: history), entry.month == key, let end = entry.customEnd else { return cycle.months }
        return max(1, monthIndex(MemberPlanHistory.monthKey(for: end + 86_400)) - monthIndex(key))
    }

    /// When the next cycle starts and how many months it covers, for showing "every month on the 1st". Nil only
    /// if the member's cycles can't be laid out.
    public static func nextCycle(member: Member, history: [MemberPlanHistory], now: Double) -> (start: Double, months: Int)? {
        let begun = cycles(member: member, history: history, now: now)
        let next = (begun.last.map { $0.start + $0.months }) ?? monthIndex(MemberPlanHistory.monthKey(for: member.joinedOn))
        let key = monthKey(next)
        let (cycle, _) = terms(for: key, member: member, history: history)
        return (startDate(next, member: member, history: history), span(of: key, cycle: cycle, history: history))
    }

    /// A custom period's last day, set to the member's joining time of day (UTC) like every other cycle boundary.
    public static func customEnd(day: Double, joinedOn: Double) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let time = calendar.dateComponents([.hour, .minute, .second], from: Date(timeIntervalSince1970: joinedOn))
        var date = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: day))
        date.hour = time.hour
        date.minute = time.minute
        date.second = time.second
        return calendar.date(from: date)?.timeIntervalSince1970 ?? day
    }

    /// Months a custom period starting in `startMonth` and ending on `end` takes, or 0 when the next cycle would start in the
    /// same month (the period must reach the end of its first month at least).
    public static func customMonths(startMonth: String, end: Double) -> Int {
        max(0, monthIndex(MemberPlanHistory.monthKey(for: end + 86_400)) - monthIndex(startMonth))
    }

    /// When the cycle starting in month `index` begins: counted from the joining day, or from the day after the latest
    /// custom period that began before it (that is how a custom period moves the billing day).
    private static func startDate(_ index: Int, member: Member, history: [MemberPlanHistory]) -> Double {
        var latest: MemberPlanHistory?
        for entry in history where entry.customEnd != nil && monthIndex(entry.month) < index {
            if let current = latest, (current.month, current.createdAt) >= (entry.month, entry.createdAt) { continue }
            // An entry replaced by a newer one in the same month no longer counts.
            if MemberPlanHistory.entry(for: entry.month, in: history)?.id != entry.id { continue }
            latest = entry
        }
        return startDate(index, joinedOn: (latest?.customEnd).map { $0 + 86_400 } ?? member.joinedOn)
    }

    private static func terms(for month: String, member: Member, history: [MemberPlanHistory]) -> (BillingCycle, MemberFee) {
        if let entry = MemberPlanHistory.entry(for: month, in: history) ?? history.min(by: { $0.month < $1.month }) {
            // A pause bills nothing, one month at a time, so a plan picked later can start in any month.
            if entry.isPaused { return (.monthly, MemberFee()) }
            return (entry.billingCycle, entry.fee)
        }
        return (member.billingCycle, member.fee)
    }

    /// When the cycle starting in month `index` begins: the joining day of that month (clamped in short months), at the joining time, UTC.
    private static func startDate(_ index: Int, joinedOn: Double) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let joined = calendar.dateComponents([.day, .hour, .minute, .second], from: Date(timeIntervalSince1970: joinedOn))
        let first = DateComponents(year: index / 12, month: index % 12 + 1, day: 1)
        guard let firstDay = calendar.date(from: first), let length = calendar.range(of: .day, in: .month, for: firstDay)?.count else { return joinedOn }
        let start = DateComponents(year: index / 12, month: index % 12 + 1, day: min(joined.day ?? 1, length),
                                   hour: joined.hour ?? 0, minute: joined.minute ?? 0, second: joined.second ?? 0)
        return calendar.date(from: start)?.timeIntervalSince1970 ?? joinedOn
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

/// Splits one payment across the months the owner ticked, so each month gets its own payment record.
public enum PaymentSplitter {

    /// Fills the ticked months oldest first, up to each month's balance. Any extra goes on the last month, where it
    /// overflows to the oldest unpaid cycle. With no months ticked the payment stays untagged (an advance).
    public static func split(amount: Int, across months: [PendingCycle]) -> [(month: String?, amount: Int)] {
        guard amount > 0 else { return [] }
        let ordered = months.sorted { $0.startMonth < $1.startMonth }
        guard !ordered.isEmpty else { return [(nil, amount)] }
        var remaining = amount
        var result: [(month: String?, amount: Int)] = []
        for cycle in ordered where remaining > 0 {
            let part = min(remaining, max(cycle.balance, 0))
            if part > 0 {
                result.append((cycle.startMonth, part))
                remaining -= part
            }
        }
        if remaining > 0 {
            if result.isEmpty {
                result.append((ordered[ordered.count - 1].startMonth, remaining))
            } else {
                result[result.count - 1].amount += remaining
            }
        }
        return result
    }
}
