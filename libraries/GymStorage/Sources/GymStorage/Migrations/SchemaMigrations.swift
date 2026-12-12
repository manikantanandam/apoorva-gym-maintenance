import GymModels
import SkipSQLPlus

/// Ordered, append-only schema steps run by `SQLContext.migrate` (tracked in `PRAGMA user_version`).
/// Never edit or reorder a step that has shipped: add a new one at the end.
enum SchemaMigrations {
    static var all: [(SQLContext) throws -> Void] { [
        // v1: baseline.
        { context in
            try context.createTableIfNotExists(Member.self)
        }
    ] }

    /// Every table this app owns, for "clear local data".
    static let tables: [SQLTable] = [Member.table]
}
