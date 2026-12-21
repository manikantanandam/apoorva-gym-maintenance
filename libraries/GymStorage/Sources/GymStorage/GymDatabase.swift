@preconcurrency import SkipSQLPlus
import Foundation

/// Owns the single SQLite connection. All DAOs share it and run through `withContext`.
public final actor GymDatabase {
    private let context: SQLContext

    /// Runs `body` with exclusive, serialized access to the underlying `SQLContext`.
    /// `body` must be fully synchronous (no `await` inside it).
    public func withContext<T>(_ body: (SQLContext) throws -> T) rethrows -> T {
        try body(context)
    }

    /// - Parameter filepath: a file path, or `":memory:"` for tests.
    public init(filepath: String) throws {
        self.context = try SQLContext(
            path: filepath, flags: [.create, .readWrite],
            // Bundled SQLite: SkipSQL's `.platform` fatal-errors on Android (no system SQLite C library).
            configuration: .plus
        )
        try context.migrate(migrations: SchemaMigrations.all)
    }

    /// Deletes all rows from every local table, keeping the file and connection.
    public func clearAllLocalData() throws {
        try context.transaction {
            for table in SchemaMigrations.tables {
                try context.exec(sql: "DELETE FROM \(table.quotedName())")
            }
        }
    }
}

extension SQLContext {
    /// Saves `object`, replacing the row with the same primary key.
    ///
    /// SkipSQL's `insert(upsert: true)` leaves NULL columns out of its `DO UPDATE SET` list, so setting an optional field
    /// back to nil (an ended discount that runs again, a cleared note) would silently keep the old value.
    /// Replacing the row writes every column.
    func save<T: SQLCodable>(_ object: T) throws {
        try transaction {
            try delete(instances: [object])
            try insert(object)
        }
    }
}
