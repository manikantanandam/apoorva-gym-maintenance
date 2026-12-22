import Foundation
import GymModels
import SkipSQLPlus

/// Where the last pull for a collection stopped: the newest `serverUpdatedAt` seen, per gym and collection.
struct SyncState: Codable, Sendable {
    var key: String
    var lastSyncTimestamp: Double
}

extension SyncState: SQLCodable {
    static let keyCol = SQLColumn(name: "key", type: .text, primaryKey: true)
    static let lastSyncTimestampCol = SQLColumn(name: "lastSyncTimestamp", type: .real)

    static var table: SQLTable {
        SQLTable(name: "SyncState", columns: [keyCol, lastSyncTimestampCol])
    }

    init(row: SQLRow, context: SQLContext) throws {
        self.init(key: try Self.keyCol.textValueRequired(in: row), lastSyncTimestamp: Self.lastSyncTimestampCol.realValue(in: row) ?? 0)
    }

    func encode(row: inout SkipSQLCore.SQLRow) throws {
        row[Self.keyCol] = SQLValue(key)
        row[Self.lastSyncTimestampCol] = SQLValue(lastSyncTimestamp)
    }
}

public final actor SyncCursorStorage {
    private let database: GymDatabase

    public init(database: GymDatabase) {
        self.database = database
    }

    /// Nil when this collection has never been pulled, which means "fetch everything".
    public func cursor(gymId: String, collection: String) async throws -> Double? {
        let key = "\(gymId).\(collection)"
        let state = try await database.withContext { context in
            try context.fetch(SyncState.self, primaryKeys: [.text(key)])
        }
        return state?.lastSyncTimestamp
    }

    public func setCursor(_ timestamp: Double, gymId: String, collection: String) async throws {
        let state = SyncState(key: "\(gymId).\(collection)", lastSyncTimestamp: timestamp)
        try await database.withContext { context in
            try context.save(state)
        }
    }

    public func reset(gymId: String) async throws {
        try await database.withContext { context in
            try context.exec(sql: "DELETE FROM SyncState WHERE key LIKE ?", parameters: [.text("\(gymId).%")])
        }
    }
}

extension GymDatabase {
    /// Every row of `gymId`, deleted ones included, so deletions can be pushed.
    public func allRecords<R: SyncRecord & SQLCodable>(_ type: R.Type, gymId: String) async throws -> [R] {
        try await withContext { context in
            try context.fetchAll(R.self, where: SQLColumn(name: "gymId", type: .text).equals(SQLValue(gymId)))
        }
    }

    /// Writes remote records that are newer than the local copy (or new), in one transaction, without touching
    /// the push hook. The newer copy wins; equal or older remote copies are ignored. Returns how many were applied.
    public func applyRemote<R: SyncRecord & SQLCodable>(_ records: [R]) async throws -> Int {
        try await withContext { context in
            var applied = 0
            try context.transaction {
                for remote in records {
                    if let local = try context.fetch(R.self, primaryKeys: [.text(remote.id)]), local.syncedAt >= remote.syncedAt {
                        continue
                    }
                    // Not `context.save`: it opens its own transaction, and SQLite can't nest them.
                    try context.delete(instances: [remote])
                    try context.insert(remote)
                    applied += 1
                }
            }
            return applied
        }
    }
}
