import Testing
import GymModels
@testable import GymStorage

private func database() throws -> GymDatabase { try GymDatabase(filepath: ":memory:") }

// MARK: Discounts

@Test func discountRoundTripsKindValueSplitAndMonths() async throws {
    let storage = MemberDiscountLocalStorage(database: try database())
    let split = MemberFee(cardio: 250, strength: 250, personal: 1000)
    let saved = MemberDiscount(gymId: "g", memberId: "m", kind: .final, value: 1500, split: split, fromMonth: "2026-09", toMonth: "2026-11", note: "loyal")
    try await storage.saveDiscount(saved)

    let loaded = try await storage.getDiscount(id: saved.id)
    #expect(loaded?.kind == .final && loaded?.value == 1500 && loaded?.split == split)
    #expect(loaded?.fromMonth == "2026-09" && loaded?.toMonth == "2026-11" && loaded?.note == "loyal")
}

@Test func discountWithoutASplitComesBackWithoutOne() async throws {
    let storage = MemberDiscountLocalStorage(database: try database())
    let saved = MemberDiscount(gymId: "g", memberId: "m", kind: .percent, value: 10, fromMonth: "2026-01")
    try await storage.saveDiscount(saved)
    #expect(try await storage.getDiscount(id: saved.id)?.split == nil)
    #expect(try await storage.getDiscount(id: saved.id)?.toMonth == nil)
}

@Test func aFinalAmountOfZeroWithNoSplitIsKept() async throws {
    let storage = MemberDiscountLocalStorage(database: try database())
    let saved = MemberDiscount(gymId: "g", memberId: "m", kind: .final, value: 0, fromMonth: "2026-01")
    try await storage.saveDiscount(saved)
    let loaded = try await storage.getDiscount(id: saved.id)
    #expect(loaded?.kind == .final && loaded?.value == 0)
}

@Test func savingADiscountAgainReplacesItAndSoftDeleteHidesIt() async throws {
    let storage = MemberDiscountLocalStorage(database: try database())
    var d = MemberDiscount(gymId: "g", memberId: "m", kind: .percent, value: 10, fromMonth: "2026-01")
    try await storage.saveDiscount(d)
    d.value = 25
    try await storage.saveDiscount(d)
    #expect(try await storage.getDiscounts(memberId: "m").map(\.value) == [25])
    d.deletedAt = 1
    try await storage.saveDiscount(d)
    #expect(try await storage.getDiscounts(memberId: "m").isEmpty)
    #expect(try await storage.getDiscounts(gymId: "g").isEmpty)
}

@Test func discountsAreScopedToTheirMemberAndGymAndSortedByStart() async throws {
    let storage = MemberDiscountLocalStorage(database: try database())
    try await storage.saveDiscount(MemberDiscount(gymId: "g", memberId: "a", kind: .percent, value: 1, fromMonth: "2026-05"))
    try await storage.saveDiscount(MemberDiscount(gymId: "g", memberId: "a", kind: .percent, value: 2, fromMonth: "2026-02"))
    try await storage.saveDiscount(MemberDiscount(gymId: "g", memberId: "b", kind: .percent, value: 3, fromMonth: "2026-01"))
    try await storage.saveDiscount(MemberDiscount(gymId: "other", memberId: "c", kind: .percent, value: 4, fromMonth: "2026-01"))
    #expect(try await storage.getDiscounts(memberId: "a").map(\.value) == [2, 1])
    #expect(try await storage.getDiscounts(gymId: "g").count == 3)
}

// MARK: Plan history

private func entry(_ month: String, created: Double, id: String? = nil, reason: String? = nil, by: String? = nil) -> MemberPlanHistory {
    MemberPlanHistory(id: id, gymId: "g", memberId: "m", month: month, planName: "Plan", billingCycle: .quarterly,
                      fee: MemberFee(cardio: 1, strength: 2, personal: 3), createdAt: created, reason: reason, changedBy: by)
}

@Test func historyKeepsReasonAndWhoChangedIt() async throws {
    let storage = MemberPlanHistoryLocalStorage(database: try database())
    try await storage.saveEntry(entry("2026-03", created: 5, id: "x", reason: "Moved to yearly", by: "owner@gym.com"))
    let loaded = try await storage.getHistory(memberId: "m")
    #expect(loaded.first?.reason == "Moved to yearly" && loaded.first?.changedBy == "owner@gym.com")
    #expect(loaded.first?.id == "x" && loaded.first?.billingCycle == .quarterly)
    #expect(loaded.first?.fee == MemberFee(cardio: 1, strength: 2, personal: 3))
}

@Test func entriesWithTheSameMonthAreBothKeptInRecordedOrder() async throws {
    let storage = MemberPlanHistoryLocalStorage(database: try database())
    try await storage.saveEntry(entry("2026-03", created: 20, id: "second"))
    try await storage.saveEntry(entry("2026-03", created: 10, id: "first"))
    try await storage.saveEntry(entry("2026-01", created: 99, id: "earlier"))
    #expect(try await storage.getHistory(memberId: "m").map(\.id) == ["earlier", "first", "second"])
}

@Test func theJoiningEntryIsKeyedByMonthSoItIsReplacedNotDuplicated() async throws {
    let storage = MemberPlanHistoryLocalStorage(database: try database())
    try await storage.saveEntry(entry("2026-03", created: 1))
    try await storage.saveEntry(entry("2026-03", created: 2))
    #expect(try await storage.getHistory(memberId: "m").count == 1)
}

@Test func historyWithoutAReasonReadsBackWithoutOne() async throws {
    let storage = MemberPlanHistoryLocalStorage(database: try database())
    try await storage.saveEntry(entry("2026-03", created: 1))
    #expect(try await storage.getHistory(gymId: "g").first?.reason == nil)
    #expect(try await storage.getHistory(gymId: "g").first?.changedBy == nil)
}

// MARK: Clearing optional fields

@Test func settingAnOptionalFieldBackToNilIsSaved() async throws {
    let storage = MemberDiscountLocalStorage(database: try database())
    var d = MemberDiscount(gymId: "g", memberId: "m", kind: .percent, value: 10, fromMonth: "2026-01", toMonth: "2026-03", note: "x")
    try await storage.saveDiscount(d)
    d.toMonth = nil
    d.note = nil
    try await storage.saveDiscount(d)
    let loaded = try await storage.getDiscount(id: d.id)
    #expect(loaded?.toMonth == nil && loaded?.note == nil)
}

@Test func clearingAMembersNotesAndAPaymentsNoteIsSaved() async throws {
    let db = try database()
    let members = MemberLocalStorage(database: db)
    var member = Member(gymId: "g", name: "A", notes: "bring towel")
    try await members.saveMember(member)
    member.notes = nil
    try await members.saveMember(member)
    #expect(try await members.getMember(id: member.id)?.notes == nil)

    let payments = PaymentLocalStorage(database: db)
    var payment = Payment(gymId: "g", memberId: member.id, amount: 100, note: "cash", billNumber: "B1", forMonth: "2026-01")
    try await payments.savePayment(payment)
    payment.note = nil
    payment.billNumber = nil
    payment.forMonth = nil
    try await payments.savePayment(payment)
    let loaded = try await payments.getPayment(id: payment.id)
    #expect(loaded?.note == nil && loaded?.billNumber == nil && loaded?.forMonth == nil)
}

@Test func aSoftDeletedRowCanBeRestored() async throws {
    let storage = MemberDiscountLocalStorage(database: try database())
    var d = MemberDiscount(gymId: "g", memberId: "m", kind: .percent, value: 10, fromMonth: "2026-01", deletedAt: 5)
    try await storage.saveDiscount(d)
    d.deletedAt = nil
    try await storage.saveDiscount(d)
    #expect(try await storage.getDiscounts(memberId: "m").count == 1)
}
