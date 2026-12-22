import Foundation
import SkipFirebaseCore
import SkipFirebaseFirestore
import ManiLogger

private let logger = AppLogger(category: .network)

/// Raw Firestore document: its id plus the untyped field map.
public struct StoreDocument: @unchecked Sendable {
    public let id: String
    public let data: [String: Any]

    public init(id: String, data: [String: Any]) {
        self.id = id
        self.data = data
    }
}

/// Seam over Firestore so services can be tested without a backend. Grows as slices need more of it.
public protocol FirestoreStoring: Sendable {
    /// Returns `nil` when the document does not exist.
    func getDocument(path: String) async throws -> StoreDocument?
    /// Documents in the collection at `path`. With `updatedAfter`, only those whose `serverUpdatedAt` is later.
    func getDocuments(path: String, updatedAfter: Date?) async throws -> [StoreDocument]
    /// Writes and waits for the server's answer. Returns when the server accepted it, throws when it refused it.
    /// While offline this waits until the connection is back (no timeout yet).
    func commitData(_ data: [String: Any], path: String, merge: Bool) async throws
    /// Not async on purpose: Firestore queues the write offline and only acknowledges it once online.
    func setData(_ data: [String: Any], path: String, merge: Bool) throws
}

private struct UncheckedSendable<T>: @unchecked Sendable {
    let value: T
}

public final class FirebaseFirestoreStore: FirestoreStoring, @unchecked Sendable {
    private struct NotConfigured: Error {}

    /// Resolved on access, not at init. Throws instead of crashing when Firebase isn't configured.
    private func database() throws -> Firestore {
        guard FirebaseApp.app() != nil else { throw NotConfigured() }
        return Firestore.firestore()
    }

    public init() {}

    public func getDocument(path: String) async throws -> StoreDocument? {
        let snapshot = try await database().document(path).getDocument()
        guard snapshot.exists else { return nil }
        return StoreDocument(id: snapshot.documentID, data: snapshot.data() ?? [:])
    }

    public func getDocuments(path: String, updatedAfter: Date?) async throws -> [StoreDocument] {
        var query: Query = try database().collection(path)
        if let updatedAfter { query = query.whereField("serverUpdatedAt", isGreaterThan: Timestamp(date: updatedAfter)) }
        let snapshot = try await query.getDocuments()
        return snapshot.documents.map { StoreDocument(id: $0.documentID, data: $0.data()) }
    }

    public func commitData(_ data: [String: Any], path: String, merge: Bool) async throws {
        try await database().document(path).setData(Self.resolvingSentinels(data), merge: merge)
    }

    public func setData(_ data: [String: Any], path: String, merge: Bool) throws {
        #if os(Android)
        // skip-firebase's setData is async; fire it from a task to keep the protocol's offline-queued contract.
        let write = UncheckedSendable(value: (try database().document(path), Self.resolvingSentinels(data)))
        Task {
            do { try await write.value.0.setData(write.value.1, merge: merge) } catch { logger.error("setData failed: \(error)") }
        }
        #else
        try database().document(path).setData(Self.resolvingSentinels(data), merge: merge)
        #endif
    }
}

public enum StoreSentinel {
    /// Replaced by the server's commit time. Sync cursors use it because client clocks drift.
    public static let serverTimestamp = "__gym_server_timestamp__"
}

extension FirebaseFirestoreStore {
    static func resolvingSentinels(_ data: [String: Any]) -> [String: Any] {
        data.mapValues { value in
            if let string = value as? String, string == StoreSentinel.serverTimestamp { return FieldValue.serverTimestamp() }
            return value
        }
    }
}

extension String {
    static let users = "users"
    static let gyms = "gyms"
}
