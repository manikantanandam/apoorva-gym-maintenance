import GymModels
import SkipSQLPlus

extension Member: @retroactive SQLCodable {

    public static var table: SQLTable {
        SQLTable(name: "Member", columns: [
            idCol, gymIdCol, nameCol, phoneCol, joinedOnCol, notesCol, statusCol, createdAtCol, updatedAtCol, deletedAtCol
        ])
    }

    public init(row: SQLRow, context: SQLContext) throws {
        self.init(
            id: try Self.idCol.textValueRequired(in: row),
            gymId: try Self.gymIdCol.textValueRequired(in: row),
            name: Self.nameCol.textValue(in: row) ?? "",
            phone: Self.phoneCol.textValue(in: row) ?? "",
            joinedOn: Self.joinedOnCol.realValue(in: row) ?? 0,
            notes: Self.notesCol.textValue(in: row),
            status: MemberStatus(rawValue: Self.statusCol.textValue(in: row) ?? "") ?? .active,
            createdAt: Self.createdAtCol.realValue(in: row) ?? 0,
            updatedAt: Self.updatedAtCol.realValue(in: row) ?? 0,
            deletedAt: Self.deletedAtCol.realValue(in: row)
        )
    }

    public func encode(row: inout SkipSQLCore.SQLRow) throws {
        row[Self.idCol] = SQLValue(id)
        row[Self.gymIdCol] = SQLValue(gymId)
        row[Self.nameCol] = SQLValue(name)
        row[Self.phoneCol] = SQLValue(phone)
        row[Self.joinedOnCol] = SQLValue(joinedOn)
        row[Self.notesCol] = notes.map { SQLValue($0) } ?? .null
        row[Self.statusCol] = SQLValue(status.rawValue)
        row[Self.createdAtCol] = SQLValue(createdAt)
        row[Self.updatedAtCol] = SQLValue(updatedAt)
        row[Self.deletedAtCol] = deletedAt.map { SQLValue($0) } ?? .null
    }

    public static let idCol = SQLColumn(name: "id", type: .text, primaryKey: true)
    public static let gymIdCol = SQLColumn(name: "gymId", type: .text)
    public static let nameCol = SQLColumn(name: "name", type: .text)
    public static let phoneCol = SQLColumn(name: "phone", type: .text)
    public static let joinedOnCol = SQLColumn(name: "joinedOn", type: .real)
    public static let notesCol = SQLColumn(name: "notes", type: .text)
    public static let statusCol = SQLColumn(name: "status", type: .text)
    public static let createdAtCol = SQLColumn(name: "createdAt", type: .real)
    public static let updatedAtCol = SQLColumn(name: "updatedAt", type: .real)
    public static let deletedAtCol = SQLColumn(name: "deletedAt", type: .real)
}
