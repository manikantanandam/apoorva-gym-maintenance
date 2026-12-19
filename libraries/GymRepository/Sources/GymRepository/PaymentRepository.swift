import Foundation
import GymModels
import GymStorage

public enum PaymentError: Error, Equatable, Sendable {
    case invalidAmount
    case memberNotFound
}

/// What the Record payment form collects. Amount is in whole rupees.
public struct NewPayment: Sendable {
    public var amount: Int
    public var paidOn: Double
    public var mode: PaymentMode
    public var note: String?
    /// First month of the cycle this payment is for, or nil for an advance.
    public var forMonth: String?

    public init(amount: Int, paidOn: Double = Date().timeIntervalSince1970, mode: PaymentMode = .cash, note: String? = nil, forMonth: String? = nil) {
        self.amount = amount
        self.paidOn = paidOn
        self.mode = mode
        self.note = note
        self.forMonth = forMonth
    }
}

/// A member with what they owe, for the Dues list.
public struct MemberDueRow: Identifiable, Hashable, Sendable {
    public var member: Member
    public var dues: MemberDues
    public var id: String { member.id }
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
    /// The 12 months of `year` for one member, showing which are paid.
    func monthlyDues(memberId: String, year: Int) async throws -> [MonthDue]
    /// Every member of the gym with their dues, largest balance first.
    func dueRows() async throws -> [MemberDueRow]
}

/// Offline-first: reads and writes go to local SQLite. Firestore sync will be layered on later.
public final class PaymentRepository: PaymentRepositoryProtocol {
    private let storage: any PaymentStorageProtocol
    private let memberStorage: any MemberStorageProtocol
    private let historyStorage: any MemberPlanHistoryStorageProtocol
    private let gymId: String

    public init(
        storage: any PaymentStorageProtocol,
        memberStorage: any MemberStorageProtocol,
        historyStorage: any MemberPlanHistoryStorageProtocol,
        gymId: String
    ) {
        self.storage = storage
        self.memberStorage = memberStorage
        self.historyStorage = historyStorage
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
        let payment = Payment(
            gymId: gymId,
            memberId: member.id,
            amount: details.amount,
            paidOn: details.paidOn,
            mode: details.mode,
            note: (trimmedNote?.isEmpty ?? true) ? nil : trimmedNote,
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
        let payments = try await storage.getPayments(memberId: memberId)
        return DuesCalculator.dues(member: member, history: history, payments: payments, now: Date().timeIntervalSince1970)
    }

    public func pendingMonths(memberId: String) async throws -> [PendingCycle] {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        let history = try await historyStorage.getHistory(memberId: memberId)
        let payments = try await storage.getPayments(memberId: memberId)
        return DuesCalculator.pending(member: member, history: history, payments: payments, now: Date().timeIntervalSince1970)
    }

    public func monthlyDues(memberId: String, year: Int) async throws -> [MonthDue] {
        guard let member = try await memberStorage.getMember(id: memberId), !member.isDeleted else {
            throw PaymentError.memberNotFound
        }
        let history = try await historyStorage.getHistory(memberId: memberId)
        let payments = try await storage.getPayments(memberId: memberId)
        return DuesCalculator.monthly(member: member, history: history, payments: payments, year: year, now: Date().timeIntervalSince1970)
    }

    public func dueRows() async throws -> [MemberDueRow] {
        let members = try await memberStorage.getMembers(gymId: gymId)
        let history = try await historyStorage.getHistory(gymId: gymId)
        let payments = try await storage.getPayments(gymId: gymId)
        let now = Date().timeIntervalSince1970
        let rows = members.map { member in
            MemberDueRow(
                member: member,
                dues: DuesCalculator.dues(
                    member: member,
                    history: history.filter { $0.memberId == member.id },
                    payments: payments.filter { $0.memberId == member.id },
                    now: now
                )
            )
        }
        return rows.sorted { $0.dues.balance > $1.dues.balance }
    }
}
