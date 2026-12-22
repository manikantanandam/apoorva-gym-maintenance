import Foundation
import GymModels
import ManiLogger
import SkipFirebaseFirestore

private let logger = AppLogger(category: .network)

/// What a delta fetch returned: the decoded records and the newest server commit time seen, used as the next cursor.
public struct RecordFetchResult<Record: SyncRecord>: Sendable {
    public let records: [Record]
    public let latestServerUpdate: Date?

    public init(records: [Record], latestServerUpdate: Date?) {
        self.records = records
        self.latestServerUpdate = latestServerUpdate
    }
}

/// Mirrors one record type to `gyms/{gymId}/{collection}/{id}`. Every write stamps `serverUpdatedAt`, and delta
/// fetches filter on it, so edits made offline still reach other devices once they sync.
/// With no store (Firebase not configured, tests) pushes do nothing and fetches return nothing.
public final class RecordSync<Record: SyncRecord>: @unchecked Sendable {
    private let store: FirestoreStoring?

    public init(store: FirestoreStoring? = nil) {
        self.store = store
    }

    public var isEnabled: Bool { store != nil }

    /// Not async on purpose: Firestore queues the write offline, so saving never waits for the network,
    /// and a failed push never fails the local save.
    public func push(_ record: Record) {
        guard let store else { return }
        do {
            var data = try Firestore.Encoder().encode(record)
            data["serverUpdatedAt"] = StoreSentinel.serverTimestamp
            try store.setData(data, path: path(record.gymId, record.id), merge: true)
        } catch {
            logger.error("Pushing \(Record.collection) \(record.id) failed: \(error.localizedDescription)")
        }
    }

    /// Writes the record and waits for the server's answer, for changes that must not be lost or silently refused
    /// (deletes). Without a store (Firebase not configured) there is nothing to wait for, so it counts as queued.
    public func commit(_ record: Record) async -> RemoteWriteResult {
        guard let store else { return .queued }
        do {
            var data = try Firestore.Encoder().encode(record)
            data["serverUpdatedAt"] = StoreSentinel.serverTimestamp
            try await store.commitData(data, path: path(record.gymId, record.id), merge: true)
            return .confirmed
        } catch {
            logger.error("Committing \(Record.collection) \(record.id) failed: \(String(describing: error))")
            return .rejected(error.localizedDescription)
        }
    }

    /// Everything when `since` is nil, otherwise what the server committed after it. Throws when offline.
    public func fetch(gymId: String, since: Date?) async throws -> RecordFetchResult<Record> {
        guard let store else { return RecordFetchResult(records: [], latestServerUpdate: nil) }
        let documents = try await store.getDocuments(path: "\(String.gyms)/\(gymId)/\(Record.collection)", updatedAfter: since)
        var records: [Record] = []
        var latest: Date?
        for document in documents {
            var data = document.data
            if data["id"] == nil { data["id"] = document.id }
            // Members were first pushed by hand with `updatedTimestamp` and no `updatedAt`.
            if data["updatedAt"] == nil, let legacy = data["updatedTimestamp"] { data["updatedAt"] = legacy }
            let serverDate = Self.date(from: data["serverUpdatedAt"])
            data.removeValue(forKey: "serverUpdatedAt")
            do {
                let record = try Firestore.Decoder().decode(Record.self, from: data)
                // Never take another gym's data, whatever the path says.
                guard record.gymId == gymId else { continue }
                records.append(record)
                if let serverDate, serverDate > (latest ?? .distantPast) { latest = serverDate }
            } catch {
                logger.error("Decoding \(Record.collection) \(document.id) failed: \(error.localizedDescription)")
            }
        }
        return RecordFetchResult(records: records, latestServerUpdate: latest)
    }

    private func path(_ gymId: String, _ id: String) -> String {
        "\(String.gyms)/\(gymId)/\(Record.collection)/\(id)"
    }

    private static func date(from value: Any?) -> Date? {
        if let timestamp = value as? Timestamp { return timestamp.dateValue() }
        return value as? Date
    }
}
