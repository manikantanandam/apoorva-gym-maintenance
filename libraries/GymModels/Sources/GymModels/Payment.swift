import Foundation

public enum PaymentMode: String, Codable, Sendable, CaseIterable {
    case cash
    case upi
    case card
    case other

    public var title: String {
        switch self {
        case .cash: "Cash"
        case .upi: "UPI"
        case .card: "Card"
        case .other: "Other"
        }
    }
}

/// Money a member paid. Many payments can cover one due, which is how partial payments work.
/// Payments are append-only: a mistake is fixed by soft-deleting it and adding a new one.
/// Dates are epoch seconds (UTC). Money is whole units of the gym's currency (`Gym.currency`).
public struct Payment: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var gymId: String
    public var memberId: String
    public var amount: Int
    public var paidOn: Double
    public var mode: PaymentMode
    public var note: String?
    /// The receipt or bill number the owner wrote for this payment, or nil when none was given.
    public var billNumber: String?
    /// The first month ("yyyy-MM", UTC) of the cycle this payment is for, or nil when it is not tied to a month.
    /// Several payments can share a month, which is how a month is paid in instalments.
    public var forMonth: String?
    public var createdAt: Double
    public var updatedAt: Double
    public var deletedAt: Double?

    public init(
        id: String = UUID().uuidString,
        gymId: String,
        memberId: String,
        amount: Int,
        paidOn: Double = Date().timeIntervalSince1970,
        mode: PaymentMode = .cash,
        note: String? = nil,
        billNumber: String? = nil,
        forMonth: String? = nil,
        createdAt: Double = Date().timeIntervalSince1970,
        updatedAt: Double = Date().timeIntervalSince1970,
        deletedAt: Double? = nil
    ) {
        self.id = id
        self.gymId = gymId
        self.memberId = memberId
        self.amount = amount
        self.paidOn = paidOn
        self.mode = mode
        self.note = note
        self.billNumber = billNumber
        self.forMonth = forMonth
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    public var isDeleted: Bool { deletedAt != nil }
}
