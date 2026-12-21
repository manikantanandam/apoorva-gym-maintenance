import GymModels
import SkipSQLPlus

extension MemberDiscount: @retroactive SQLCodable {

    public static var table: SQLTable {
        SQLTable(name: "MemberDiscount", columns: [
            idCol, gymIdCol, memberIdCol, kindCol, valueCol, cardioOffCol, strengthOffCol, personalOffCol, fromMonthCol, toMonthCol, noteCol, createdAtCol, updatedAtCol, deletedAtCol
        ])
    }

    public init(row: SQLRow, context: SQLContext) throws {
        self.init(
            id: try Self.idCol.textValueRequired(in: row),
            gymId: try Self.gymIdCol.textValueRequired(in: row),
            memberId: try Self.memberIdCol.textValueRequired(in: row),
            kind: DiscountKind(rawValue: Self.kindCol.textValue(in: row) ?? "") ?? .percent,
            value: Int(Self.valueCol.longValue(in: row) ?? 0),
            split: Self.splitValue(in: row),
            fromMonth: try Self.fromMonthCol.textValueRequired(in: row),
            toMonth: Self.toMonthCol.textValue(in: row),
            note: Self.noteCol.textValue(in: row),
            createdAt: Self.createdAtCol.realValue(in: row) ?? 0,
            updatedAt: Self.updatedAtCol.realValue(in: row) ?? 0,
            deletedAt: Self.deletedAtCol.realValue(in: row)
        )
    }

    private static func splitValue(in row: SQLRow) -> MemberFee? {
        let fee = MemberFee(cardio: Int(cardioOffCol.longValue(in: row) ?? 0), strength: Int(strengthOffCol.longValue(in: row) ?? 0),
                            personal: Int(personalOffCol.longValue(in: row) ?? 0))
        return fee.total > 0 ? fee : nil
    }

    public func encode(row: inout SkipSQLCore.SQLRow) throws {
        row[Self.idCol] = SQLValue(id)
        row[Self.gymIdCol] = SQLValue(gymId)
        row[Self.memberIdCol] = SQLValue(memberId)
        row[Self.kindCol] = SQLValue(kind.rawValue)
        row[Self.valueCol] = SQLValue(Int64(value))
        row[Self.cardioOffCol] = SQLValue(Int64(split?.cardio ?? 0))
        row[Self.strengthOffCol] = SQLValue(Int64(split?.strength ?? 0))
        row[Self.personalOffCol] = SQLValue(Int64(split?.personal ?? 0))
        row[Self.fromMonthCol] = SQLValue(fromMonth)
        row[Self.toMonthCol] = toMonth.map { SQLValue($0) } ?? .null
        row[Self.noteCol] = note.map { SQLValue($0) } ?? .null
        row[Self.createdAtCol] = SQLValue(createdAt)
        row[Self.updatedAtCol] = SQLValue(updatedAt)
        row[Self.deletedAtCol] = deletedAt.map { SQLValue($0) } ?? .null
    }

    public static let idCol = SQLColumn(name: "id", type: .text, primaryKey: true)
    public static let gymIdCol = SQLColumn(name: "gymId", type: .text)
    public static let memberIdCol = SQLColumn(name: "memberId", type: .text)
    public static let kindCol = SQLColumn(name: "kind", type: .text)
    public static let valueCol = SQLColumn(name: "value", type: .long)
    public static let cardioOffCol = SQLColumn(name: "cardioOff", type: .long)
    public static let strengthOffCol = SQLColumn(name: "strengthOff", type: .long)
    public static let personalOffCol = SQLColumn(name: "personalOff", type: .long)
    public static let fromMonthCol = SQLColumn(name: "fromMonth", type: .text)
    public static let toMonthCol = SQLColumn(name: "toMonth", type: .text)
    public static let noteCol = SQLColumn(name: "note", type: .text)
    public static let createdAtCol = SQLColumn(name: "createdAt", type: .real)
    public static let updatedAtCol = SQLColumn(name: "updatedAt", type: .real)
    public static let deletedAtCol = SQLColumn(name: "deletedAt", type: .real)
}
