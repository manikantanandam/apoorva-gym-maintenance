import Testing
import Foundation
import GymModels
import GymStorage
@testable import GymRepository

// MARK: Fixture

private struct Fixture {
    let members: MemberRepository
    let payments: PaymentRepository
    let history: MemberPlanHistoryLocalStorage
    let discounts: MemberDiscountLocalStorage

    init() throws {
        let database = try GymDatabase(filepath: ":memory:")
        let paymentStorage = PaymentLocalStorage(database: database)
        let discountStorage = MemberDiscountLocalStorage(database: database)
        let adjustmentStorage = MemberBillAdjustmentLocalStorage(database: database)
        let memberStorage = MemberLocalStorage(database: database)
        history = MemberPlanHistoryLocalStorage(database: database)
        discounts = discountStorage
        members = MemberRepository(
            storage: memberStorage,
            planStorage: MembershipPlanLocalStorage(database: database),
            historyStorage: history,
            gymId: "g",
            paymentStorage: paymentStorage,
            discountStorage: discountStorage,
            adjustmentStorage: adjustmentStorage
        )
        payments = PaymentRepository(
            storage: paymentStorage,
            memberStorage: memberStorage,
            historyStorage: history,
            discountStorage: discountStorage,
            adjustmentStorage: adjustmentStorage,
            gymId: "g"
        )
    }

    /// A member who joined `monthsAgo` months before this month, on the 1st, so every cycle up to now has begun.
    func member(monthsAgo: Int = 5, cycle: BillingCycle = .monthly, fee: MemberFee = MemberFee(cardio: 500, strength: 500, personal: 2000)) async throws -> Member {
        try await members.addMember(NewMember(name: "A", joinedOn: Self.firstOfMonth(offset: -monthsAgo), billingCycle: cycle, fee: fee))
    }

    static func firstOfMonth(offset: Int) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let now = calendar.dateComponents([.year, .month], from: Date())
        let index = (now.year ?? 2026) * 12 + ((now.month ?? 1) - 1) + offset
        return calendar.date(from: DateComponents(year: index / 12, month: index % 12 + 1, day: 1))?.timeIntervalSince1970 ?? 0
    }

    /// "yyyy-MM" for this month shifted by `offset` months.
    static func month(_ offset: Int) -> String { MemberPlanHistory.monthKey(for: firstOfMonth(offset: offset)) }
}

private func percent(_ value: Int, from: String, to: String? = nil) -> NewDiscount {
    NewDiscount(kind: .percent, value: value, fromMonth: from, toMonth: to)
}

private func allDiscounts(_ fixture: Fixture, _ memberId: String) async throws -> [MemberDiscount] {
    try await fixture.discounts.getDiscounts(memberId: memberId)
}

// MARK: Validation

@Test func discountValuesAreValidatedPerKind() async throws {
    let f = try Fixture()
    let m = try await f.member()
    let from = Fixture.month(-2)
    for bad in [NewDiscount(kind: .percent, value: 0, fromMonth: from), NewDiscount(kind: .percent, value: 101, fromMonth: from),
                NewDiscount(kind: .percent, value: -1, fromMonth: from), NewDiscount(kind: .amount, value: 0, fromMonth: from),
                NewDiscount(kind: .final, value: -1, fromMonth: from)] {
        await #expect(throws: PaymentError.invalidDiscount) { try await f.payments.addDiscount(memberId: m.id, bad) }
    }
    _ = try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .final, value: 0, fromMonth: from))
    _ = try await f.payments.addDiscount(memberId: m.id, percent(100, from: from))
}

@Test func splitMustMatchTheValueAndSuitTheKind() async throws {
    let f = try Fixture()
    let m = try await f.member()
    let from = Fixture.month(-1)
    let split = MemberFee(cardio: 100, strength: 100, personal: 100)
    await #expect(throws: PaymentError.invalidDiscount) {
        try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .amount, value: 250, split: split, fromMonth: from))
    }
    await #expect(throws: PaymentError.invalidDiscount) {
        try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .percent, value: 30, split: split, fromMonth: from))
    }
    await #expect(throws: PaymentError.invalidDiscount) {
        try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .amount, value: 100, split: MemberFee(cardio: 200, strength: -100), fromMonth: from))
    }
    let saved = try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .amount, value: 300, split: split, fromMonth: from))
    #expect(saved.split == split)
}

@Test func aDiscountCannotEndBeforeItStarts() async throws {
    let f = try Fixture()
    let m = try await f.member()
    // The Dec-to-Nov record from the app.
    await #expect(throws: PaymentError.endBeforeStart) {
        try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(0), to: Fixture.month(-1)))
    }
    let saved = try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(-3)))
    await #expect(throws: PaymentError.endBeforeStart) {
        try await f.payments.updateDiscount(id: saved.id, percent(10, from: Fixture.month(0), to: Fixture.month(-1)))
    }
    await #expect(throws: PaymentError.endBeforeStart) {
        try await f.payments.endDiscount(id: saved.id, lastMonth: Fixture.month(-4))
    }
    #expect(try await allDiscounts(f, m.id).allSatisfy { $0.toMonth == nil || ($0.toMonth ?? "") >= $0.fromMonth })
}

@Test func discountForAnUnknownMemberOrDiscountFails() async throws {
    let f = try Fixture()
    await #expect(throws: PaymentError.memberNotFound) { try await f.payments.addDiscount(memberId: "nope", percent(10, from: Fixture.month(0))) }
    await #expect(throws: PaymentError.discountNotFound) { try await f.payments.updateDiscount(id: "nope", percent(10, from: Fixture.month(0))) }
    await #expect(throws: PaymentError.discountNotFound) { try await f.payments.removeDiscount(id: "nope") }
    await #expect(throws: PaymentError.discountNotFound) { try await f.payments.endDiscount(id: "nope", lastMonth: Fixture.month(0)) }
}

// MARK: Effect on dues

@Test func aDiscountLowersTheDuesAndRemovingItRestoresThem() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 2) // three monthly bills of 3000
    #expect(try await f.payments.dues(memberId: m.id).charged == 9000)
    let d = try await f.payments.addDiscount(memberId: m.id, percent(50, from: Fixture.month(-1)))
    #expect(try await f.payments.dues(memberId: m.id).charged == 3000 + 1500 + 1500)
    try await f.payments.removeDiscount(id: d.id)
    #expect(try await f.payments.dues(memberId: m.id).charged == 9000)
}

@Test func finalAmountDiscountChargesExactlyThatPerBill() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 2)
    _ = try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .final, value: 1500, split: MemberFee(cardio: 250, strength: 250, personal: 1000), fromMonth: Fixture.month(-2)))
    #expect(try await f.payments.dues(memberId: m.id).charged == 4500)
}

@Test func editingADiscountKeepsItsIdentityAndHistoryOfItsStart() async throws {
    let f = try Fixture()
    let m = try await f.member()
    let d = try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(-2)))
    let updated = try await f.payments.updateDiscount(id: d.id, NewDiscount(kind: .amount, value: 200, fromMonth: Fixture.month(-2), toMonth: Fixture.month(-1), note: "  loyalty "))
    #expect(updated.id == d.id && updated.kind == .amount && updated.value == 200)
    #expect(updated.toMonth == Fixture.month(-1) && updated.note == "loyalty")
    #expect(try await allDiscounts(f, m.id).count == 1)
}

@Test func theCyclePickerListsBegunCyclesAndTheNextOne() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 3)
    let choices = try await f.payments.cycleChoices(memberId: m.id)
    #expect(choices.map { $0.startMonth } == [-3, -2, -1, 0, 1].map { Fixture.month($0) })
}

// MARK: Paid-bill lock

@Test func aPaidBillKeepsItsDiscountUntilThePaymentIsDeleted() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 1)
    let payment = try await f.payments.addPayment(memberId: m.id, NewPayment(amount: 500, forMonth: Fixture.month(0)))
    await #expect(throws: PaymentError.billPaid) { try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(0))) }
    // A discount for a cycle with no payments is fine.
    let earlier = try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(-1), to: Fixture.month(-1)))
    try await f.payments.deletePayment(id: payment.id)
    _ = try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(0)))
    #expect(try await allDiscounts(f, m.id).count == 2)
    _ = earlier
}

@Test func paidBillsBlockEditEndAndRemove() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 1)
    let d = try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(-1)))
    try await f.payments.addPayment(memberId: m.id, NewPayment(amount: 100, forMonth: Fixture.month(-1)))
    await #expect(throws: PaymentError.billPaid) { try await f.payments.updateDiscount(id: d.id, percent(20, from: Fixture.month(-1))) }
    await #expect(throws: PaymentError.billPaid) { try await f.payments.removeDiscount(id: d.id) }
    // Ending it after the paid bill leaves that bill as it was, so it is allowed.
    try await f.payments.endDiscount(id: d.id, lastMonth: Fixture.month(-1))
    #expect(try await allDiscounts(f, m.id).first?.toMonth == Fixture.month(-1))
    // Undoing the end would change the later, unpaid bill only, so it is allowed too.
    _ = try await f.payments.updateDiscount(id: d.id, percent(10, from: Fixture.month(-1)))
    #expect(try await allDiscounts(f, m.id).first?.toMonth == nil)
}

// MARK: Plan changes

private func change(_ member: Member, cycle: BillingCycle, fee: MemberFee, effective: String? = nil, reason: String? = nil) -> NewMember {
    NewMember(name: member.name, joinedOn: member.joinedOn, billingCycle: cycle, fee: fee, effectiveMonth: effective, changeReason: reason, changedBy: "owner@gym.com")
}

@Test func aPlanChangeEndsRunningDiscountsTheMonthBeforeItStarts() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 3)
    let d = try await f.payments.addDiscount(memberId: m.id, percent(20, from: Fixture.month(-3)))
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 900), effective: Fixture.month(1)))
    let after = try await allDiscounts(f, m.id)
    #expect(after.first { $0.id == d.id }?.toMonth == Fixture.month(0))
    #expect(after.allSatisfy { $0.toMonth == nil || ($0.toMonth ?? "") >= $0.fromMonth })
}

@Test func aPlanChangeRemovesDiscountsThatStartOnOrAfterIt() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 3)
    _ = try await f.payments.addDiscount(memberId: m.id, percent(20, from: Fixture.month(0)))
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 900), effective: Fixture.month(0)))
    #expect(try await allDiscounts(f, m.id).isEmpty)
}

@Test func discountsThatAlreadyEndedBeforeAPlanChangeAreLeftAlone() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 4)
    let d = try await f.payments.addDiscount(memberId: m.id, percent(20, from: Fixture.month(-4), to: Fixture.month(-3)))
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 900), effective: Fixture.month(1)))
    let after = try await allDiscounts(f, m.id)
    #expect(after.count == 1 && after.first?.id == d.id && after.first?.toMonth == Fixture.month(-3))
}

@Test func planChangeThenANewDiscountForTheNewPlanKeepsTheOldOne() async throws {
    // The reported case: discount Sep-Nov, plan changed for December, new discount for December.
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 3)
    let old = try await f.payments.addDiscount(memberId: m.id, percent(50, from: Fixture.month(-3)))
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 1000), effective: Fixture.month(0)))
    let new = try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(0)))
    let all = try await allDiscounts(f, m.id)
    #expect(all.count == 2)
    #expect(all.first { $0.id == old.id }?.toMonth == Fixture.month(-1))
    #expect(all.first { $0.id == new.id }?.toMonth == nil)
    // Months before the change keep 50% off 3000; this month is 10% off the new 1000.
    #expect(try await f.payments.dues(memberId: m.id).charged == 1500 * 3 + 900)
}

@Test func planChangesAreAppendedNotOverwritten() async throws {
    let f = try Fixture()
    let m = try await f.member()
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 900), effective: Fixture.month(1), reason: "  Raise  "))
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .quarterly, fee: MemberFee(cardio: 2000), effective: Fixture.month(1)))
    let entries = try await f.members.planHistory(memberId: m.id)
    #expect(entries.count == 3)
    #expect(entries.filter { $0.month == Fixture.month(1) }.count == 2)
    #expect(entries.contains { $0.reason == "Raise" && $0.changedBy == "owner@gym.com" })
    // The later change is the one in force.
    #expect(MemberPlanHistory.entry(for: Fixture.month(1), in: entries)?.billingCycle == .quarterly)
}

@Test func theEffectiveMonthMustStartABillingCycle() async throws {
    let f = try Fixture()
    let m = try await f.member(cycle: .quarterly, fee: MemberFee(cardio: 3000))
    // monthsAgo 5: cycles start at months -5 and -2, next at +1. Month -4 is inside a cycle.
    await #expect(throws: MemberError.invalidEffectiveMonth) {
        try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 1000), effective: Fixture.month(-4)))
    }
    await #expect(throws: MemberError.invalidEffectiveMonth) {
        try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 1000), effective: Fixture.month(5)))
    }
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 1000), effective: Fixture.month(1)))
}

@Test func aPlanChangeCannotRebillACycleThatHasPayments() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 2)
    try await f.payments.addPayment(memberId: m.id, NewPayment(amount: 100, forMonth: Fixture.month(0)))
    await #expect(throws: MemberError.billPaid) {
        try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 100), effective: Fixture.month(0)))
    }
    // Starting from the next cycle is fine, and the failed attempt left nothing behind.
    #expect(try await f.members.planHistory(memberId: m.id).count == 1)
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 100), effective: Fixture.month(1)))
    #expect(try await f.members.planHistory(memberId: m.id).count == 2)
}

@Test func aPlanChangeThatWouldEndADiscountOnAPaidBillIsRefused() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 2)
    _ = try await f.payments.addDiscount(memberId: m.id, percent(50, from: Fixture.month(-2)))
    try await f.payments.addPayment(memberId: m.id, NewPayment(amount: 100, forMonth: Fixture.month(0)))
    await #expect(throws: MemberError.billPaid) {
        try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 3000), effective: Fixture.month(0)))
    }
    #expect(try await allDiscounts(f, m.id).first?.toMonth == nil)
}

@Test func editingOnlyTheNameIsNotAPlanChange() async throws {
    let f = try Fixture()
    let m = try await f.member()
    _ = try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(-1)))
    var renamed = NewMember(name: "Renamed", joinedOn: m.joinedOn, billingCycle: m.billingCycle, fee: m.fee)
    renamed.changedBy = "owner@gym.com"
    _ = try await f.members.updateMember(id: m.id, renamed)
    #expect(try await f.members.planHistory(memberId: m.id).count == 1)
    #expect(try await allDiscounts(f, m.id).first?.toMonth == nil)
}

@Test func monthlyToYearlyAndBackBillsEachCycleOnceAtItsOwnPrice() async throws {
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 0, fee: MemberFee(cardio: 1000))
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .yearly, fee: MemberFee(cardio: 10000), effective: Fixture.month(1)))
    // This month 1000, then a yearly bill from next month that is not charged until it begins.
    #expect(try await f.payments.dues(memberId: m.id).charged == 1000)
    _ = try await f.members.updateMember(id: m.id, change(m, cycle: .monthly, fee: MemberFee(cardio: 1000), effective: Fixture.month(1)))
    #expect(try await f.payments.dues(memberId: m.id).charged == 1000)
}

// MARK: Property-style sequence

/// Small deterministic generator so a failure can be replayed.
private struct Lcg {
    var state: UInt64
    mutating func next(_ bound: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 33) % UInt64(bound))
    }
}

@Test func randomDiscountAndPlanChangeSequencesNeverCorruptDiscounts() async throws {
    for seed in 1...12 {
        var rng = Lcg(state: UInt64(seed))
        let f = try Fixture()
        let m = try await f.member(monthsAgo: 4)
        var ids: [String] = []
        var log: [String] = []
        for _ in 0..<25 {
            let from = Fixture.month(rng.next(7) - 5)
            let to: String? = rng.next(2) == 0 ? nil : Fixture.month(rng.next(7) - 5)
            let kinds: [DiscountKind] = [.percent, .amount, .final]
            let kind = kinds[rng.next(3)]
            let details = NewDiscount(kind: kind, value: kind == .percent ? rng.next(100) + 1 : rng.next(3000) + (kind == .amount ? 1 : 0), fromMonth: from, toMonth: to)
            do {
                let op = rng.next(6)
                log.append("op\(op) \(kind) \(from)...\(to ?? "-")")
                switch op {
                case 0, 1:
                    ids.append(try await f.payments.addDiscount(memberId: m.id, details).id)
                case 2:
                    if let id = ids.randomElementDeterministic(&rng) { _ = try await f.payments.updateDiscount(id: id, details) }
                case 3:
                    if let id = ids.randomElementDeterministic(&rng) { try await f.payments.endDiscount(id: id, lastMonth: from) }
                case 4:
                    if let id = ids.randomElementDeterministic(&rng) { try await f.payments.removeDiscount(id: id) }
                default:
                    let cycles: [BillingCycle] = [.monthly, .quarterly, .yearly]
                    let choices = try await f.payments.cycleChoices(memberId: m.id)
                    let effective = choices[rng.next(choices.count)].startMonth
                    log.append("plan effective \(effective)")
                    _ = try await f.members.updateMember(id: m.id, change(m, cycle: cycles[rng.next(3)], fee: MemberFee(cardio: (rng.next(9) + 1) * 500), effective: effective))
                }
            } catch is PaymentError {
            } catch is MemberError {
            }
            let stored = try await allDiscounts(f, m.id)
            for discount in stored {
                #expect(discount.toMonth == nil || (discount.toMonth ?? "") >= discount.fromMonth, "seed \(seed): \(discount.fromMonth) to \(discount.toMonth ?? "-") after \(log.suffix(3))")
            }
            let dues = try await f.payments.dues(memberId: m.id)
            #expect(dues.charged >= 0, "seed \(seed)")
        }
    }
}

private extension Array where Element == String {
    func randomElementDeterministic(_ rng: inout Lcg) -> String? { isEmpty ? nil : self[rng.next(count)] }
}

@Test func aDiscountEndedByAPlanChangeCanBeReopenedWithoutKeepingTheOldEnd() async throws {
    // The reported bug: an ended discount edited to run on kept its old end month.
    let f = try Fixture()
    let m = try await f.member(monthsAgo: 3)
    let d = try await f.payments.addDiscount(memberId: m.id, percent(10, from: Fixture.month(-3), to: Fixture.month(-2)))
    let reopened = try await f.payments.updateDiscount(id: d.id, percent(10, from: Fixture.month(-3)))
    #expect(reopened.toMonth == nil)
    #expect(try await allDiscounts(f, m.id).first?.toMonth == nil)
}

@Test func clearingTheNoteOfADiscountSticks() async throws {
    let f = try Fixture()
    let m = try await f.member()
    let d = try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .percent, value: 10, fromMonth: Fixture.month(-1), note: "loyal"))
    _ = try await f.payments.updateDiscount(id: d.id, NewDiscount(kind: .percent, value: 10, fromMonth: Fixture.month(-1), note: "  "))
    #expect(try await allDiscounts(f, m.id).first?.note == nil)
}

@Test func clearingAMembersNotesSticks() async throws {
    let f = try Fixture()
    let m = try await f.members.addMember(NewMember(name: "A", notes: "bring towel"))
    _ = try await f.members.updateMember(id: m.id, NewMember(name: "A", notes: "", joinedOn: m.joinedOn))
    #expect(try await f.members.members().first?.notes == nil)
}

// MARK: Split survives a reload, which is what the Edit form reads

@Test func aFinalAmountSplitIsReadBackExactlyAsEntered() async throws {
    let f = try Fixture()
    let m = try await f.member()
    let split = MemberFee(cardio: 250, strength: 0, personal: 1000)
    _ = try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .final, value: 1250, split: split, fromMonth: Fixture.month(-2)))
    let loaded = try await f.payments.discounts(memberId: m.id)
    #expect(loaded.count == 1 && loaded[0].split == split && loaded[0].value == 1250 && loaded[0].kind == .final)
}

@Test func editingADiscountKeepsTheSplitWhenResubmittedAndCanChangeIt() async throws {
    let f = try Fixture()
    let m = try await f.member()
    let split = MemberFee(cardio: 100, strength: 200, personal: 300)
    let d = try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .final, value: 600, split: split, fromMonth: Fixture.month(-2)))
    let again = try await f.payments.updateDiscount(id: d.id, NewDiscount(kind: .final, value: 600, split: split, fromMonth: Fixture.month(-2), note: "x"))
    #expect(again.split == split)
    let changed = MemberFee(cardio: 50, strength: 50, personal: 400)
    _ = try await f.payments.updateDiscount(id: d.id, NewDiscount(kind: .final, value: 500, split: changed, fromMonth: Fixture.month(-2)))
    #expect(try await f.payments.discounts(memberId: m.id).first?.split == changed)
}

@Test func switchingAnEditedDiscountToNoSplitClearsTheStoredSplit() async throws {
    let f = try Fixture()
    let m = try await f.member()
    let d = try await f.payments.addDiscount(memberId: m.id, NewDiscount(kind: .final, value: 600, split: MemberFee(cardio: 100, strength: 200, personal: 300), fromMonth: Fixture.month(-2)))
    _ = try await f.payments.updateDiscount(id: d.id, NewDiscount(kind: .final, value: 900, fromMonth: Fixture.month(-2)))
    let loaded = try await f.payments.discounts(memberId: m.id)
    #expect(loaded.first?.split == nil && loaded.first?.value == 900)
}
