import Foundation
import SkipFuse
import Observation
import GymModels
import GymRepository
import ManiLogger

private let logger = AppLogger(category: .ui)

@MainActor
@Observable
public final class ReportsViewModel {
    public private(set) var payments: [Payment] = []
    public private(set) var dueRows: [MemberDueRow] = []
    public private(set) var isLoading = false
    public var errorMessage: String?
    /// The gym's currency, set by the app shell from `Gym.currency`.
    public var currency = "INR"
    public var year = Int(MemberPlanHistory.monthKey(for: Date().timeIntervalSince1970).prefix(4)) ?? 2026

    /// Cardio, strength and personal training figures for `year`, and which service the chart shows.
    public private(set) var categoryReport: CategoryReport?
    public var category = FeeCategory.cardio

    private let repository: any PaymentRepositoryProtocol

    public init(repository: any PaymentRepositoryProtocol) {
        self.repository = repository
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            payments = try await repository.allPayments()
            dueRows = try await repository.dueRows()
        } catch {
            logger.error("Loading reports failed: \(error.localizedDescription)")
            errorMessage = "Could not load the reports."
        }
    }

    /// Reloads the service-wise figures for the selected year. Called when the year changes.
    public func loadCategories() async {
        do {
            categoryReport = try await repository.categoryReport(year: year)
        } catch {
            logger.error("Loading service report failed: \(error.localizedDescription)")
            errorMessage = "Could not load the service report."
        }
    }

    var years: [Int] { RevenueReport.years(payments: payments, now: Date().timeIntervalSince1970) }
    var months: [MonthRevenue] { RevenueReport.monthly(payments: payments, year: year) }
    var modes: [(mode: PaymentMode, amount: Int)] { RevenueReport.byMode(payments: payments, year: year) }
    var collectedInYear: Int { months.reduce(0) { $0 + $1.amount } }
    var largestMonth: Int { months.map { $0.amount }.max() ?? 0 }

    /// Everything members still owe today, whatever year is selected.
    var outstanding: Int { dueRows.filter { $0.dues.balance > 0 }.reduce(0) { $0 + $1.dues.balance } }
    func memberCount(_ status: DueStatus) -> Int { dueRows.filter { $0.dues.status == status }.count }

    /// "₹500" for INR, "500 USD" for other codes.
    func formatted(_ amount: Int) -> String {
        currency == "INR" ? "₹\(amount)" : "\(amount) \(currency)"
    }
}
