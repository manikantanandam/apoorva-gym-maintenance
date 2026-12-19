import Foundation

/// The `gyms/{gymId}` doc. Timestamps are seconds since 1970 in UTC.
public struct Gym: Sendable, Identifiable, Equatable {
    public let id: String
    public var name: String
    /// ISO 4217 code for every amount in this gym, e.g. member fees.
    public var currency: String
    public var phone: String
    public var address: String
    public let ownerUid: String
    public let createdAt: TimeInterval
    public var updatedTimestamp: TimeInterval
    public var isDeleted: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        currency: String = "INR",
        phone: String = "",
        address: String = "",
        ownerUid: String,
        createdAt: TimeInterval = Date().timeIntervalSince1970,
        updatedTimestamp: TimeInterval = Date().timeIntervalSince1970,
        isDeleted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.currency = currency
        self.phone = phone
        self.address = address
        self.ownerUid = ownerUid
        self.createdAt = createdAt
        self.updatedTimestamp = updatedTimestamp
        self.isDeleted = isDeleted
    }

    /// Currencies the gym can pick for its amounts.
    public static let supportedCurrencies = ["INR", "USD", "EUR", "GBP", "AED", "SGD"]
}
