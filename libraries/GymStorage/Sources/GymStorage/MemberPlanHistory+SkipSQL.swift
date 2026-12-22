import GymModels
import SkipSQLPlus

extension MemberPlanHistory: @retroactive SQLCodable {

    public static var table: SQLTable {
        SQLTable(name: "MemberPlanHistory", columns: [
            idCol, gymIdCol, memberIdCol, monthCol, planIdCol, planNameCol, billingCycleCol, cardioFeeCol, strengthFeeCol, personalFeeCol, createdAtCol, reasonCol, changedByCol, isPausedCol, customEndCol
        ])
    }

    public init(row: SQLRow, context: SQLContext) throws {
        self.init(
            id: try Self.idCol.textValueRequired(in: row),
            gymId: try Self.gymIdCol.textValueRequired(in: row),
            memberId: try Self.memberIdCol.textValueRequired(in: row),
            month: try Self.monthCol.textValueRequired(in: row),
            planId: Self.planIdCol.textValue(in: row),
            planName: Self.planNameCol.textValue(in: row),
            billingCycle: BillingCycle(rawValue: Self.billingCycleCol.textValue(in: row) ?? "") ?? .monthly,
            fee: MemberFee(
                cardio: Int(Self.cardioFeeCol.longValue(in: row) ?? 0),
                strength: Int(Self.strengthFeeCol.longValue(in: row) ?? 0),
                personal: Int(Self.personalFeeCol.longValue(in: row) ?? 0)
            ),
            createdAt: Self.createdAtCol.realValue(in: row) ?? 0,
            reason: Self.reasonCol.textValue(in: row),
            changedBy: Self.changedByCol.textValue(in: row),
            isPaused: (Self.isPausedCol.longValue(in: row) ?? 0) != 0,
            customEnd: Self.customEndCol.realValue(in: row)
        )
    }

    public func encode(row: inout SkipSQLCore.SQLRow) throws {
        row[Self.idCol] = SQLValue(id)
        row[Self.gymIdCol] = SQLValue(gymId)
        row[Self.memberIdCol] = SQLValue(memberId)
        row[Self.monthCol] = SQLValue(month)
        row[Self.planIdCol] = planId.map { SQLValue($0) } ?? .null
        row[Self.planNameCol] = planName.map { SQLValue($0) } ?? .null
        row[Self.billingCycleCol] = SQLValue(billingCycle.rawValue)
        row[Self.cardioFeeCol] = SQLValue(Int64(fee.cardio))
        row[Self.strengthFeeCol] = SQLValue(Int64(fee.strength))
        row[Self.personalFeeCol] = SQLValue(Int64(fee.personal))
        row[Self.createdAtCol] = SQLValue(createdAt)
        row[Self.reasonCol] = reason.map { SQLValue($0) } ?? .null
        row[Self.changedByCol] = changedBy.map { SQLValue($0) } ?? .null
        row[Self.isPausedCol] = SQLValue(Int64(isPaused ? 1 : 0))
        row[Self.customEndCol] = customEnd.map { SQLValue($0) } ?? .null
    }

    public static let idCol = SQLColumn(name: "id", type: .text, primaryKey: true)
    public static let gymIdCol = SQLColumn(name: "gymId", type: .text)
    public static let memberIdCol = SQLColumn(name: "memberId", type: .text)
    public static let monthCol = SQLColumn(name: "month", type: .text)
    public static let planIdCol = SQLColumn(name: "planId", type: .text)
    public static let planNameCol = SQLColumn(name: "planName", type: .text)
    public static let billingCycleCol = SQLColumn(name: "billingCycle", type: .text)
    public static let cardioFeeCol = SQLColumn(name: "cardioFee", type: .long)
    public static let strengthFeeCol = SQLColumn(name: "strengthFee", type: .long)
    public static let personalFeeCol = SQLColumn(name: "personalFee", type: .long)
    public static let createdAtCol = SQLColumn(name: "createdAt", type: .real)
    public static let reasonCol = SQLColumn(name: "reason", type: .text)
    public static let changedByCol = SQLColumn(name: "changedBy", type: .text)
    public static let isPausedCol = SQLColumn(name: "isPaused", type: .long)
    public static let customEndCol = SQLColumn(name: "customEnd", type: .real)
}
