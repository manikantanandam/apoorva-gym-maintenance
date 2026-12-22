import Foundation
import SkipFuse
import Observation
import GymModels
import GymRepository
import GymServices
import ManiLogger

private let logger = AppLogger(category: .ui)

@MainActor
@Observable
public final class PaymentsViewModel {
    /// Every member with their dues, largest balance first.
    public private(set) var rows: [MemberDueRow] = []
    public private(set) var isLoading = false
    public var errorMessage: String?
    /// The gym's currency, set by the app shell from `Gym.currency`.
    public var currency = "INR"

    /// Set by the app shell; silent until then.
    public var analytics: AnalyticsServicing = NoOpAnalyticsService()

    private let repository: any PaymentRepositoryProtocol

    public init(repository: any PaymentRepositoryProtocol) {
        self.repository = repository
    }

    /// Members who owe something.
    public var owingRows: [MemberDueRow] { rows.filter { $0.dues.balance > 0 } }

    public var totalOutstanding: Int { owingRows.reduce(0) { $0 + $1.dues.balance } }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            rows = try await repository.dueRows()
        } catch {
            logger.error("Loading dues failed: \(error.localizedDescription)")
            errorMessage = "Could not load dues."
        }
    }

    func payments(memberId: String) async -> [Payment] {
        do {
            return try await repository.payments(memberId: memberId)
        } catch {
            logger.error("Loading payments failed: \(error.localizedDescription)")
            errorMessage = "Could not load payments."
            return []
        }
    }

    func dues(memberId: String) async -> MemberDues? {
        try? await repository.dues(memberId: memberId)
    }

    func pendingMonths(memberId: String) async -> [PendingCycle] {
        (try? await repository.pendingMonths(memberId: memberId)) ?? []
    }

    func discounts(memberId: String) async -> [MemberDiscount] {
        (try? await repository.discounts(memberId: memberId)) ?? []
    }

    func cycleChoices(memberId: String) async -> [CycleChoice] {
        (try? await repository.cycleChoices(memberId: memberId)) ?? []
    }

    func planTimeline(memberId: String) async -> [PlanTimelineRow] {
        (try? await repository.planTimeline(memberId: memberId)) ?? []
    }

    func planStartChoices(memberId: String, months: Int) async -> [CycleChoice] {
        (try? await repository.planStartChoices(memberId: memberId, months: months)) ?? []
    }

    /// Returns true when the discount was saved, so the caller can dismiss its form.
    func addDiscount(memberId: String, _ details: NewDiscount) async -> Bool {
        do {
            try await repository.addDiscount(memberId: memberId, details)
            await load()
            return true
        } catch PaymentError.invalidDiscount {
            errorMessage = "Enter a percent from 1 to 100, or an amount above zero."
            return false
        } catch PaymentError.endBeforeStart {
            errorMessage = "The end month can't be before the start month."
            return false
        } catch PaymentError.billPaid {
            errorMessage = Self.paidBillMessage
            return false
        } catch {
            logger.error("Adding discount failed: \(error.localizedDescription)")
            errorMessage = "Could not save the discount."
            return false
        }
    }

    /// Returns true when the discount was changed.
    func updateDiscount(id: String, _ details: NewDiscount) async -> Bool {
        do {
            _ = try await repository.updateDiscount(id: id, details)
            await load()
            return true
        } catch PaymentError.invalidDiscount {
            errorMessage = "Enter a percent from 1 to 100, or an amount above zero."
            return false
        } catch PaymentError.endBeforeStart {
            errorMessage = "The end month can't be before the start month."
            return false
        } catch PaymentError.billPaid {
            errorMessage = Self.paidBillMessage
            return false
        } catch {
            logger.error("Updating discount failed: \(error.localizedDescription)")
            errorMessage = "Could not save the discount."
            return false
        }
    }

    /// Returns true when the discount was ended.
    func endDiscount(id: String, lastMonth: String) async -> Bool {
        do {
            try await repository.endDiscount(id: id, lastMonth: lastMonth)
            await load()
            return true
        } catch PaymentError.endBeforeStart {
            errorMessage = "Pick a month after the discount started."
            return false
        } catch PaymentError.billPaid {
            errorMessage = Self.paidBillMessage
            return false
        } catch {
            logger.error("Ending discount failed: \(error.localizedDescription)")
            errorMessage = "Could not end the discount."
            return false
        }
    }

    static let paidBillMessage = "A bill with this discount has payments. Delete those payments first to change the discount."

    /// Returns true when the discount was removed.
    func removeDiscount(id: String) async -> Bool {
        do {
            try await repository.removeDiscount(id: id)
            await load()
            return true
        } catch PaymentError.billPaid {
            errorMessage = Self.paidBillMessage
            return false
        } catch {
            logger.error("Removing discount failed: \(error.localizedDescription)")
            errorMessage = "Could not remove the discount."
            return false
        }
    }

    func billTerms(memberId: String, month: String) async -> BillTerms? {
        try? await repository.billTerms(memberId: memberId, month: month)
    }

    /// Returns true when the correction was saved, so the caller can dismiss its form.
    func adjustBill(memberId: String, month: String, fee: MemberFee, reason: String) async -> Bool {
        do {
            try await repository.adjustBill(memberId: memberId, month: month, fee: fee, reason: reason)
            await load()
            return true
        } catch PaymentError.reasonRequired {
            errorMessage = "Add a short reason so the change can be explained later."
            return false
        } catch PaymentError.invalidFee {
            errorMessage = "Fees can't be negative."
            return false
        } catch PaymentError.noBillForMonth {
            errorMessage = "There is no bill for that month."
            return false
        } catch {
            logger.error("Adjusting bill failed: \(error.localizedDescription)")
            errorMessage = "Could not save the change."
            return false
        }
    }

    func revertAdjustment(memberId: String, month: String) async -> Bool {
        do {
            try await repository.revertAdjustment(memberId: memberId, month: month)
            await load()
            return true
        } catch {
            logger.error("Reverting adjustment failed: \(error.localizedDescription)")
            errorMessage = "Could not revert the change."
            return false
        }
    }

    func monthlyDues(memberId: String, year: Int) async -> [MonthDue] {
        do {
            return try await repository.monthlyDues(memberId: memberId, year: year)
        } catch {
            logger.error("Loading monthly dues failed: \(error.localizedDescription)")
            errorMessage = "Could not load the monthly history."
            return []
        }
    }

    /// Returns true when the payment was saved, so the caller can dismiss its form.
    func addPayment(memberId: String, _ details: NewPayment) async -> Bool {
        do {
            try await repository.addPayment(memberId: memberId, details)
            analytics.log(.paymentRecorded(mode: details.mode.rawValue, months: 1))
            await load()
            return true
        } catch PaymentError.invalidAmount {
            errorMessage = "Enter an amount above zero."
            return false
        } catch {
            logger.error("Adding payment failed: \(error.localizedDescription)")
            errorMessage = "Could not save the payment."
            return false
        }
    }

    /// Saves one payment per month the owner ticked. Returns true when all were saved.
    func addPayments(memberId: String, _ details: [NewPayment]) async -> Bool {
        do {
            try await repository.addPayments(memberId: memberId, details)
            if let first = details.first { analytics.log(.paymentRecorded(mode: first.mode.rawValue, months: details.count)) }
            await load()
            return true
        } catch PaymentError.invalidAmount {
            errorMessage = "Enter an amount above zero."
            return false
        } catch {
            logger.error("Adding payments failed: \(error.localizedDescription)")
            errorMessage = "Could not save the payment."
            return false
        }
    }

    func deletePayment(id: String) async {
        do {
            try await repository.deletePayment(id: id)
            await load()
        } catch RemoteWriteError.rejected(let message) {
            // Firestore refused it, so the payment is still there on this phone too.
            logger.error("Server refused the payment delete: \(message)")
            errorMessage = "The server refused the delete. Check your sign-in and connection, then try again."
        } catch {
            logger.error("Deleting payment failed: \(error.localizedDescription)")
            errorMessage = "Could not delete the payment."
        }
    }

    /// "₹500" for INR, "500 USD" for other codes.
    func formatted(_ amount: Int) -> String {
        currency == "INR" ? "₹\(amount)" : "\(amount) \(currency)"
    }
}
