import Foundation

public enum MemberStatus: String, Codable, Sendable, CaseIterable {
    case active
    case inactive
}

/// A gym member (the gym's customer). Dates are epoch seconds.
public struct Member: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var orgId: String
    public var name: String
    public var phone: String
    public var joinedOn: Double
    public var notes: String?
    public var status: MemberStatus
    public var createdAt: Double
    public var updatedAt: Double
    public var deletedAt: Double?

    public init(
        id: String = UUID().uuidString,
        orgId: String,
        name: String,
        phone: String = "",
        joinedOn: Double = Date().timeIntervalSince1970,
        notes: String? = nil,
        status: MemberStatus = .active,
        createdAt: Double = Date().timeIntervalSince1970,
        updatedAt: Double = Date().timeIntervalSince1970,
        deletedAt: Double? = nil
    ) {
        self.id = id
        self.orgId = orgId
        self.name = name
        self.phone = phone
        self.joinedOn = joinedOn
        self.notes = notes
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
