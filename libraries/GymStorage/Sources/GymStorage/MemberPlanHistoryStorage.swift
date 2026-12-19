import Foundation
import GymModels
import SkipSQLPlus

public protocol MemberPlanHistoryStorageProtocol: Sendable {
    /// Every entry of one member, oldest month first.
    func getHistory(memberId: String) async throws -> [MemberPlanHistory]
    /// Every entry of every member of `gymId`, oldest month first.
    func getHistory(gymId: String) async throws -> [MemberPlanHistory]
    /// Inserts the entry, or replaces the member's entry for the same month.
    func saveEntry(_ entry: MemberPlanHistory) async throws
}

public final actor MemberPlanHistoryLocalStorage: MemberPlanHistoryStorageProtocol {
    private let database: GymDatabase

    public init(database: GymDatabase) {
        self.database = database
    }

    public func getHistory(memberId: String) async throws -> [MemberPlanHistory] {
        let entries: [MemberPlanHistory] = try await database.withContext { context in
            try context.fetchAll(MemberPlanHistory.self, where: MemberPlanHistory.memberIdCol.equals(SQLValue(memberId)))
        }
        return entries.sorted { $0.month < $1.month }
    }

    public func getHistory(gymId: String) async throws -> [MemberPlanHistory] {
        let entries: [MemberPlanHistory] = try await database.withContext { context in
            try context.fetchAll(MemberPlanHistory.self, where: MemberPlanHistory.gymIdCol.equals(SQLValue(gymId)))
        }
        return entries.sorted { $0.month < $1.month }
    }

    public func saveEntry(_ entry: MemberPlanHistory) async throws {
        _ = try await database.withContext { context in
            try context.insert(entry, upsert: true)
        }
    }
}
