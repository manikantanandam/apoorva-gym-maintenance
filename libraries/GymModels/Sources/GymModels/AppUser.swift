import Foundation

public enum AppUserRole: String, Codable, Sendable {
    case standard
}

/// The `users/{uid}` profile doc. Per-gym roles come later through `gymMembership`.
public struct AppUser: Codable, Sendable {
    public let id: String
    public let name: String
    public let email: String
    public let role: AppUserRole
    public let status: String
    public let assignedGymIds: [String]
    /// Both timestamps are seconds since 1970 in UTC. Convert to the device time zone only for display.
    public let createdAt: TimeInterval
    public let updatedTimestamp: TimeInterval
    public var isDeleted: Bool

    public enum CodingKeys: String, CodingKey {
        case id, name, email, role, status, assignedGymIds, createdAt, updatedTimestamp, isDeleted
    }

    /// Lenient like Apoorva's: one missing or malformed field shouldn't make the whole profile undecodable.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        self.name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? "Unknown User"
        self.email = (try? container.decodeIfPresent(String.self, forKey: .email)) ?? ""
        self.role = (try? container.decodeIfPresent(AppUserRole.self, forKey: .role)) ?? .standard
        self.status = (try? container.decodeIfPresent(String.self, forKey: .status)) ?? "active"
        self.assignedGymIds = (try? container.decodeIfPresent([String].self, forKey: .assignedGymIds)) ?? []
        self.createdAt = (try? container.decodeIfPresent(TimeInterval.self, forKey: .createdAt)) ?? 0
        self.updatedTimestamp = (try? container.decodeIfPresent(TimeInterval.self, forKey: .updatedTimestamp)) ?? 0
        self.isDeleted = (try? container.decodeIfPresent(Bool.self, forKey: .isDeleted)) ?? false
    }
}
