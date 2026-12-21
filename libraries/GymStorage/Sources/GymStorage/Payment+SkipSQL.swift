import GymModels
import SkipSQLPlus

extension Payment: @retroactive SQLCodable {

    public static var table: SQLTable {
        SQLTable(name: "Payment", columns: [
            idCol, gymIdCol, memberIdCol, amountCol, paidOnCol, modeCol, noteCol, billNumberCol, forMonthCol, createdAtCol, updatedAtCol, deletedAtCol
        ])
    }

    public init(row: SQLRow, context: SQLContext) throws {
        self.init(
            id: try Self.idCol.textValueRequired(in: row),
            gymId: try Self.gymIdCol.textValueRequired(in: row),
            memberId: try Self.memberIdCol.textValueRequired(in: row),
            amount: Int(Self.amountCol.longValue(in: row) ?? 0),
            paidOn: Self.paidOnCol.realValue(in: row) ?? 0,
            mode: PaymentMode(rawValue: Self.modeCol.textValue(in: row) ?? "") ?? .cash,
            note: Self.noteCol.textValue(in: row),
            billNumber: Self.billNumberCol.textValue(in: row),
            forMonth: Self.forMonthCol.textValue(in: row),
            createdAt: Self.createdAtCol.realValue(in: row) ?? 0,
            updatedAt: Self.updatedAtCol.realValue(in: row) ?? 0,
            deletedAt: Self.deletedAtCol.realValue(in: row)
        )
    }

    public func encode(row: inout SkipSQLCore.SQLRow) throws {
        row[Self.idCol] = SQLValue(id)
        row[Self.gymIdCol] = SQLValue(gymId)
        row[Self.memberIdCol] = SQLValue(memberId)
        row[Self.amountCol] = SQLValue(Int64(amount))
        row[Self.paidOnCol] = SQLValue(paidOn)
        row[Self.modeCol] = SQLValue(mode.rawValue)
        row[Self.noteCol] = note.map { SQLValue($0) } ?? .null
        row[Self.billNumberCol] = billNumber.map { SQLValue($0) } ?? .null
        row[Self.forMonthCol] = forMonth.map { SQLValue($0) } ?? .null
        row[Self.createdAtCol] = SQLValue(createdAt)
        row[Self.updatedAtCol] = SQLValue(updatedAt)
        row[Self.deletedAtCol] = deletedAt.map { SQLValue($0) } ?? .null
    }

    public static let idCol = SQLColumn(name: "id", type: .text, primaryKey: true)
    public static let gymIdCol = SQLColumn(name: "gymId", type: .text)
    public static let memberIdCol = SQLColumn(name: "memberId", type: .text)
    public static let amountCol = SQLColumn(name: "amount", type: .long)
    public static let paidOnCol = SQLColumn(name: "paidOn", type: .real)
    public static let modeCol = SQLColumn(name: "mode", type: .text)
    public static let noteCol = SQLColumn(name: "note", type: .text)
    public static let billNumberCol = SQLColumn(name: "billNumber", type: .text)
    public static let forMonthCol = SQLColumn(name: "forMonth", type: .text)
    public static let createdAtCol = SQLColumn(name: "createdAt", type: .real)
    public static let updatedAtCol = SQLColumn(name: "updatedAt", type: .real)
    public static let deletedAtCol = SQLColumn(name: "deletedAt", type: .real)
}
