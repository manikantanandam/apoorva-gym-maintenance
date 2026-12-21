import Testing
import Foundation
@testable import GymModels

/// 1 Jan 2026 UTC.
private let jan1: Double = 1_767_225_600

private func epoch(month: Int, day: Int = 10, year: Int = 2026) -> Double {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar.date(from: DateComponents(year: year, month: month, day: day))?.timeIntervalSince1970 ?? 0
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

@Test func monthlyViewMarksOldestUnpaidFirst() {
    let m = member()
    let payment = Payment(gymId: "g", memberId: m.id, amount: 1500)
    let months = DuesCalculator.monthly(member: m, history: [], payments: [payment], year: 2026, now: epoch(month: 3))
    #expect(months[0].status == .paid)
    #expect(months[1].status == .partial)
    #expect(months[1].paid == 500)
    #expect(months[2].status == .unpaid)
    #expect(months[3].status == nil)
}

@Test func monthsInsideAQuarterShareTheCycleStatus() {
    let m = member(cycle: .quarterly, total: 3000)
    let months = DuesCalculator.monthly(member: m, history: [], payments: [], year: 2026, now: epoch(month: 2))
    #expect(months[0].status == .unpaid)
    #expect(months[2].status == .unpaid)
    #expect(months[2].cycleStart == "2026-01")
    #expect(months[3].status == nil)
}

@Test func pendingListsOnlyUnpaidMonths() {
    let m = member()
    let payment = Payment(gymId: "g", memberId: m.id, amount: 1400)
    let pending = DuesCalculator.pending(member: m, history: [], payments: [payment], now: epoch(month: 3))
    #expect(pending.map { $0.startMonth } == ["2026-02", "2026-03"])
    #expect(pending[0].balance == 600)
    #expect(pending[1].balance == 1000)
}

@Test func partialPaymentsTaggedToAMonthBuildUpThatMonth() {
    let m = member()
    let first = Payment(gymId: "g", memberId: m.id, amount: 400, forMonth: "2026-02")
    let second = Payment(gymId: "g", memberId: m.id, amount: 300, forMonth: "2026-02")
    let months = DuesCalculator.monthly(member: m, history: [], payments: [first, second], year: 2026, now: epoch(month: 3))
    #expect(months[0].status == .unpaid)
    #expect(months[1].status == .partial)
    #expect(months[1].paid == 700)
    #expect(months[2].status == .unpaid)
}

@Test func taggedPaymentBeyondItsMonthOverflowsToTheOldestUnpaid() {
    let m = member()
    let payment = Payment(gymId: "g", memberId: m.id, amount: 1500, forMonth: "2026-02")
    let months = DuesCalculator.monthly(member: m, history: [], payments: [payment], year: 2026, now: epoch(month: 3))
    #expect(months[1].status == .paid)
    #expect(months[0].paid == 500)
    #expect(months[0].status == .partial)
}

@Test func splitterFillsTickedMonthsOldestFirst() {
    let jan = PendingCycle(startMonth: "2026-01", months: 1, charged: 1000, paid: 400)
    let feb = PendingCycle(startMonth: "2026-02", months: 1, charged: 1000, paid: 0)
    let parts = PaymentSplitter.split(amount: 1200, across: [feb, jan])
    #expect(parts.count == 2)
    #expect(parts[0].month == "2026-01" && parts[0].amount == 600)
    #expect(parts[1].month == "2026-02" && parts[1].amount == 600)
}

@Test func splitterKeepsAPartialPaymentOnOneMonth() {
    let jan = PendingCycle(startMonth: "2026-01", months: 1, charged: 1000, paid: 0)
    let parts = PaymentSplitter.split(amount: 300, across: [jan])
    #expect(parts.count == 1 && parts[0].amount == 300)
    #expect(PaymentSplitter.split(amount: 300, across: [])[0].month == nil)
}

private func discount(_ value: Int, kind: DiscountKind = .percent, from: String, to: String? = nil) -> MemberDiscount {
    MemberDiscount(gymId: "g", memberId: "m", kind: kind, value: value, fromMonth: from, toMonth: to)
}

@Test func discountLowersOnlyTheMonthsItCovers() {
    let m = member()
    let off = [discount(50, from: "2026-02", to: "2026-03")]
    // Jan 1000 + Feb 500 + Mar 500 + Apr 1000
    #expect(DuesCalculator.charged(member: m, history: [], discounts: off, now: epoch(month: 4)) == 3000)
}

@Test func aRevokedDiscountCanBeResumedLater() {
    let m = member()
    let runs = [discount(200, kind: .amount, from: "2026-01", to: "2026-02"), discount(200, kind: .amount, from: "2026-05")]
    // Jan 800, Feb 800, Mar 1000, Apr 1000, May 800
    #expect(DuesCalculator.charged(member: m, history: [], discounts: runs, now: epoch(month: 5)) == 4400)
}

@Test func openEndedDiscountKeepsApplyingUntilEnded() {
    let m = member()
    let open = [discount(10, from: "2026-01")]
    #expect(DuesCalculator.charged(member: m, history: [], discounts: open, now: epoch(month: 3)) == 2700)
    var ended = open[0]
    ended.toMonth = "2026-01"
    #expect(DuesCalculator.charged(member: m, history: [], discounts: [ended], now: epoch(month: 3)) == 2900)
}

@Test func discountNeverTakesMoreThanTheCharge() {
    let m = member()
    #expect(DuesCalculator.charged(member: m, history: [], discounts: [discount(5000, kind: .amount, from: "2026-01")], now: epoch(month: 1)) == 0)
}

@Test func discountIsSharedAcrossServices() {
    let m = Member(id: "m", gymId: "g", name: "A", joinedOn: jan1, fee: MemberFee(cardio: 500, strength: 300, personal: 200))
    let report = CategoryReport.make(members: [m], history: [], discounts: [discount(50, from: "2026-01")], payments: [], year: 2026, now: epoch(month: 1))
    #expect(report.figures(.cardio).charged == 250)
    #expect(report.figures(.personal).charged == 100)
}

@Test func monthlyViewShowsTheDiscount() {
    let m = member()
    let months = DuesCalculator.monthly(member: m, history: [], discounts: [discount(100, kind: .amount, from: "2026-01")], payments: [], year: 2026, now: epoch(month: 1))
    #expect(months[0].charged == 900 && months[0].discount == 100)
}

private func adjustment(_ total: Int, month: String) -> MemberBillAdjustment {
    MemberBillAdjustment(gymId: "g", memberId: "m", month: month, fee: MemberFee(cardio: total), originalTotal: 1000, reason: "Fix")
}

@Test func adjustedBillReplacesOnlyThatMonth() {
    let m = member()
    // Jan 1000, Feb 400 (adjusted), Mar 1000
    #expect(DuesCalculator.charged(member: m, history: [], adjustments: [adjustment(400, month: "2026-02")], now: epoch(month: 3)) == 2400)
}

@Test func aWaivedMonthChargesNothingAndRevertingRestoresIt() {
    let m = member()
    let waived = adjustment(0, month: "2026-01")
    #expect(DuesCalculator.charged(member: m, history: [], adjustments: [waived], now: epoch(month: 1)) == 0)
    var reverted = waived
    reverted.deletedAt = 1
    #expect(DuesCalculator.charged(member: m, history: [], adjustments: [reverted], now: epoch(month: 1)) == 1000)
}

@Test func discountStillAppliesOnTopOfAnAdjustment() {
    let m = member()
    let result = DuesCalculator.charged(member: m, history: [], discounts: [discount(50, from: "2026-01")], adjustments: [adjustment(600, month: "2026-01")], now: epoch(month: 1))
    #expect(result == 300)
}

@Test func tappingAMonthInsideACycleFindsTheCycleStart() {
    let m = member(cycle: .quarterly, total: 3000)
    let terms = DuesCalculator.billTerms(member: m, history: [], adjustments: [], month: "2026-03", now: epoch(month: 4))
    #expect(terms?.cycleStart == "2026-01" && terms?.months == 3 && terms?.planFee.total == 3000)
    #expect(DuesCalculator.billTerms(member: m, history: [], adjustments: [], month: "2025-12", now: epoch(month: 4)) == nil)
}

@Test func adjustedFlagShowsOnTheMonthlyView() {
    let m = member()
    let months = DuesCalculator.monthly(member: m, history: [], adjustments: [adjustment(400, month: "2026-01")], payments: [], year: 2026, now: epoch(month: 2))
    #expect(months[0].isAdjusted && months[0].charged == 400)
    #expect(!months[1].isAdjusted)
}

@Test func cycleIsChargedOnlyFromItsStartDay() {
    let joinedDec16 = Member(gymId: "g", name: "A", joinedOn: epoch(month: 12, day: 16, year: 2025), fee: MemberFee(cardio: 1000))
    #expect(DuesCalculator.charged(member: joinedDec16, history: [], now: epoch(month: 1, day: 15)) == 1000)
    #expect(DuesCalculator.charged(member: joinedDec16, history: [], now: epoch(month: 1, day: 18)) == 2000)
}

@Test func finalAmountWithASplitChargesExactlyThoseAmounts() {
    let gross = MemberFee(cardio: 500, strength: 500, personal: 2000)
    let d = MemberDiscount(gymId: "g", memberId: "m", kind: .final, value: 1500, split: MemberFee(cardio: 250, strength: 250, personal: 1000), fromMonth: "2026-09")
    let net = MemberDiscount.net(of: gross, discounts: [d], firstMonth: "2026-09", lastMonth: "2026-09")
    #expect(net == MemberFee(cardio: 250, strength: 250, personal: 1000))
}

@Test func finalAmountDoesNotStackWithItself() {
    let gross = MemberFee(cardio: 500, strength: 500, personal: 2000)
    let split = MemberFee(cardio: 250, strength: 250, personal: 1000)
    let a = MemberDiscount(gymId: "g", memberId: "m", kind: .final, value: 1500, split: split, fromMonth: "2026-09")
    let b = MemberDiscount(gymId: "g", memberId: "m", kind: .final, value: 1500, split: split, fromMonth: "2026-09")
    let net = MemberDiscount.net(of: gross, discounts: [a, b], firstMonth: "2026-09", lastMonth: "2026-09")
    #expect(net.total == 1500)
}
