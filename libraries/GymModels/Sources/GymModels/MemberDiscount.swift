import Foundation

public enum DiscountKind: String, Codable, Sendable, CaseIterable {
    /// A share of each billing cycle's fee, 1 to 100.
    case percent
    /// A fixed amount off each billing cycle, in whole units of the gym's currency.
    case amount

    public var title: String {
        switch self {
        case .percent: "Percent"
        case .amount: "Amount"
        }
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

    /// What this discount takes off a charge of `total`, never more than the charge itself.
    public func amountOff(_ total: Int) -> Int {
        let off = kind == .percent ? total * min(max(value, 0), 100) / 100 : max(value, 0)
        return min(off, max(total, 0))
    }

    /// "10% off" or "₹200 off", with the currency formatted like the rest of the app.
    public func label(currency: String) -> String {
        switch kind {
        case .percent: "\(value)% off"
        case .amount: (currency == "INR" ? "₹\(value)" : "\(value) \(currency)") + " off"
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
