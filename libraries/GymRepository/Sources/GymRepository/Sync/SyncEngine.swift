import Foundation
import GymModels
import GymServices
import GymStorage
import ManiLogger

private let logger = AppLogger(category: .sync)

/// Anything the `SyncEngine` can bring up to date.
public protocol SyncableCollection: Sendable {
    var key: String { get }
    /// Returns how many local rows changed. `force` re-reads the whole collection instead of only what's new.
    func sync(force: Bool) async throws -> Int
}

/// Keeps one record type's local rows equal to Firestore: pulls what changed since the stored cursor, keeps the
/// newer copy of each record, and uploads local records Firestore doesn't have yet or has an older copy of.
/// Reads are deltas only, so Firestore read cost stays proportional to what actually changed.
public final class RecordSyncer<Record: SyncRecord>: SyncableCollection, @unchecked Sendable {
    /// Re-read this far behind the cursor. Edits from phones with lagging clocks, or arriving out of order, still
    /// get picked up; re-reads are harmless because the newer copy wins.
    static var overlap: TimeInterval { 10 * 60 }

    private let remote: RecordSync<Record>
    private let cursors: SyncCursorStorage
    private let gymId: String
    private let localRecords: @Sendable () async throws -> [Record]
    private let applyRemote: @Sendable ([Record]) async throws -> Int

    public var key: String { Record.collection }

    public init(
        remote: RecordSync<Record>,
        cursors: SyncCursorStorage,
        gymId: String,
        localRecords: @escaping @Sendable () async throws -> [Record],
        applyRemote: @escaping @Sendable ([Record]) async throws -> Int
    ) {
        self.remote = remote
        self.cursors = cursors
        self.gymId = gymId
        self.localRecords = localRecords
        self.applyRemote = applyRemote
    }

    public func sync(force: Bool) async throws -> Int {
        guard remote.isEnabled else { return 0 }
        let stored = force ? nil : try await cursors.cursor(gymId: gymId, collection: Record.collection)
        let since = stored.map { Date(timeIntervalSince1970: max($0 - Self.overlap, 0)) }
        let result = try await remote.fetch(gymId: gymId, since: since)
        let applied = try await applyRemote(result.records)
        if stored == nil { try await uploadMissing(comparedTo: result.records) }
        if let latest = result.latestServerUpdate {
            try await cursors.setCursor(latest.timeIntervalSince1970, gymId: gymId, collection: Record.collection)
        }
        return applied
    }

    /// After a full read: records that exist only on this device (made before sync existed, or while a push was
    /// lost) and records this device changed after Firestore's copy. Skipped on delta passes, where "missing from
    /// the result" just means "unchanged".
    private func uploadMissing(comparedTo fetched: [Record]) async throws {
        var remoteTimes: [String: Double] = [:]
        for record in fetched { remoteTimes[record.id] = record.syncedAt }
        for local in try await localRecords() {
            if let remoteTime = remoteTimes[local.id], remoteTime >= local.syncedAt { continue }
            remote.push(local)
        }
    }
}

public struct SyncStatus: Sendable, Equatable {
    public var key: String
    public var lastSuccess: Date?
    public var lastError: String?

    public init(key: String, lastSuccess: Date? = nil, lastError: String? = nil) {
        self.key = key
        self.lastSuccess = lastSuccess
        self.lastError = lastError
    }
}

/// Runs every collection's sync, in order, and remembers how each one went. One failing doesn't stop the rest.
public actor SyncEngine {
    private let collections: [any SyncableCollection]
    private var statuses: [String: SyncStatus] = [:]
    /// Launch, foreground and pull-to-refresh can all ask at once; they share one pass.
    private var inFlight: Task<Int, Never>?
    private let crashReporting: CrashReportingServicing
    private let analytics: AnalyticsServicing

    public init(collections: [any SyncableCollection],
                crashReporting: CrashReportingServicing = NoOpCrashReportingService(),
                analytics: AnalyticsServicing = NoOpAnalyticsService()) {
        self.collections = collections
        self.crashReporting = crashReporting
        self.analytics = analytics
        for collection in collections { statuses[collection.key] = SyncStatus(key: collection.key) }
    }

    /// Returns how many local rows changed, so callers know whether to reload.
    @discardableResult
    public func syncAll(force: Bool = false) async -> Int {
        if let running = inFlight {
            let changed = await running.value
            if !force { return changed }
        }
        let task = Task { await runAll(force: force) }
        inFlight = task
        let changed = await task.value
        // A forced caller may have started a newer pass while this one finished; leave that one in place.
        if inFlight == task { inFlight = nil }
        return changed
    }

    public func allStatuses() -> [SyncStatus] {
        collections.compactMap { statuses[$0.key] }
    }

    /// One line per collection that failed its last pass, e.g. "members: Missing or insufficient permissions."
    public func failures() -> [String] {
        collections.compactMap { collection in
            statuses[collection.key]?.lastError.map { "\(collection.key): \($0)" }
        }
    }

    public var failedCount: Int {
        statuses.values.filter { $0.lastError != nil }.count
    }

    private func runAll(force: Bool) async -> Int {
        let start = Date()
        var changed = 0
        var failed = false
        for collection in collections {
            do {
                changed += try await collection.sync(force: force)
                statuses[collection.key]?.lastSuccess = Date()
                statuses[collection.key]?.lastError = nil
            } catch {
                statuses[collection.key]?.lastError = error.localizedDescription
                logger.error("Sync failed for \(collection.key): \(error.localizedDescription)")
                crashReporting.recordNonFatal(error, context: "sync.\(collection.key)")
                analytics.log(.syncFailed(collection: collection.key))
                failed = true
            }
        }
        if !failed {
            analytics.log(.syncCompleted(durationMs: Int(Date().timeIntervalSince(start) * 1000), changedCount: changed))
        }
        return changed
    }
}
