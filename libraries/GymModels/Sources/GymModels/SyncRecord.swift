import Foundation

/// A record that lives in local SQLite and mirrors to `gyms/{gymId}/{collection}/{id}` in Firestore.
public protocol SyncRecord: Codable, Sendable {
    static var collection: String { get }
    var id: String { get }
    var gymId: String { get }
    /// Epoch seconds of the last change. The newer copy wins when local and remote differ.
    var syncedAt: Double { get }
}

/// How a write that waited for Firestore ended.
public enum RemoteWriteResult: Sendable, Equatable {
    /// The server accepted it.
    case confirmed
    /// Not confirmed in time (offline or slow), but Firestore holds the write and sends it once connected.
    case queued
    /// The server refused it (rules, not signed in). Nothing was changed.
    case rejected(String)
}

public enum RemoteWriteError: Error, Equatable, Sendable {
    case rejected(String)
}

extension Member: SyncRecord {
    public static var collection: String { "members" }
    public var syncedAt: Double { updatedAt }
}

extension MembershipPlan: SyncRecord {
    public static var collection: String { "plans" }
    public var syncedAt: Double { updatedAt }
}

extension Payment: SyncRecord {
    public static var collection: String { "payments" }
    public var syncedAt: Double { updatedAt }
}

extension MemberDiscount: SyncRecord {
    public static var collection: String { "discounts" }
    public var syncedAt: Double { updatedAt }
}

extension MemberBillAdjustment: SyncRecord {
    public static var collection: String { "adjustments" }
    public var syncedAt: Double { updatedAt }
}

/// Plan history is written once and never edited, so its creation time is its change time.
extension MemberPlanHistory: SyncRecord {
    public static var collection: String { "planHistory" }
    public var syncedAt: Double { createdAt }
}
