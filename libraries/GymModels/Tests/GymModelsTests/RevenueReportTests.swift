import Testing
import Foundation
@testable import GymModels

private func epoch(year: Int, month: Int) -> Double {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar.date(from: DateComponents(year: year, month: month, day: 10))?.timeIntervalSince1970 ?? 0
}

private func payment(_ amount: Int, year: Int = 2026, month: Int, mode: PaymentMode = .cash, deleted: Bool = false) -> Payment {
    Payment(gymId: "g", memberId: "m", amount: amount, paidOn: epoch(year: year, month: month), mode: mode, deletedAt: deleted ? 1 : nil)
}

@Test func revenueIsCountedByPaymentDate() {
    let months = RevenueReport.monthly(payments: [payment(500, month: 1), payment(300, month: 1), payment(700, month: 3)], year: 2026)
    #expect(months[0].amount == 800 && months[0].count == 2)
    #expect(months[1].amount == 0)
    #expect(months[2].amount == 700)
}

@Test func deletedPaymentsAndOtherYearsAreLeftOut() {
    let months = RevenueReport.monthly(payments: [payment(500, month: 1, deleted: true), payment(900, year: 2025, month: 1)], year: 2026)
    #expect(months.reduce(0) { $0 + $1.amount } == 0)
}

@Test func modesAreTotalledLargestFirst() {
    let modes = RevenueReport.byMode(payments: [payment(200, month: 1, mode: .upi), payment(500, month: 2, mode: .cash)], year: 2026)
    #expect(modes.map { $0.mode } == [.cash, .upi])
}

@Test func yearsRunFromFirstPaymentToNow() {
    let years = RevenueReport.years(payments: [payment(100, year: 2024, month: 5)], now: epoch(year: 2026, month: 12))
    #expect(years == [2026, 2025, 2024])
}
