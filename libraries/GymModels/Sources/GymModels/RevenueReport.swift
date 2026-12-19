import Foundation

/// Money collected in one month. `month` is "yyyy-MM" in UTC.
public struct MonthRevenue: Identifiable, Hashable, Sendable {
    public var month: String
    public var amount: Int
    /// How many payments made up the amount.
    public var count: Int

    public init(month: String, amount: Int, count: Int) {
        self.month = month
        self.amount = amount
        self.count = count
    }

    public var id: String { month }
}

/// Revenue is what was actually received, counted by the date of each payment, never by what members were charged.
public enum RevenueReport {

    /// The 12 months of `year`, each with the payments received in it.
    public static func monthly(payments: [Payment], year: Int) -> [MonthRevenue] {
        let live = payments.filter { !$0.isDeleted }
        return (1...12).map { month in
            let key = String(year) + "-" + (month < 10 ? "0" : "") + String(month)
            let inMonth = live.filter { MemberPlanHistory.monthKey(for: $0.paidOn) == key }
            return MonthRevenue(month: key, amount: inMonth.reduce(0) { $0 + $1.amount }, count: inMonth.count)
        }
    }

    /// Total received in `year` for each payment mode that was used, largest first.
    public static func byMode(payments: [Payment], year: Int) -> [(mode: PaymentMode, amount: Int)] {
        let inYear = payments.filter { !$0.isDeleted && MemberPlanHistory.monthKey(for: $0.paidOn).hasPrefix(String(year) + "-") }
        return PaymentMode.allCases
            .map { mode in (mode: mode, amount: inYear.filter { $0.mode == mode }.reduce(0) { $0 + $1.amount }) }
            .filter { $0.amount > 0 }
            .sorted { $0.amount > $1.amount }
    }

    /// Years to offer in the filter: from the first payment's year to the current year, newest first.
    public static func years(payments: [Payment], now: Double) -> [Int] {
        let current = Int(MemberPlanHistory.monthKey(for: now).prefix(4)) ?? 1970
        let first = payments.filter { !$0.isDeleted }
            .compactMap { Int(MemberPlanHistory.monthKey(for: $0.paidOn).prefix(4)) }
            .min() ?? current
        return Array(min(first, current)...current).reversed()
    }
}
