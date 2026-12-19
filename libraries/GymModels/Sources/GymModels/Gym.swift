import Foundation

/// The `gyms/{gymId}` doc. Timestamps are seconds since 1970 in UTC.
public struct Gym: Sendable, Identifiable, Equatable {
    public let id: String
    public var name: String
    public let ownerUid: String
    public let createdAt: TimeInterval
    public var updatedTimestamp: TimeInterval
    public var isDeleted: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        ownerUid: String,
        createdAt: TimeInterval = Date().timeIntervalSince1970,
        updatedTimestamp: TimeInterval = Date().timeIntervalSince1970,
        isDeleted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.ownerUid = ownerUid
        self.createdAt = createdAt
        self.updatedTimestamp = updatedTimestamp
        self.isDeleted = isDeleted
    }
}
