import Testing
import Foundation
@testable import GymModels

private func utc(_ year: Int, _ month: Int, _ day: Int = 10) -> Double {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar.date(from: DateComponents(year: year, month: month, day: day))?.timeIntervalSince1970 ?? 0
}

private func discount(
    _ kind: DiscountKind, _ value: Int, split: MemberFee? = nil, from: String, to: String? = nil, deleted: Bool = false
) -> MemberDiscount {
    MemberDiscount(gymId: "g", memberId: "m", kind: kind, value: value, split: split, fromMonth: from, toMonth: to,
                   deletedAt: deleted ? 1 : nil)
}

private let fee = MemberFee(cardio: 500, strength: 500, personal: 2000)

private func net(_ discounts: [MemberDiscount], first: String = "2026-09", last: String = "2026-09", of gross: MemberFee = fee) -> MemberFee {
    MemberDiscount.net(of: gross, discounts: discounts, firstMonth: first, lastMonth: last)
}

// MARK: overlaps

@Test func discountOverlapsOnlyCyclesInsideItsMonths() {
    let d = discount(.percent, 10, from: "2026-02", to: "2026-03")
    #expect(!d.overlaps(firstMonth: "2026-01", lastMonth: "2026-01"))
    #expect(d.overlaps(firstMonth: "2026-01", lastMonth: "2026-02"))
    #expect(d.overlaps(firstMonth: "2026-03", lastMonth: "2026-05"))
    #expect(!d.overlaps(firstMonth: "2026-04", lastMonth: "2026-06"))
}

@Test func openEndedDiscountRunsForeverFromItsStart() {
    let d = discount(.percent, 10, from: "2026-02")
    #expect(!d.overlaps(firstMonth: "2026-01", lastMonth: "2026-01"))
    #expect(d.overlaps(firstMonth: "2030-01", lastMonth: "2030-03"))
}

@Test func deletedDiscountNeverOverlaps() {
    #expect(!discount(.percent, 10, from: "2026-01", deleted: true).overlaps(firstMonth: "2026-01", lastMonth: "2026-12"))
}

@Test func discountThatEndsBeforeItStartsCoversNothing() {
    // The Dec-to-Nov record seen in the app: it must never discount a bill.
    let d = discount(.final, 1500, from: "2026-12", to: "2026-11")
    for month in ["2026-09", "2026-10", "2026-11", "2026-12", "2027-01"] {
        #expect(!d.overlaps(firstMonth: month, lastMonth: month))
    }
}

@Test func aDiscountStartingInTheMiddleOfAQuarterStillCoversThatCycle() {
    #expect(discount(.percent, 10, from: "2026-02").overlaps(firstMonth: "2026-01", lastMonth: "2026-03"))
}

// MARK: amounts

@Test func percentIsCappedAtTheCharge() {
    #expect(discount(.percent, 150, from: "2026-01").amountOff(1000) == 1000)
    #expect(discount(.percent, 100, from: "2026-01").amountOff(1000) == 1000)
    #expect(discount(.percent, 0, from: "2026-01").amountOff(1000) == 0)
    #expect(discount(.percent, -5, from: "2026-01").amountOff(1000) == 0)
}

@Test func amountIsCappedAtTheCharge() {
    #expect(discount(.amount, 5000, from: "2026-01").amountOff(1000) == 1000)
    #expect(discount(.amount, -5, from: "2026-01").amountOff(1000) == 0)
}

@Test func finalAmountTakesOffTheDifference() {
    #expect(discount(.final, 700, from: "2026-01").amountOff(1000) == 300)
    #expect(discount(.final, 0, from: "2026-01").amountOff(1000) == 1000)
    #expect(discount(.final, 1000, from: "2026-01").amountOff(1000) == 0)
    // A final amount above the fee never raises the bill.
    #expect(discount(.final, 5000, from: "2026-01").amountOff(1000) == 0)
}

// MARK: cut and net

@Test func unsplitDiscountSharesInProportionAndLosesNoMoney() {
    let odd = MemberFee(cardio: 333, strength: 333, personal: 334)
    for off in [1, 2, 7, 100, 999] {
        let cut = discount(.amount, off, from: "2026-01").cut(from: odd)
        #expect(cut.total == off)
        #expect(cut.cardio <= odd.cardio && cut.strength <= odd.strength && cut.personal <= odd.personal)
    }
}

@Test func splitAmountNeverGoesBelowZeroPerService() {
    let d = discount(.amount, 3000, split: MemberFee(cardio: 1000, strength: 1000, personal: 1000), from: "2026-01")
    #expect(d.cut(from: fee) == MemberFee(cardio: 500, strength: 500, personal: 1000))
}

@Test func splitFinalChargesExactlyThoseAmounts() {
    let d = discount(.final, 1500, split: MemberFee(cardio: 250, strength: 250, personal: 1000), from: "2026-09")
    #expect(net([d]) == MemberFee(cardio: 250, strength: 250, personal: 1000))
}

@Test func splitFinalAboveTheFeeLeavesThatServiceAlone() {
    let d = discount(.final, 900, split: MemberFee(cardio: 900, strength: 0, personal: 0), from: "2026-09")
    #expect(net([d]) == MemberFee(cardio: 500, strength: 0, personal: 0))
}

@Test func unsplitFinalChargesTheTotalAndSharesItByFee() {
    let result = net([discount(.final, 1500, from: "2026-09")])
    #expect(result.total == 1500)
    #expect(result.personal > result.cardio)
}

@Test func duplicateFinalAmountsChargeOnce() {
    let one = discount(.final, 1500, from: "2026-09")
    #expect(net([one, one]).total == 1500)
    #expect(net([one, discount(.final, 1500, from: "2026-09")]).total == 1500)
}

@Test func twoFinalAmountsChargeTheLower() {
    #expect(net([discount(.final, 2000, from: "2026-09"), discount(.final, 1200, from: "2026-09")]).total == 1200)
}

@Test func finalAmountOnlyLowersWhatOtherDiscountsLeft() {
    // 50% leaves 1500; a final of 2500 must not raise it, a final of 1000 lowers it.
    #expect(net([discount(.percent, 50, from: "2026-09"), discount(.final, 2500, from: "2026-09")]).total == 1500)
    #expect(net([discount(.percent, 50, from: "2026-09"), discount(.final, 1000, from: "2026-09")]).total == 1000)
}

@Test func percentAndAmountStackButNeverBelowZero() {
    #expect(net([discount(.percent, 50, from: "2026-09"), discount(.amount, 500, from: "2026-09")]).total == 1000)
    #expect(net([discount(.percent, 80, from: "2026-09"), discount(.amount, 5000, from: "2026-09")]) == MemberFee())
}

@Test func discountsOutsideTheCycleAreIgnored() {
    #expect(net([discount(.percent, 100, from: "2026-10")]) == fee)
    #expect(net([discount(.percent, 100, from: "2026-01", to: "2026-08")]) == fee)
}

@Test func nothingDiscountedWhenThereAreNoDiscounts() {
    #expect(net([]) == fee)
    #expect(net([], of: MemberFee()) == MemberFee())
}

// MARK: dates

@Test func monthBeforeWrapsTheYear() {
    #expect(MemberDiscount.month(before: "2026-01") == "2025-12")
    #expect(MemberDiscount.month(before: "2026-12") == "2026-11")
    #expect(MemberDiscount.month(before: "2026-03") == "2026-02")
}

// MARK: dues with discounts

private func member(joined: Double, cycle: BillingCycle = .monthly, fee: MemberFee = MemberFee(cardio: 1000)) -> Member {
    Member(id: "m", gymId: "g", name: "A", joinedOn: joined, billingCycle: cycle, fee: fee)
}

@Test func quarterlyCycleTakesADiscountThatStartsInItsSecondMonth() {
    let m = member(joined: utc(2026, 1), cycle: .quarterly, fee: MemberFee(cardio: 3000))
    let off = [discount(.percent, 10, from: "2026-02")]
    #expect(DuesCalculator.charged(member: m, history: [], discounts: off, now: utc(2026, 2)) == 2700)
}

@Test func discountThatStopsBeforeTheNextCycleLeavesItFullPrice() {
    let m = member(joined: utc(2026, 1))
    let off = [discount(.percent, 50, from: "2026-01", to: "2026-01")]
    #expect(DuesCalculator.charged(member: m, history: [], discounts: off, now: utc(2026, 3)) == 500 + 1000 + 1000)
}

@Test func discountAndAdjustmentCombine() {
    let m = member(joined: utc(2026, 1))
    let adjustment = MemberBillAdjustment(gymId: "g", memberId: "m", month: "2026-01", fee: MemberFee(cardio: 600), originalTotal: 1000, reason: "r")
    let off = [discount(.percent, 50, from: "2026-01")]
    #expect(DuesCalculator.charged(member: m, history: [], discounts: off, adjustments: [adjustment], now: utc(2026, 1)) == 300)
}

@Test func monthlyViewReportsTheFinalAmountDiscount() {
    let m = member(joined: utc(2026, 1), fee: MemberFee(cardio: 500, strength: 500, personal: 2000))
    let off = [discount(.final, 1500, from: "2026-01")]
    let months = DuesCalculator.monthly(member: m, history: [], discounts: off, payments: [], year: 2026, now: utc(2026, 1))
    #expect(months[0].charged == 1500 && months[0].discount == 1500)
}

// MARK: paid-bill lock

private func payment(_ amount: Int, month: String? = nil) -> Payment {
    Payment(gymId: "g", memberId: "m", amount: amount, forMonth: month)
}

@Test func changingADiscountOnAPaidCycleIsFlagged() {
    let m = member(joined: utc(2026, 1))
    let old = [discount(.percent, 10, from: "2026-01")]
    let new = [discount(.percent, 20, from: "2026-01")]
    #expect(DuesCalculator.changesPaidCycle(member: m, history: [], old: old, new: new, adjustments: [], payments: [payment(100, month: "2026-01")], now: utc(2026, 1)))
}

@Test func changingADiscountOnAnUnpaidCycleIsAllowed() {
    let m = member(joined: utc(2026, 1))
    let old = [discount(.percent, 10, from: "2026-01")]
    let new = [discount(.percent, 20, from: "2026-01")]
    #expect(!DuesCalculator.changesPaidCycle(member: m, history: [], old: old, new: new, adjustments: [], payments: [], now: utc(2026, 1)))
}

@Test func aDiscountForALaterCycleDoesNotTouchAPaidOne() {
    let m = member(joined: utc(2026, 1))
    let new = [discount(.percent, 50, from: "2026-02")]
    #expect(!DuesCalculator.changesPaidCycle(member: m, history: [], old: [], new: new, adjustments: [], payments: [payment(1000, month: "2026-01")], now: utc(2026, 2)))
}

@Test func deletedPaymentsDoNotLockACycle() {
    let m = member(joined: utc(2026, 1))
    var paid = payment(1000, month: "2026-01")
    paid.deletedAt = 1
    let new = [discount(.percent, 50, from: "2026-01")]
    #expect(!DuesCalculator.changesPaidCycle(member: m, history: [], old: [], new: new, adjustments: [], payments: [paid], now: utc(2026, 1)))
}

@Test func removingADiscountOnAPaidCycleIsFlagged() {
    let m = member(joined: utc(2026, 1))
    let old = [discount(.percent, 50, from: "2026-01")]
    #expect(DuesCalculator.changesPaidCycle(member: m, history: [], old: old, new: [], adjustments: [], payments: [payment(100, month: "2026-01")], now: utc(2026, 1)))
}

// MARK: plan history and plan changes

private func entry(_ month: String, cycle: BillingCycle, fee: MemberFee, created: Double, id: String? = nil) -> MemberPlanHistory {
    MemberPlanHistory(id: id ?? UUID().uuidString, gymId: "g", memberId: "m", month: month, billingCycle: cycle, fee: fee, createdAt: created)
}

@Test func theLatestRecordedEntryWinsWithinAMonth() {
    let first = entry("2026-03", cycle: .monthly, fee: MemberFee(cardio: 100), created: 1)
    let second = entry("2026-03", cycle: .quarterly, fee: MemberFee(cardio: 300), created: 2)
    #expect(MemberPlanHistory.entry(for: "2026-03", in: [first, second])?.fee.total == 300)
    #expect(MemberPlanHistory.entry(for: "2026-03", in: [second, first])?.fee.total == 300)
}

@Test func anEntryOnlyAppliesFromItsMonth() {
    let early = entry("2026-01", cycle: .monthly, fee: MemberFee(cardio: 100), created: 1)
    let late = entry("2026-06", cycle: .monthly, fee: MemberFee(cardio: 200), created: 2)
    #expect(MemberPlanHistory.entry(for: "2026-05", in: [early, late])?.fee.total == 100)
    #expect(MemberPlanHistory.entry(for: "2026-06", in: [early, late])?.fee.total == 200)
    #expect(MemberPlanHistory.entry(for: "2025-12", in: [early, late]) == nil)
}

@Test func monthlyToQuarterlyChangesTheCycleFromTheEntryMonth() {
    let m = member(joined: utc(2026, 1), fee: MemberFee(cardio: 100))
    let history = [
        entry("2026-01", cycle: .monthly, fee: MemberFee(cardio: 100), created: 1),
        entry("2026-03", cycle: .quarterly, fee: MemberFee(cardio: 300), created: 2)
    ]
    // Jan 100 + Feb 100 + Mar-May 300, nothing more until June.
    #expect(DuesCalculator.charged(member: m, history: history, now: utc(2026, 5)) == 500)
    #expect(DuesCalculator.charged(member: m, history: history, now: utc(2026, 6)) == 800)
}

@Test func yearlyToMonthlyKeepsThePrepaidYearBeforeBillingMonthly() {
    let m = member(joined: utc(2026, 1), cycle: .yearly, fee: MemberFee(cardio: 12000))
    let history = [
        entry("2026-01", cycle: .yearly, fee: MemberFee(cardio: 12000), created: 1),
        entry("2027-01", cycle: .monthly, fee: MemberFee(cardio: 1000), created: 2)
    ]
    #expect(DuesCalculator.charged(member: m, history: history, now: utc(2026, 12)) == 12000)
    #expect(DuesCalculator.charged(member: m, history: history, now: utc(2027, 2)) == 14000)
}

@Test func planChangeStartingNextCycleDoesNotTouchAPaidCycle() {
    let m = member(joined: utc(2026, 1), fee: MemberFee(cardio: 3000))
    let old = [entry("2026-01", cycle: .monthly, fee: MemberFee(cardio: 1000), created: 1)]
    let toQuarterlyNow = old + [entry("2026-03", cycle: .quarterly, fee: MemberFee(cardio: 3000), created: 2)]
    let toQuarterlyLater = old + [entry("2026-04", cycle: .quarterly, fee: MemberFee(cardio: 3000), created: 2)]
    let paid = [payment(1000, month: "2026-03")]
    #expect(DuesCalculator.planChangeTouchesPaidCycle(member: m, oldHistory: old, newHistory: toQuarterlyNow, discounts: [], adjustments: [], payments: paid, now: utc(2026, 3)))
    #expect(!DuesCalculator.planChangeTouchesPaidCycle(member: m, oldHistory: old, newHistory: toQuarterlyLater, discounts: [], adjustments: [], payments: paid, now: utc(2026, 3)))
}

@Test func endingADiscountWithAPlanChangeCanTouchAPaidCycle() {
    let m = member(joined: utc(2026, 1))
    let history = [entry("2026-01", cycle: .monthly, fee: MemberFee(cardio: 1000), created: 1)]
    let open = [discount(.percent, 50, from: "2026-01")]
    let ended = [discount(.percent, 50, from: "2026-01", to: "2026-01")]
    let paid = [payment(500, month: "2026-02")]
    #expect(DuesCalculator.planChangeTouchesPaidCycle(member: m, oldHistory: history, newHistory: history, discounts: open, newDiscounts: ended, adjustments: [], payments: paid, now: utc(2026, 2)))
}

// MARK: cycle choices

@Test func cycleChoicesListBegunCyclesThenTheNext() {
    let m = member(joined: utc(2026, 1), cycle: .quarterly, fee: MemberFee(cardio: 3000))
    let choices = DuesCalculator.cycleChoices(member: m, history: [], adjustments: [], now: utc(2026, 5))
    #expect(choices.map { $0.startMonth } == ["2026-01", "2026-04", "2026-07"])
    #expect(choices.map { $0.lastMonth } == ["2026-03", "2026-06", "2026-09"])
}

@Test func cycleChoicesForAMemberWhoJustJoinedIncludeTheNextCycle() {
    let m = member(joined: utc(2026, 5, 20))
    let choices = DuesCalculator.cycleChoices(member: m, history: [], adjustments: [], now: utc(2026, 5, 21))
    #expect(choices.map { $0.startMonth } == ["2026-05", "2026-06"])
}

@Test func cycleChoicesShowAdjustedFeesAndNeverDiscounts() {
    let m = member(joined: utc(2026, 1))
    let adjustment = MemberBillAdjustment(gymId: "g", memberId: "m", month: "2026-01", fee: MemberFee(cardio: 400), originalTotal: 1000, reason: "r")
    let choices = DuesCalculator.cycleChoices(member: m, history: [], adjustments: [adjustment], now: utc(2026, 1))
    #expect(choices.first?.fee.total == 400)
    #expect(choices.last?.fee.total == 1000)
}

@Test func cycleStartFollowsTheJoiningDayAndClampsShortMonths() {
    let joined = utc(2026, 1, 31)
    let feb = DuesCalculator.cycleStartDate(month: "2026-02", joinedOn: joined)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    #expect(calendar.component(.day, from: Date(timeIntervalSince1970: feb)) == 28)
    let mar = DuesCalculator.cycleStartDate(month: "2026-03", joinedOn: joined)
    #expect(calendar.component(.day, from: Date(timeIntervalSince1970: mar)) == 31)
}

@Test func choicesCarryTheStartDateOfEachCycle() {
    let m = member(joined: utc(2026, 1, 15))
    let choices = DuesCalculator.cycleChoices(member: m, history: [], adjustments: [], now: utc(2026, 2, 20))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    #expect(choices.allSatisfy { calendar.component(.day, from: Date(timeIntervalSince1970: $0.startDate)) == 15 })
}

// MARK: Start choices skip paid bills

/// Joined 1 Jul, monthly at 1000, August paid, now December.
private func julyMemberWithAugustPaid() -> (Member, [Payment]) {
    let m = member(joined: utc(2026, 7, 1))
    let august = Payment(gymId: "g", memberId: m.id, amount: 1000, forMonth: "2026-08")
    return (m, [august])
}

@Test func monthlyStartsSkipThePaidMonthButKeepJuly() {
    let (m, payments) = julyMemberWithAugustPaid()
    let choices = DuesCalculator.startChoices(member: m, history: [], discounts: [], adjustments: [], payments: payments, cycleMonths: 1, now: utc(2026, 12))
    #expect(choices.map { $0.startMonth } == ["2026-07", "2026-09", "2026-10", "2026-11", "2026-12", "2027-01"])
}

@Test func longerPlansDropStartsThatWouldRunOverThePaidMonth() {
    let (m, payments) = julyMemberWithAugustPaid()
    let quarterly = DuesCalculator.startChoices(member: m, history: [], discounts: [], adjustments: [], payments: payments, cycleMonths: 3, now: utc(2026, 12))
    // July (July to September) would run over the paid August, so a quarterly plan can't start there.
    #expect(quarterly.map { $0.startMonth } == ["2026-09", "2026-10", "2026-11", "2026-12", "2027-01"])
}

@Test func nothingPaidMeansEveryCycleIsOffered() {
    let m = member(joined: utc(2026, 7, 1))
    let all = DuesCalculator.cycleChoices(member: m, history: [], adjustments: [], now: utc(2026, 12))
    let choices = DuesCalculator.startChoices(member: m, history: [], discounts: [], adjustments: [], payments: [], cycleMonths: 3, now: utc(2026, 12))
    #expect(choices.map { $0.startMonth } == all.map { $0.startMonth })
}

@Test func cycleChoicesMarkPaidBills() {
    let (m, payments) = julyMemberWithAugustPaid()
    let choices = DuesCalculator.cycleChoices(member: m, history: [], adjustments: [], payments: payments, now: utc(2026, 12))
    #expect(choices.filter { $0.isPaid }.map { $0.startMonth } == ["2026-08"])
}

// MARK: Plan timeline

private func entry(_ month: String, _ cycle: BillingCycle, _ cardio: Int, name: String = "Plan") -> MemberPlanHistory {
    MemberPlanHistory(gymId: "g", memberId: "m", month: month, planName: name, billingCycle: cycle, fee: MemberFee(cardio: cardio))
}

@Test func timelineListsEveryCycleAndFlagsOnesBeforeTheFirstPlanEntry() {
    let m = member(joined: utc(2026, 7, 1))
    let rows = DuesCalculator.timeline(member: m, history: [entry("2026-08", .monthly, 1000)], discounts: [], adjustments: [], payments: [], now: utc(2026, 12))
    #expect(rows.map { $0.startMonth } == ["2026-07", "2026-08", "2026-09", "2026-10", "2026-11", "2026-12", "2027-01"])
    #expect(rows.map { $0.hasPlan } == [false, true, true, true, true, true, true])
    #expect(rows.last?.isUpcoming == true)
}

@Test func timelineShowsAMonthlyJulyThenAQuarterlyFromAugust() {
    let m = member(joined: utc(2026, 7, 1))
    let history = [entry("2026-07", .monthly, 1000, name: "Monthly"), entry("2026-08", .quarterly, 2700, name: "Quarterly")]
    let rows = DuesCalculator.timeline(member: m, history: history, discounts: [], adjustments: [], payments: [], now: utc(2026, 12))
    #expect(rows.map { $0.startMonth } == ["2026-07", "2026-08", "2026-11", "2027-02"])
    #expect(rows.map { $0.months } == [1, 3, 3, 3])
    #expect(rows.map { $0.planName } == ["Monthly", "Quarterly", "Quarterly", "Quarterly"])
    #expect(rows.map { $0.charged } == [1000, 2700, 2700, 2700])
}

@Test func timelineShowsOffersAndPaidStatusPerCycle() {
    let m = member(joined: utc(2026, 7, 1))
    let history = [entry("2026-07", .monthly, 1000)]
    let offer = discount(.percent, 50, from: "2026-09", to: "2026-09")
    let paid = Payment(gymId: "g", memberId: m.id, amount: 1000, forMonth: "2026-07")
    let rows = DuesCalculator.timeline(member: m, history: history, discounts: [offer], adjustments: [], payments: [paid], now: utc(2026, 10))
    #expect(rows[0].status == .paid)
    #expect(rows[0].isLocked)
    #expect(rows[2].discount == 500 && rows[2].charged == 500 && rows[2].gross == 1000)
    #expect(rows[1].isLocked == false)
}

@Test func timelineRowsCarryTheOffersThatCoverThem() {
    let m = member(joined: utc(2026, 7, 1))
    let history = [entry("2026-07", .monthly, 1000)]
    let run = discount(.percent, 10, from: "2026-08", to: "2026-09")
    let gone = discount(.percent, 20, from: "2026-08", deleted: true)
    let rows = DuesCalculator.timeline(member: m, history: history, discounts: [run, gone], adjustments: [], payments: [], now: utc(2026, 10))
    #expect(rows.map { $0.offers.count } == [0, 1, 1, 0, 0])
    #expect(rows[1].offers.first?.id == run.id)
}

private func pausedEntry(_ month: String) -> MemberPlanHistory {
    MemberPlanHistory(gymId: "g", memberId: "m", month: month, billingCycle: .monthly, fee: MemberFee(), isPaused: true)
}

@Test func aPausedStretchChargesNothingAndResumesOnTheChosenMonth() {
    let m = member(joined: utc(2026, 7, 1))
    let history = [entry("2026-07", .monthly, 1000), pausedEntry("2026-08"), entry("2026-10", .quarterly, 3000)]
    let rows = DuesCalculator.timeline(member: m, history: history, discounts: [], adjustments: [], payments: [], now: utc(2026, 11))
    #expect(rows.map { $0.startMonth } == ["2026-07", "2026-08", "2026-09", "2026-10", "2027-01"])
    #expect(rows.map { $0.isPaused } == [false, true, true, false, false])
    #expect(rows.map { $0.charged } == [1000, 0, 0, 3000, 3000])
    #expect(DuesCalculator.charged(member: m, history: history, now: utc(2026, 11)) == 4000)
}

@Test func pausedCyclesAreNeverPendingAndTakeNoPayment() {
    let m = member(joined: utc(2026, 7, 1))
    let history = [entry("2026-07", .monthly, 1000), pausedEntry("2026-08")]
    let pending = DuesCalculator.pending(member: m, history: history, payments: [payment(1000)], now: utc(2026, 9))
    #expect(pending.isEmpty)
    let rows = DuesCalculator.timeline(member: m, history: history, discounts: [], adjustments: [], payments: [payment(1000)], now: utc(2026, 9))
    #expect(rows[1].isLocked == false)
}

@Test func aPausedEntryNamesItselfPausedAndOldEntriesDecodeAsNotPaused() throws {
    #expect(pausedEntry("2026-08").title == "Paused")
    let old = #"{"id":"a","gymId":"g","memberId":"m","month":"2026-08","billingCycle":"monthly","fee":{"cardio":1,"strength":0,"personal":0},"createdAt":1}"#
    let decoded = try JSONDecoder().decode(MemberPlanHistory.self, from: Data(old.utf8))
    #expect(decoded.isPaused == false)
}

@Test func cyclesClubByPlanAndOffersOrPaymentsDoNotSplitThem() {
    let m = member(joined: utc(2026, 7, 1))
    let history = [entry("2026-07", .monthly, 1000), pausedEntry("2026-11")]
    let off = discount(.percent, 50, from: "2026-09", to: "2026-10")
    let rows = DuesCalculator.timeline(member: m, history: history, discounts: [off], adjustments: [], payments: [payment(1000, month: "2026-07")], now: utc(2026, 12))
    let groups = PlanTimelineGroup.group(rows)
    // Jul to Oct stay one monthly card despite the payment and the offer; Nov, Dec and the upcoming cycle are one pause.
    #expect(groups.map { $0.cycles } == [4, 3])
    #expect(groups[0].totalCharged == 3000)
    #expect(groups[0].offers.count == 1)
    #expect(groups[0].firstOpen?.startMonth == "2026-08")
}

@Test func identicalUnpaidCyclesClubIntoOneCard() {
    let m = member(joined: utc(2026, 7, 1))
    let rows = DuesCalculator.timeline(member: m, history: [entry("2026-07", .monthly, 1000)], discounts: [], adjustments: [], payments: [], now: utc(2026, 9))
    #expect(PlanTimelineGroup.group(rows).map { $0.cycles } == [4])
    #expect(PlanTimelineGroup.group(rows)[0].totalCharged == 3000)
}

@Test func monthlyThenQuarterlyThenMonthlyAreThreeCards() {
    let m = member(joined: utc(2026, 7, 1))
    let history = [entry("2026-07", .monthly, 1000), entry("2026-08", .quarterly, 3000), entry("2027-02", .monthly, 1000)]
    let rows = DuesCalculator.timeline(member: m, history: history, discounts: [], adjustments: [], payments: [], now: utc(2026, 12))
    let groups = PlanTimelineGroup.group(rows)
    #expect(groups.map { $0.cycles } == [1, 2, 1])
    #expect(groups[1].first.startMonth == "2026-08" && groups[1].last.lastMonth == "2027-01")
}

@Test func timelineRowsCarryTheirFirstAndLastDay() {
    let m = member(joined: utc(2026, 7, 15))
    let rows = DuesCalculator.timeline(member: m, history: [entry("2026-07", .quarterly, 3000)], discounts: [], adjustments: [], payments: [], now: utc(2026, 8, 20))
    #expect(rows[0].startDate == utc(2026, 7, 15))
    #expect(rows[0].endDate == utc(2026, 10, 15) - 86_400)
    #expect(rows[1].startDate == utc(2026, 10, 15))
}

@Test func theNextCycleShowsOnlyWhenItsPlanChanges() {
    let m = member(joined: utc(2026, 7, 1))
    let same = DuesCalculator.timeline(member: m, history: [entry("2026-07", .monthly, 1000)], discounts: [], adjustments: [], payments: [], now: utc(2026, 9))
    #expect(PlanTimelineGroup.displayed(same).map { $0.cycles } == [3])
    #expect(PlanTimelineGroup.displayed(same)[0].last.startMonth == "2026-09")

    let history = [entry("2026-07", .monthly, 1000), entry("2026-10", .quarterly, 3000)]
    let changing = DuesCalculator.timeline(member: m, history: history, discounts: [], adjustments: [], payments: [], now: utc(2026, 9))
    #expect(PlanTimelineGroup.displayed(changing).map { $0.cycles } == [3, 1])
}

@Test func customPeriodMovesTheBillingDayToTheFirst() {
    // Joined on the 16th, July cycle paid; a custom period fills 16 Aug to 31 Aug, then cycles start on the 1st.
    let m = member(joined: utc(2026, 7, 16))
    let end = utc(2026, 8, 31)
    let custom = MemberPlanHistory(gymId: "g", memberId: "m", month: "2026-08", billingCycle: .monthly, fee: MemberFee(cardio: 500), customEnd: end)
    let resume = MemberPlanHistory(gymId: "g", memberId: "m", month: "2026-09", billingCycle: .monthly, fee: MemberFee(cardio: 1000))
    let base = MemberPlanHistory(gymId: "g", memberId: "m", month: "2026-07", billingCycle: .monthly, fee: MemberFee(cardio: 1000))
    let rows = DuesCalculator.timeline(member: m, history: [base, custom, resume], discounts: [], adjustments: [], payments: [], now: utc(2026, 9, 20))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    func day(_ epoch: Double) -> Int { calendar.component(.day, from: Date(timeIntervalSince1970: epoch)) }
    #expect(rows.map { $0.startMonth } == ["2026-07", "2026-08", "2026-09", "2026-10"])
    #expect(day(rows[1].startDate) == 16 && day(rows[1].endDate) == 31)
    #expect(rows[1].gross == 500)
    #expect(day(rows[2].startDate) == 1)
    #expect(day(rows[3].startDate) == 1)
}
