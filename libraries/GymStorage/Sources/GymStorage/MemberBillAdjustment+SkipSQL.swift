import GymModels
import SkipSQLPlus

extension MemberBillAdjustment: @retroactive SQLCodable {

    public static var table: SQLTable {
        SQLTable(name: "MemberBillAdjustment", columns: [
            idCol, gymIdCol, memberIdCol, monthCol, cardioFeeCol, strengthFeeCol, personalFeeCol, originalTotalCol, reasonCol, createdAtCol, updatedAtCol, deletedAtCol
        ])
    }

    public init(row: SQLRow, context: SQLContext) throws {
        self.init(
            gymId: try Self.gymIdCol.textValueRequired(in: row),
            memberId: try Self.memberIdCol.textValueRequired(in: row),
            month: try Self.monthCol.textValueRequired(in: row),
            fee: MemberFee(
                cardio: Int(Self.cardioFeeCol.longValue(in: row) ?? 0),
                strength: Int(Self.strengthFeeCol.longValue(in: row) ?? 0),
                personal: Int(Self.personalFeeCol.longValue(in: row) ?? 0)
            ),
            originalTotal: Int(Self.originalTotalCol.longValue(in: row) ?? 0),
            reason: Self.reasonCol.textValue(in: row) ?? "",
            createdAt: Self.createdAtCol.realValue(in: row) ?? 0,
            updatedAt: Self.updatedAtCol.realValue(in: row) ?? 0,
            deletedAt: Self.deletedAtCol.realValue(in: row)
        )
    }

    public func encode(row: inout SkipSQLCore.SQLRow) throws {
        row[Self.idCol] = SQLValue(id)
        row[Self.gymIdCol] = SQLValue(gymId)
        row[Self.memberIdCol] = SQLValue(memberId)
        row[Self.monthCol] = SQLValue(month)
        row[Self.cardioFeeCol] = SQLValue(Int64(fee.cardio))
        row[Self.strengthFeeCol] = SQLValue(Int64(fee.strength))
        row[Self.personalFeeCol] = SQLValue(Int64(fee.personal))
        row[Self.originalTotalCol] = SQLValue(Int64(originalTotal))
        row[Self.reasonCol] = SQLValue(reason)
        row[Self.createdAtCol] = SQLValue(createdAt)
        row[Self.updatedAtCol] = SQLValue(updatedAt)
        row[Self.deletedAtCol] = deletedAt.map { SQLValue($0) } ?? .null
    }

    public static let idCol = SQLColumn(name: "id", type: .text, primaryKey: true)
    public static let gymIdCol = SQLColumn(name: "gymId", type: .text)
    public static let memberIdCol = SQLColumn(name: "memberId", type: .text)
    public static let monthCol = SQLColumn(name: "month", type: .text)
    public static let cardioFeeCol = SQLColumn(name: "cardioFee", type: .long)
    public static let strengthFeeCol = SQLColumn(name: "strengthFee", type: .long)
    public static let personalFeeCol = SQLColumn(name: "personalFee", type: .long)
    public static let originalTotalCol = SQLColumn(name: "originalTotal", type: .long)
    public static let reasonCol = SQLColumn(name: "reason", type: .text)
    public static let createdAtCol = SQLColumn(name: "createdAt", type: .real)
    public static let updatedAtCol = SQLColumn(name: "updatedAt", type: .real)
    public static let deletedAtCol = SQLColumn(name: "deletedAt", type: .real)
}
