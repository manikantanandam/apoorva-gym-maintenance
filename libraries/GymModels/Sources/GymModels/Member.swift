import Foundation

public enum MemberStatus: String, Codable, Sendable, CaseIterable {
    case active
    case inactive
}

public enum BillingCycle: String, Codable, Sendable, CaseIterable {
    case monthly
    case quarterly
    case halfYearly
    case yearly

    public var title: String {
        switch self {
        case .monthly: "Monthly"
        case .quarterly: "Quarterly"
        case .halfYearly: "Half-yearly"
        case .yearly: "Yearly"
        }
    }

    public var months: Int {
        switch self {
        case .monthly: 1
        case .quarterly: 3
        case .halfYearly: 6
        case .yearly: 12
        }
    }
}

/// What a member is charged each billing cycle, split by what they use. Whole units of the gym's currency (`Gym.currency`).
public struct MemberFee: Codable, Hashable, Sendable {
    public var cardio: Int
    public var strength: Int
    public var personal: Int

    public init(cardio: Int = 0, strength: Int = 0, personal: Int = 0) {
        self.cardio = cardio
        self.strength = strength
        self.personal = personal
    }

    public var total: Int { cardio + strength + personal }
}

/// A gym member (the gym's customer). Dates are epoch seconds (UTC). Money is whole units of the gym's currency (`Gym.currency`).
public struct Member: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var gymId: String
    public var name: String
    public var phone: String
    public var joinedOn: Double
    public var notes: String?
    public var billingCycle: BillingCycle
    public var fee: MemberFee
    /// The plan the member is on now, or nil for custom fees. Past months live in `MemberPlanHistory`.
    public var planId: String?
    public var status: MemberStatus
    public var createdAt: Double
    public var updatedAt: Double
    public var deletedAt: Double?

    public init(
        id: String = UUID().uuidString,
        gymId: String,
        name: String,
        phone: String = "",
        joinedOn: Double = Date().timeIntervalSince1970,
        notes: String? = nil,
        billingCycle: BillingCycle = .monthly,
        fee: MemberFee = MemberFee(),
        planId: String? = nil,
        status: MemberStatus = .active,
        createdAt: Double = Date().timeIntervalSince1970,
        updatedAt: Double = Date().timeIntervalSince1970,
        deletedAt: Double? = nil
    ) {
        self.id = id
        self.gymId = gymId
        self.name = name
        self.phone = phone
        self.joinedOn = joinedOn
        self.notes = notes
        self.billingCycle = billingCycle
        self.fee = fee
        self.planId = planId
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    public var isDeleted: Bool { deletedAt != nil }

    /// Up to two letters for an avatar, e.g. "Ravi Kumar" -> "RK".
    public var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap { $0.first }
        return String(letters).uppercased()
    }
}
