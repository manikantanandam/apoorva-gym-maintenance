import Foundation

public enum DiscountKind: String, Codable, Sendable, CaseIterable {
    /// A share of each billing cycle's fee, 1 to 100.
    case percent
    /// A fixed amount off each billing cycle, in whole units of the gym's currency.
    case amount
    /// The member pays this fixed amount for each billing cycle; the discount is whatever that takes off the fee.
    case final

    public var title: String {
        switch self {
        case .percent: "Percent"
        case .amount: "Discount amount"
        case .final: "Final amount"
        }
    }
}

/// One billing cycle a discount can start or stop at, with what it charges before any discount.
public struct CycleChoice: Identifiable, Hashable, Sendable {
    /// First and last month of the cycle, "yyyy-MM" in UTC.
    public var startMonth: String
    public var lastMonth: String
    public var months: Int
    /// The plan's fees for the cycle (or the adjusted fees), before discounts.
    public var fee: MemberFee
    /// The day the cycle begins (the member's joining day in `startMonth`), epoch seconds.
    public var startDate: Double
    /// True when a payment has been recorded against this cycle's bill, so nothing that changes it can be applied.
    public var isPaid: Bool
    public var id: String { startMonth }

    public init(startMonth: String, lastMonth: String, months: Int, fee: MemberFee, startDate: Double = 0, isPaid: Bool = false) {
        self.startMonth = startMonth
        self.lastMonth = lastMonth
        self.months = months
        self.fee = fee
        self.startDate = startDate
        self.isPaid = isPaid
    }
}

/// A discount a member gets for a run of months. It applies to every billing cycle that starts from `fromMonth`
/// through `toMonth` (open-ended while `toMonth` is nil).
///
/// A discount is never edited once past months depend on it. To stop it, set `toMonth` to the last discounted month.
/// To resume later, add a new discount, which leaves the months in between charged in full.
public struct MemberDiscount: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var gymId: String
    public var memberId: String
    public var kind: DiscountKind
    public var value: Int
    /// For an `.amount` discount, how much of `value` comes off cardio, strength and personal training; for a `.final`
    /// one, what each service is charged. Nil splits it in proportion to the cycle's fees.
    public var split: MemberFee?
    /// First discounted month, "yyyy-MM" in UTC.
    public var fromMonth: String
    /// Last discounted month, or nil while the discount is running.
    public var toMonth: String?
    public var note: String?
    public var createdAt: Double
    public var updatedAt: Double
    public var deletedAt: Double?

    public init(
        id: String = UUID().uuidString,
        gymId: String,
        memberId: String,
        kind: DiscountKind,
        value: Int,
        split: MemberFee? = nil,
        fromMonth: String,
        toMonth: String? = nil,
        note: String? = nil,
        createdAt: Double = Date().timeIntervalSince1970,
        updatedAt: Double = Date().timeIntervalSince1970,
        deletedAt: Double? = nil
    ) {
        self.id = id
        self.gymId = gymId
        self.memberId = memberId
        self.kind = kind
        self.value = value
        self.split = split
        self.fromMonth = fromMonth
        self.toMonth = toMonth
        self.note = note
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    public var isDeleted: Bool { deletedAt != nil }

    /// True when a cycle starting in `month` ("yyyy-MM") gets this discount.
    public func covers(month: String) -> Bool {
        guard !isDeleted, month >= fromMonth else { return false }
        guard let toMonth else { return true }
        return month <= toMonth
    }

    /// True when a billing cycle running from `firstMonth` to `lastMonth` ("yyyy-MM") gets this discount. A discount that
    /// starts or stops in the middle of a cycle still applies to that cycle.
    public func overlaps(firstMonth: String, lastMonth: String) -> Bool {
        guard !isDeleted, fromMonth <= lastMonth else { return false }
        guard let toMonth else { return true }
        return toMonth >= firstMonth
    }

    /// What this discount takes off each service of `fee`, never more than that service charges.
    public func cut(from fee: MemberFee) -> MemberFee {
        if let split {
            if kind == .amount {
                return MemberFee(cardio: min(max(split.cardio, 0), fee.cardio), strength: min(max(split.strength, 0), fee.strength),
                                 personal: min(max(split.personal, 0), fee.personal))
            }
            if kind == .final {
                return MemberFee(cardio: max(fee.cardio - split.cardio, 0), strength: max(fee.strength - split.strength, 0),
                                 personal: max(fee.personal - split.personal, 0))
            }
        }
        return DuesCalculator.share(of: amountOff(fee.total), fee: fee)
    }

    /// What this discount takes off a charge of `total`, never more than the charge itself.
    public func amountOff(_ total: Int) -> Int {
        let off: Int
        switch kind {
        case .percent: off = total * min(max(value, 0), 100) / 100
        case .amount: off = max(value, 0)
        case .final: off = total - max(value, 0)
        }
        return min(max(off, 0), max(total, 0))
    }

    /// What a cycle of `gross` fees costs after every discount in `discounts` that runs in `firstMonth`...`lastMonth`.
    /// Together they never take a service below zero.
    public static func net(of gross: MemberFee, discounts: [MemberDiscount], firstMonth: String, lastMonth: String) -> MemberFee {
        let active = discounts.filter { $0.overlaps(firstMonth: firstMonth, lastMonth: lastMonth) }
        var cut = MemberFee()
        for discount in active where discount.kind != .final {
            let part = discount.cut(from: gross)
            cut = MemberFee(cardio: min(cut.cardio + part.cardio, gross.cardio), strength: min(cut.strength + part.strength, gross.strength),
                            personal: min(cut.personal + part.personal, gross.personal))
        }
        var net = MemberFee(cardio: gross.cardio - cut.cardio, strength: gross.strength - cut.strength, personal: gross.personal - cut.personal)
        // A final amount is a price, not a cut: it never stacks with itself, and it only lowers what the other
        // discounts left, so the member pays whichever is less.
        for discount in active where discount.kind == .final {
            let price = discount.cut(from: gross)
            net = MemberFee(cardio: min(net.cardio, gross.cardio - price.cardio), strength: min(net.strength, gross.strength - price.strength),
                            personal: min(net.personal, gross.personal - price.personal))
        }
        return net
    }

    /// "10% off" or "₹200 off", with the currency formatted like the rest of the app.
    public func label(currency: String) -> String {
        switch kind {
        case .percent: "\(value)% off"
        case .amount: (currency == "INR" ? "₹\(value)" : "\(value) \(currency)") + " off"
        case .final: "Pays " + (currency == "INR" ? "₹\(value)" : "\(value) \(currency)")
        }
    }

    /// "2026-03" for the month `date` falls in on this device, so a picked date never slips a month through UTC.
    public static func monthKey(of date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        let month = parts.month ?? 1
        return String(parts.year ?? 1970) + "-" + (month < 10 ? "0" : "") + String(month)
    }

    /// "2026-01" -> "2025-12".
    public static func month(before key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else { return key }
        let index = year * 12 + (month - 1) - 1
        let m = index % 12 + 1
        return String(index / 12) + "-" + (m < 10 ? "0" : "") + String(m)
    }
}
