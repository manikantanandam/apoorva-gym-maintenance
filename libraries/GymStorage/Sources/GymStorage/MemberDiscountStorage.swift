import Foundation
import GymModels
import SkipSQLPlus

public protocol MemberDiscountStorageProtocol: Sendable {
    /// Discounts of one member that are not deleted, oldest first.
    func getDiscounts(memberId: String) async throws -> [MemberDiscount]
    /// Discounts of every member of `gymId` that are not deleted, oldest first.
    func getDiscounts(gymId: String) async throws -> [MemberDiscount]
    func getDiscount(id: String) async throws -> MemberDiscount?
    func saveDiscount(_ discount: MemberDiscount) async throws
}

public final actor MemberDiscountLocalStorage: MemberDiscountStorageProtocol {
    private let database: GymDatabase

    public init(database: GymDatabase) {
        self.database = database
    }

    public func getDiscounts(memberId: String) async throws -> [MemberDiscount] {
        let items: [MemberDiscount] = try await database.withContext { context in
            try context.fetchAll(MemberDiscount.self, where: MemberDiscount.memberIdCol.equals(SQLValue(memberId)))
        }
        return items.filter { !$0.isDeleted }.sorted { $0.fromMonth < $1.fromMonth }
    }

    public func getDiscounts(gymId: String) async throws -> [MemberDiscount] {
        let items: [MemberDiscount] = try await database.withContext { context in
            try context.fetchAll(MemberDiscount.self, where: MemberDiscount.gymIdCol.equals(SQLValue(gymId)))
        }
        return items.filter { !$0.isDeleted }.sorted { $0.fromMonth < $1.fromMonth }
    }

    public func getDiscount(id: String) async throws -> MemberDiscount? {
        try await database.withContext { context in
            try context.fetch(MemberDiscount.self, primaryKeys: [.text(id)])
        }
    }

    public func saveDiscount(_ discount: MemberDiscount) async throws {
        _ = try await database.withContext { context in
            try context.insert(discount, upsert: true)
        }
    }
}
