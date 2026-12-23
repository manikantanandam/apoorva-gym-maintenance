import Foundation
import GymModels
import GymStorage

public enum PaymentError: Error, Equatable, Sendable {
    case invalidAmount
    case memberNotFound
    case invalidDiscount
    case discountNotFound
    /// A discount can only be ended in or after its first month.
    case endBeforeStart
    /// There is no bill for the month: it is before the member joined, or after the current cycle.
    case noBillForMonth
    case reasonRequired
    case invalidFee
    /// The change would alter a bill that already has payments. Delete those payments first.
    case billPaid
}

/// What the Add discount form collects.
public struct NewDiscount: Sendable {
    public var kind: DiscountKind
    public var value: Int
    /// For an amount discount, how much comes off each service. Its total must equal `value`.
    public var split: MemberFee?
    /// First discounted month, "yyyy-MM".
    public var fromMonth: String
    /// Last discounted month, or nil to keep going until it is ended.
    public var toMonth: String?
    public var note: String?

    public init(kind: DiscountKind, value: Int, split: MemberFee? = nil, fromMonth: String, toMonth: String? = nil, note: String? = nil) {
        self.kind = kind
        self.value = value
        self.split = split
        self.fromMonth = fromMonth
        self.toMonth = toMonth
        self.note = note
    }
}

/// What the Record payment form collects. Amount is in whole rupees.
public struct NewPayment: Sendable {
    public var amount: Int
    public var paidOn: Double
    public var mode: PaymentMode
    public var note: String?
    public var billNumber: String?
    /// First month of the cycle this payment is for, or nil for an advance.
    public var forMonth: String?

    public init(amount: Int, paidOn: Double = Date().timeIntervalSince1970, mode: PaymentMode = .cash, note: String? = nil, billNumber: String? = nil, forMonth: String? = nil) {
        self.amount = amount
        self.paidOn = paidOn
        self.mode = mode
        self.note = note
        self.billNumber = billNumber
        self.forMonth = forMonth
    }
}

/// A member with what they owe, for the Dues list.
public struct MemberDueRow: Identifiable, Hashable, Sendable {
    public var member: Member
    public var dues: MemberDues
    /// When the next cycle starts (UTC) and how many months it covers, so the list can say "every month on the 1st".
    public var nextCycleStart: Double?
    public var cycleMonths: Int?
    public var id: String { member.id }

    public init(member: Member, dues: MemberDues, nextCycleStart: Double? = nil, cycleMonths: Int? = nil) {
        self.member = member
        self.dues = dues
        self.nextCycleStart = nextCycleStart
        self.cycleMonths = cycleMonths
    }
}

public protocol PaymentRepositoryProtocol: Sendable {
    /// One member's payments, newest first.
    func payments(memberId: String) async throws -> [Payment]
    /// Every payment of the gym, newest first. Feeds the revenue report.
    func allPayments() async throws -> [Payment]
    @discardableResult
    func addPayment(memberId: String, _ details: NewPayment) async throws -> Payment
    /// Saves several payments together, e.g. one money transfer split across the months it pays for.
    func addPayments(memberId: String, _ details: [NewPayment]) async throws
    /// Soft delete: payments are never edited. Fix a mistake by deleting it and adding a new one.
    func deletePayment(id: String) async throws
    func dues(memberId: String) async throws -> MemberDues
    /// Which months still have something owing, with the amount for each. The breakdown behind `dues`.
    func pendingMonths(memberId: String) async throws -> [PendingCycle]
    /// One member's discounts, oldest first.
    func discounts(memberId: String) async throws -> [MemberDiscount]
    @discardableResult
    func addDiscount(memberId: String, _ details: NewDiscount) async throws -> MemberDiscount
    /// Changes a discount's kind, amount, months or reason. Refused while a bill it changes has payments.
    func updateDiscount(id: String, _ details: NewDiscount) async throws -> MemberDiscount
    /// The billing cycles a discount can start or stop at, oldest first.
    func cycleChoices(memberId: String) async throws -> [CycleChoice]
    /// The cycles a plan of `months` months can start from: the member's cycles without the ones that would run over a paid bill.
    func planStartChoices(memberId: String, months: Int) async throws -> [CycleChoice]
    /// One row per billing cycle (plus the next), each with its plan, offer, charge and paid status.
    func planTimeline(memberId: String) async throws -> [PlanTimelineRow]
    /// Removes a discount. Refused while a bill it changed has payments.
    func removeDiscount(id: String) async throws
    /// Stops a discount after `lastMonth` ("yyyy-MM"). Later months are charged in full. Resume with a new discount.
    func endDiscount(id: String, lastMonth: String) async throws
    /// What the bill for `month` would be, for the Edit bill screen. Nil when there is no bill for that month.
    func billTerms(memberId: String, month: String) async throws -> BillTerms?
    /// Replaces the fees charged for the cycle containing `month`. The plan history is untouched.
    func adjustBill(memberId: String, month: String, fee: MemberFee, reason: String) async throws
    /// Removes the adjustment so the cycle is charged what the plan says again.
    func revertAdjustment(memberId: String, month: String) async throws
    /// Cardio, strength and personal training reported separately for `year`.
    func categoryReport(year: Int) async throws -> CategoryReport
    /// The 12 months of `year` for one member, showing which are paid.
    func monthlyDues(memberId: String, year: Int) async throws -> [MonthDue]
    /// Every member of the gym with their dues, largest balance first.
    func dueRows() async throws -> [MemberDueRow]
}

/// Offline-first: reads and writes go to local SQLite. Firestore sync happens in the storage layer (`SyncEngine`).
public final class PaymentRepository: PaymentRepositoryProtocol {
    private let storage: any PaymentStorageProtocol
    private let memberStorage: any MemberStorageProtocol
    private let historyStorage: any MemberPlanHistoryStorageProtocol
    private let discountStorage: any MemberDiscountStorageProtocol
    private let adjustmentStorage: any MemberBillAdjustmentStorageProtocol
    private let gymId: String

    public init(
        storage: any PaymentStorageProtocol,
        memberStorage: any MemberStorageProtocol,
        historyStorage: any MemberPlanHistoryStorageProtocol,
        discountStorage: any MemberDiscountStorageProtocol,
        adjustmentStorage: any MemberBillAdjustmentStorageProtocol,
        gymId: String
    ) {
        self.storage = storage
        self.memberStorage = memberStorage
        self.historyStorage = historyStorage
        self.discountStorage = discountStorage
        self.adjustmentStorage = adjustmentStorage
        self.gymId = gymId
    }

    public func payments(memberId: String) async throws -> [Payment] {
        try await storage.getPayments(memberId: memberId)
    }

    public func allPayments() async throws -> [Payment] {
        try await storage.getPayments(gymId: gymId)
    }

    public func addPayment(memberId: String, _ details: NewPayment) async throws -> Payment {
        guard details.amount > 0 else { throw PaymentError.invalidAmount }
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        let trimmedNote = details.note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBill = details.billNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
        let payment = Payment(
            gymId: gymId,
            memberId: member.id,
            amount: details.amount,
            paidOn: details.paidOn,
            mode: details.mode,
            note: (trimmedNote?.isEmpty ?? true) ? nil : trimmedNote,
            billNumber: (trimmedBill?.isEmpty ?? true) ? nil : trimmedBill,
            forMonth: details.forMonth
        )
        try await storage.savePayment(payment)
        return payment
    }

    public func addPayments(memberId: String, _ details: [NewPayment]) async throws {
        guard !details.isEmpty, details.allSatisfy({ $0.amount > 0 }) else { throw PaymentError.invalidAmount }
        for item in details { _ = try await addPayment(memberId: memberId, item) }
    }

    public func deletePayment(id: String) async throws {
        try await storage.markAsDeleted(id: id)
    }

    public func dues(memberId: String) async throws -> MemberDues {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        let history = try await historyStorage.getHistory(memberId: memberId)
        let discounts = try await discountStorage.getDiscounts(memberId: memberId)
        let adjustments = try await adjustmentStorage.getAdjustments(memberId: memberId)
        let payments = try await storage.getPayments(memberId: memberId)
        return DuesCalculator.dues(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, now: Date().timeIntervalSince1970)
    }

    public func pendingMonths(memberId: String) async throws -> [PendingCycle] {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        let history = try await historyStorage.getHistory(memberId: memberId)
        let discounts = try await discountStorage.getDiscounts(memberId: memberId)
        let adjustments = try await adjustmentStorage.getAdjustments(memberId: memberId)
        let payments = try await storage.getPayments(memberId: memberId)
        return DuesCalculator.pending(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, now: Date().timeIntervalSince1970)
    }

    public func monthlyDues(memberId: String, year: Int) async throws -> [MonthDue] {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        let history = try await historyStorage.getHistory(memberId: memberId)
        let discounts = try await discountStorage.getDiscounts(memberId: memberId)
        let adjustments = try await adjustmentStorage.getAdjustments(memberId: memberId)
        let payments = try await storage.getPayments(memberId: memberId)
        return DuesCalculator.monthly(member: member, history: history, discounts: discounts, adjustments: adjustments, payments: payments, year: year, now: Date().timeIntervalSince1970)
    }

    public func discounts(memberId: String) async throws -> [MemberDiscount] {
        try await discountStorage.getDiscounts(memberId: memberId)
    }

    public func addDiscount(memberId: String, _ details: NewDiscount) async throws -> MemberDiscount {
        try validate(details)
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        let trimmedNote = details.note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let discount = MemberDiscount(
            gymId: gymId,
            memberId: member.id,
            kind: details.kind,
            value: details.value,
            split: details.split,
            fromMonth: details.fromMonth,
            toMonth: details.toMonth,
            note: (trimmedNote?.isEmpty ?? true) ? nil : trimmedNote
        )
        try await ensureUnpaid(member: member, replacing: nil, with: discount)
        try await discountStorage.saveDiscount(discount)
        return discount
    }

    public func updateDiscount(id: String, _ details: NewDiscount) async throws -> MemberDiscount {
        try validate(details)
        guard let old = try await discountStorage.getDiscount(id: id), !old.isDeleted else {
            throw PaymentError.discountNotFound
        }
        guard let member = try await memberStorage.getMember(id: old.memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        let trimmedNote = details.note?.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = old
        updated.kind = details.kind
        updated.value = details.value
        updated.split = details.split
        updated.fromMonth = details.fromMonth
        updated.toMonth = details.toMonth
        updated.note = (trimmedNote?.isEmpty ?? true) ? nil : trimmedNote
        updated.updatedAt = Date().timeIntervalSince1970
        try await ensureUnpaid(member: member, replacing: old, with: updated)
        try await discountStorage.saveDiscount(updated)
        return updated
    }

    private func validate(_ details: NewDiscount) throws {
        let valid: Bool
        switch details.kind {
        case .percent: valid = (1...100).contains(details.value)
        case .amount: valid = details.value > 0
        case .final: valid = details.value >= 0
        }
        guard valid else { throw PaymentError.invalidDiscount }
        if let split = details.split {
            guard details.kind != .percent, split.cardio >= 0, split.strength >= 0, split.personal >= 0, split.total == details.value else {
                throw PaymentError.invalidDiscount
            }
        }
        if let to = details.toMonth, to < details.fromMonth { throw PaymentError.endBeforeStart }
    }

    public func endDiscount(id: String, lastMonth: String) async throws {
        guard let discount = try await discountStorage.getDiscount(id: id), !discount.isDeleted else {
            throw PaymentError.discountNotFound
        }
        guard lastMonth >= discount.fromMonth else { throw PaymentError.endBeforeStart }
        var ended = discount
        ended.toMonth = lastMonth
        ended.updatedAt = Date().timeIntervalSince1970
        guard let member = try await memberStorage.getMember(id: discount.memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        try await ensureUnpaid(member: member, replacing: discount, with: ended)
        try await discountStorage.saveDiscount(ended)
    }

    public func cycleChoices(memberId: String) async throws -> [CycleChoice] {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        return DuesCalculator.cycleChoices(
            member: member,
            history: try await historyStorage.getHistory(memberId: memberId),
            adjustments: try await adjustmentStorage.getAdjustments(memberId: memberId),
            discounts: try await discountStorage.getDiscounts(memberId: memberId),
            payments: try await storage.getPayments(memberId: memberId),
            now: Date().timeIntervalSince1970
        )
    }

    public func planTimeline(memberId: String) async throws -> [PlanTimelineRow] {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        return DuesCalculator.timeline(
            member: member,
            history: try await historyStorage.getHistory(memberId: memberId),
            discounts: try await discountStorage.getDiscounts(memberId: memberId),
            adjustments: try await adjustmentStorage.getAdjustments(memberId: memberId),
            payments: try await storage.getPayments(memberId: memberId),
            now: Date().timeIntervalSince1970
        )
    }

    public func planStartChoices(memberId: String, months: Int) async throws -> [CycleChoice] {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        return DuesCalculator.startChoices(
            member: member,
            history: try await historyStorage.getHistory(memberId: memberId),
            discounts: try await discountStorage.getDiscounts(memberId: memberId),
            adjustments: try await adjustmentStorage.getAdjustments(memberId: memberId),
            payments: try await storage.getPayments(memberId: memberId),
            cycleMonths: months,
            now: Date().timeIntervalSince1970
        )
    }

    public func removeDiscount(id: String) async throws {
        guard let discount = try await discountStorage.getDiscount(id: id), !discount.isDeleted else {
            throw PaymentError.discountNotFound
        }
        guard let member = try await memberStorage.getMember(id: discount.memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        try await ensureUnpaid(member: member, replacing: discount, with: nil)
        try await discountStorage.markAsDeleted(id: id)
    }

    /// A bill that has payments keeps its discount. Throws `billPaid` when swapping `old` for `new` would change one.
    private func ensureUnpaid(member: Member, replacing old: MemberDiscount?, with new: MemberDiscount?) async throws {
        let current = try await discountStorage.getDiscounts(memberId: member.id)
        var next = current.filter { $0.id != old?.id }
        if let new { next.append(new) }
        let locked = DuesCalculator.changesPaidCycle(
            member: member,
            history: try await historyStorage.getHistory(memberId: member.id),
            old: current,
            new: next,
            adjustments: try await adjustmentStorage.getAdjustments(memberId: member.id),
            payments: try await storage.getPayments(memberId: member.id),
            now: Date().timeIntervalSince1970
        )
        if locked { throw PaymentError.billPaid }
    }

    public func billTerms(memberId: String, month: String) async throws -> BillTerms? {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        return DuesCalculator.billTerms(
            member: member,
            history: try await historyStorage.getHistory(memberId: memberId),
            adjustments: try await adjustmentStorage.getAdjustments(memberId: memberId),
            month: month,
            now: Date().timeIntervalSince1970
        )
    }

    public func adjustBill(memberId: String, month: String, fee: MemberFee, reason: String) async throws {
        guard fee.cardio >= 0, fee.strength >= 0, fee.personal >= 0 else { throw PaymentError.invalidFee }
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReason.isEmpty else { throw PaymentError.reasonRequired }
        guard let terms = try await billTerms(memberId: memberId, month: month) else { throw PaymentError.noBillForMonth }
        var adjustment = MemberBillAdjustment(
            gymId: gymId, memberId: memberId, month: terms.cycleStart, fee: fee,
            originalTotal: terms.planFee.total, reason: cleanReason
        )
        // Editing again keeps when it was first adjusted.
        if let existing = terms.adjustment { adjustment.createdAt = existing.createdAt }
        try await adjustmentStorage.saveAdjustment(adjustment)
    }

    public func revertAdjustment(memberId: String, month: String) async throws {
        guard let terms = try await billTerms(memberId: memberId, month: month) else { throw PaymentError.noBillForMonth }
        guard let existing = terms.adjustment else { return }
        try await adjustmentStorage.markAsDeleted(id: existing.id)
    }

    public func categoryReport(year: Int) async throws -> CategoryReport {
        CategoryReport.make(
            members: try await memberStorage.getMembers(gymId: gymId),
            history: try await historyStorage.getHistory(gymId: gymId),
            discounts: try await discountStorage.getDiscounts(gymId: gymId),
            adjustments: try await adjustmentStorage.getAdjustments(gymId: gymId),
            payments: try await storage.getPayments(gymId: gymId),
            year: year,
            now: Date().timeIntervalSince1970
        )
    }

    public func dueRows() async throws -> [MemberDueRow] {
        let members = try await memberStorage.getMembers(gymId: gymId)
        let history = try await historyStorage.getHistory(gymId: gymId)
        let discounts = try await discountStorage.getDiscounts(gymId: gymId)
        let adjustments = try await adjustmentStorage.getAdjustments(gymId: gymId)
        let payments = try await storage.getPayments(gymId: gymId)
        let now = Date().timeIntervalSince1970
        let rows = members.map { member -> MemberDueRow in
            let own = history.filter { $0.memberId == member.id }
            let next = DuesCalculator.nextCycle(member: member, history: own, now: now)
            return MemberDueRow(
                member: member,
                dues: DuesCalculator.dues(
                    member: member,
                    history: own,
                    discounts: discounts.filter { $0.memberId == member.id },
                    adjustments: adjustments.filter { $0.memberId == member.id },
                    payments: payments.filter { $0.memberId == member.id },
                    now: now
                ),
                nextCycleStart: next?.start,
                cycleMonths: next?.months
            )
        }
        return rows.sorted { $0.dues.balance > $1.dues.balance }
    }
}
