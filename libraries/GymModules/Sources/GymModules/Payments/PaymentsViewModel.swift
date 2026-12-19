import Foundation
import SkipFuse
import Observation
import GymModels
import GymRepository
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
