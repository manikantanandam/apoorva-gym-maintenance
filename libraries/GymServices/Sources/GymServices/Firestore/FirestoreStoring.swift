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

    public func setData(_ data: [String: Any], path: String, merge: Bool) throws {
        #if os(Android)
        // skip-firebase's setData is async; fire it from a task to keep the protocol's offline-queued contract.
        let write = UncheckedSendable(value: (try database().document(path), data))
        Task {
            do { try await write.value.0.setData(write.value.1, merge: merge) } catch { logger.error("setData failed: \(error)") }
        }
        #else
        try database().document(path).setData(data, merge: merge)
        #endif
    }
}

extension String {
    static let users = "users"
    static let gyms = "gyms"
}
