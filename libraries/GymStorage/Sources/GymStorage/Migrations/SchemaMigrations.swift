import GymModels
import SkipSQLPlus

/// Ordered, append-only schema steps run by `SQLContext.migrate` (tracked in `PRAGMA user_version`).
/// Never edit or reorder a step that has shipped: add a new one at the end.
enum SchemaMigrations {
    static var all: [(SQLContext) throws -> Void] { [
        // v1: baseline.
        { context in
            try context.createTableIfNotExists(Member.self)
        },
        // v2: `orgId` became `gymId`. Fresh installs already have `gymId` from v1, so only rename an old column.
        { context in
            let table = Member.table.name
            let old = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = 'orgId'")
            if !old.isEmpty {
                try context.exec(sql: "ALTER TABLE \"\(table)\" RENAME COLUMN orgId TO gymId")
            }
        },
        // v3: billing cycle and the cardio / strength / personal fee split. Fresh installs already have them from v1.
        { context in
            let table = Member.table.name
            let added: [(String, String)] = [
                ("billingCycle", "TEXT"), ("cardioFee", "INTEGER"), ("strengthFee", "INTEGER"), ("personalFee", "INTEGER")
            ]
            for (name, type) in added {
                let existing = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = '\(name)'")
                if existing.isEmpty {
                    try context.exec(sql: "ALTER TABLE \"\(table)\" ADD COLUMN \(name) \(type)")
                }
            }
        },
        // v4: fees move from paise to whole rupees. Existing rows hold paise. Currency lives on the gym.
        { context in
            let table = Member.table.name
            try context.exec(sql: "UPDATE \"\(table)\" SET cardioFee = cardioFee / 100, strengthFee = strengthFee / 100, personalFee = personalFee / 100")
        },
        // v5: fee plans and the per-month plan history.
        { context in
            try context.createTableIfNotExists(MembershipPlan.self)
            try context.createTableIfNotExists(MemberPlanHistory.self)
        },
        // v6: the member's current plan. Fresh installs already have it from v1.
        { context in
            let table = Member.table.name
            let existing = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = 'planId'")
            if existing.isEmpty {
                try context.exec(sql: "ALTER TABLE \"\(table)\" ADD COLUMN planId TEXT")
            }
        },
        // v7: payments.
        { context in
            try context.createTableIfNotExists(Payment.self)
        },
        // v8: the month a payment is for. Fresh installs already have it from v7.
        { context in
            let table = Payment.table.name
            let existing = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = 'forMonth'")
            if existing.isEmpty {
                try context.exec(sql: "ALTER TABLE \"\(table)\" ADD COLUMN forMonth TEXT")
            }
        },
        // v9: member discounts.
        { context in
            try context.createTableIfNotExists(MemberDiscount.self)
        },
        // v10: per-month bill adjustments.
        { context in
            try context.createTableIfNotExists(MemberBillAdjustment.self)
        },
        // v11: the bill number of a payment. Fresh installs already have it from v7.
        { context in
            let table = Payment.table.name
            let existing = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = 'billNumber'")
            if existing.isEmpty {
                try context.exec(sql: "ALTER TABLE \"\(table)\" ADD COLUMN billNumber TEXT")
            }
        },
        // v12: per-service discount amounts. Fresh installs already have them from v9.
        { context in
            let table = MemberDiscount.table.name
            for column in ["cardioOff", "strengthOff", "personalOff"] {
                let existing = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = '\(column)'")
                if existing.isEmpty {
                    try context.exec(sql: "ALTER TABLE \"\(table)\" ADD COLUMN \(column) INTEGER NOT NULL DEFAULT 0")
                }
            }
        },
        // v13: why and by whom a plan changed. Fresh installs already have them.
        { context in
            let table = MemberPlanHistory.table.name
            for column in ["reason", "changedBy"] {
                let existing = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = '\(column)'")
                if existing.isEmpty {
                    try context.exec(sql: "ALTER TABLE \"\(table)\" ADD COLUMN \(column) TEXT")
                }
            }
        },
        // v14: where each collection's Firestore pull stopped.
        { context in
            try context.createTableIfNotExists(SyncState.self)
        },
        // v15: a plan entry can mark the member as paused. Fresh installs already have the column.
        { context in
            let table = MemberPlanHistory.table.name
            let existing = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = 'isPaused'")
            if existing.isEmpty {
                try context.exec(sql: "ALTER TABLE \"\(table)\" ADD COLUMN isPaused INTEGER NOT NULL DEFAULT 0")
            }
        },
        // v16: a plan entry can be a custom period that moves the billing day. Fresh installs already have the column.
        { context in
            let table = MemberPlanHistory.table.name
            let existing = try context.selectAll(sql: "SELECT name FROM pragma_table_info('\(table)') WHERE name = 'customEnd'")
            if existing.isEmpty {
                try context.exec(sql: "ALTER TABLE \"\(table)\" ADD COLUMN customEnd REAL")
            }
        }
    ] }

    /// Every table this app owns, for "clear local data".
    static let tables: [SQLTable] = [Member.table, MembershipPlan.table, MemberPlanHistory.table, Payment.table, MemberDiscount.table, MemberBillAdjustment.table, SyncState.table]
}
