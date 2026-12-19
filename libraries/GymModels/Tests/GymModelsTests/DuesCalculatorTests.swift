import Testing
import Foundation
@testable import GymModels

/// 1 Jan 2026 UTC.
private let jan1: Double = 1_767_225_600

private func epoch(month: Int) -> Double {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar.date(from: DateComponents(year: 2026, month: month, day: 10))?.timeIntervalSince1970 ?? 0
}

private func member(cycle: BillingCycle = .monthly, total: Int = 1000) -> Member {
    Member(gymId: "g", name: "A", joinedOn: jan1, billingCycle: cycle, fee: MemberFee(cardio: total))
}

@Test func monthlyMemberIsChargedEveryMonthSinceJoining() {
    let charged = DuesCalculator.charged(member: member(), history: [], now: epoch(month: 3))
    #expect(charged == 3000)
}

@Test func quarterlyMemberIsChargedOncePerCycle() {
    let m = member(cycle: .quarterly, total: 3000)
    #expect(DuesCalculator.charged(member: m, history: [], now: epoch(month: 3)) == 3000)
    #expect(DuesCalculator.charged(member: m, history: [], now: epoch(month: 4)) == 6000)
}

@Test func partialPaymentLeavesBalance() {
    let m = member()
    let payment = Payment(gymId: "g", memberId: m.id, amount: 400)
    let dues = DuesCalculator.dues(member: m, history: [], payments: [payment], now: epoch(month: 1))
    #expect(dues.balance == 600)
    #expect(dues.status == .partial)
}

@Test func deletedPaymentsDoNotCount() {
    let m = member()
    let payment = Payment(gymId: "g", memberId: m.id, amount: 1000, deletedAt: 1)
    let dues = DuesCalculator.dues(member: m, history: [], payments: [payment], now: epoch(month: 1))
    #expect(dues.status == .unpaid)
}

@Test func laterPriceRiseDoesNotChangePastMonths() {
    let m = member(total: 1500)
    let history = [
        MemberPlanHistory(gymId: "g", memberId: m.id, month: "2026-01", billingCycle: .monthly, fee: MemberFee(cardio: 1000)),
        MemberPlanHistory(gymId: "g", memberId: m.id, month: "2026-03", billingCycle: .monthly, fee: MemberFee(cardio: 1500))
    ]
    // Jan 1000 + Feb 1000 + Mar 1500
    #expect(DuesCalculator.charged(member: m, history: history, now: epoch(month: 3)) == 3500)
}
