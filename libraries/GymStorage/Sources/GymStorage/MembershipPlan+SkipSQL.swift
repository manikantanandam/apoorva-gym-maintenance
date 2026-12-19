import GymModels
import SkipSQLPlus

extension MembershipPlan: @retroactive SQLCodable {

    public static var table: SQLTable {
        SQLTable(name: "MembershipPlan", columns: [
            idCol, gymIdCol, nameCol, billingCycleCol, cardioFeeCol, strengthFeeCol, personalFeeCol, isActiveCol, createdAtCol, updatedAtCol, deletedAtCol
        ])
    }

    public init(row: SQLRow, context: SQLContext) throws {
        self.init(
            id: try Self.idCol.textValueRequired(in: row),
            gymId: try Self.gymIdCol.textValueRequired(in: row),
            name: Self.nameCol.textValue(in: row) ?? "",
            billingCycle: BillingCycle(rawValue: Self.billingCycleCol.textValue(in: row) ?? "") ?? .monthly,
            fee: MemberFee(
                cardio: Int(Self.cardioFeeCol.longValue(in: row) ?? 0),
                strength: Int(Self.strengthFeeCol.longValue(in: row) ?? 0),
                personal: Int(Self.personalFeeCol.longValue(in: row) ?? 0)
            ),
            isActive: (Self.isActiveCol.longValue(in: row) ?? 1) != 0,
            createdAt: Self.createdAtCol.realValue(in: row) ?? 0,
            updatedAt: Self.updatedAtCol.realValue(in: row) ?? 0,
            deletedAt: Self.deletedAtCol.realValue(in: row)
        )
    }

    public func encode(row: inout SkipSQLCore.SQLRow) throws {
        row[Self.idCol] = SQLValue(id)
        row[Self.gymIdCol] = SQLValue(gymId)
        row[Self.nameCol] = SQLValue(name)
        row[Self.billingCycleCol] = SQLValue(billingCycle.rawValue)
        row[Self.cardioFeeCol] = SQLValue(Int64(fee.cardio))
        row[Self.strengthFeeCol] = SQLValue(Int64(fee.strength))
        row[Self.personalFeeCol] = SQLValue(Int64(fee.personal))
        row[Self.isActiveCol] = SQLValue(Int64(isActive ? 1 : 0))
        row[Self.createdAtCol] = SQLValue(createdAt)
        row[Self.updatedAtCol] = SQLValue(updatedAt)
        row[Self.deletedAtCol] = deletedAt.map { SQLValue($0) } ?? .null
    }

    public static let idCol = SQLColumn(name: "id", type: .text, primaryKey: true)
    public static let gymIdCol = SQLColumn(name: "gymId", type: .text)
    public static let nameCol = SQLColumn(name: "name", type: .text)
    public static let billingCycleCol = SQLColumn(name: "billingCycle", type: .text)
    public static let cardioFeeCol = SQLColumn(name: "cardioFee", type: .long)
    public static let strengthFeeCol = SQLColumn(name: "strengthFee", type: .long)
    public static let personalFeeCol = SQLColumn(name: "personalFee", type: .long)
    public static let isActiveCol = SQLColumn(name: "isActive", type: .long)
    public static let createdAtCol = SQLColumn(name: "createdAt", type: .real)
    public static let updatedAtCol = SQLColumn(name: "updatedAt", type: .real)
    public static let deletedAtCol = SQLColumn(name: "deletedAt", type: .real)
}
