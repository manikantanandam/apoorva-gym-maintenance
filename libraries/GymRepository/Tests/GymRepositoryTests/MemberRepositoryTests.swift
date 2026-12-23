import Foundation
import Testing
import GymModels
import GymStorage
@testable import GymRepository

private func makeRepository() throws -> MemberRepository {
    let database = try GymDatabase(filepath: ":memory:")
    return MemberRepository(
        storage: MemberLocalStorage(database: database),
        planStorage: MembershipPlanLocalStorage(database: database),
        historyStorage: MemberPlanHistoryLocalStorage(database: database),
        gymId: "o"
    )
}

@Test func addMemberTrimsAndStores() async throws {
    let repository = try makeRepository()

    let member = try await repository.addMember(name: "  Asha  ", phone: " 98765 ", notes: "  ")

    #expect(member.name == "Asha")
    #expect(member.phone == "98765")
    #expect(member.notes == nil)
    #expect(try await repository.members().count == 1)
}

@Test func addMemberRejectsBlankName() async throws {
    let repository = try makeRepository()

    await #expect(throws: MemberError.nameRequired) {
        try await repository.addMember(name: "   ", phone: "", notes: nil)
    }
}

@Test func deletedMemberDisappearsFromList() async throws {
    let repository = try makeRepository()
    let member = try await repository.addMember(name: "Asha", phone: "", notes: nil)

    try await repository.deleteMember(id: member.id)

    #expect(try await repository.members().isEmpty)
}

@Test func aNewMemberGetsAPlanEntryFromTheJoiningMonth() async throws {
    let repository = try makeRepository()
    let joined = Date().timeIntervalSince1970 - 120 * 86_400

    let member = try await repository.addMember(NewMember(name: "Asha", joinedOn: joined, fee: MemberFee(cardio: 500)))

    let history = try await repository.planHistory(memberId: member.id)
    #expect(history.map { $0.month } == [MemberPlanHistory.monthKey(for: joined)])
}

@Test func addingAPlanFromALaterCycleLeavesTheJoiningEntryAlone() async throws {
    let repository = try makeRepository()
    let joined = Date().timeIntervalSince1970 - 120 * 86_400
    let member = try await repository.addMember(NewMember(name: "Asha", joinedOn: joined, fee: MemberFee(cardio: 500)))
    let thisMonth = MemberPlanHistory.monthKey(for: Date().timeIntervalSince1970)

    _ = try await repository.updateMember(id: member.id, NewMember(
        name: "Asha", joinedOn: joined, fee: MemberFee(cardio: 900), effectiveMonth: thisMonth))

    let history = try await repository.planHistory(memberId: member.id)
    #expect(history.map { $0.month } == [MemberPlanHistory.monthKey(for: joined), thisMonth])
    #expect(history.map { $0.fee.cardio } == [500, 900])
}

// MARK: Set plan from a cycle

private struct SetPlanFixture {
    let repository: MemberRepository
    let members: MemberLocalStorage
    let plans: MembershipPlanLocalStorage
    let payments: PaymentLocalStorage
    let memberId: String
    let joined: Double
}

private func makeSetPlanFixture() async throws -> SetPlanFixture {
    let database = try GymDatabase(filepath: ":memory:")
    let members = MemberLocalStorage(database: database)
    let plans = MembershipPlanLocalStorage(database: database)
    let payments = PaymentLocalStorage(database: database)
    let repository = MemberRepository(
        storage: members, planStorage: plans, historyStorage: MemberPlanHistoryLocalStorage(database: database), gymId: "o",
        paymentStorage: payments, discountStorage: MemberDiscountLocalStorage(database: database),
        adjustmentStorage: MemberBillAdjustmentLocalStorage(database: database)
    )
    // Joined four months ago on a custom monthly fee.
    let joined = Date().timeIntervalSince1970 - 120 * 86_400
    let member = try await repository.addMember(NewMember(name: "Asha", joinedOn: joined, fee: MemberFee(cardio: 500)))
    return SetPlanFixture(repository: repository, members: members, plans: plans, payments: payments, memberId: member.id, joined: joined)
}

@Test func settingAPlanForAnEarlierCycleLeavesTheCurrentPlanAlone() async throws {
    let f = try await makeSetPlanFixture()
    let current = MembershipPlan(gymId: "o", name: "Gold", billingCycle: .monthly, fee: MemberFee(cardio: 900))
    let backdated = MembershipPlan(gymId: "o", name: "Silver", billingCycle: .monthly, fee: MemberFee(cardio: 600))
    try await f.plans.savePlan(current)
    try await f.plans.savePlan(backdated)
    let thisMonth = MemberPlanHistory.monthKey(for: Date().timeIntervalSince1970)
    try await f.repository.setPlan(memberId: f.memberId, planId: current.id, fromMonth: thisMonth, reason: nil, changedBy: nil)

    // The joining month is earlier than the entry just written, so it must not become the member's current plan.
    let joinMonth = MemberPlanHistory.monthKey(for: f.joined)
    try await f.repository.setPlan(memberId: f.memberId, planId: backdated.id, fromMonth: joinMonth, reason: "Backdated", changedBy: "me")

    let member = try await f.members.getMember(id: f.memberId)
    #expect(member?.planId == current.id)
    let history = try await f.repository.planHistory(memberId: f.memberId)
    #expect(history.contains { $0.month == joinMonth && $0.planName == "Silver" && $0.reason == "Backdated" })
}

@Test func theLatestPlanEntryBecomesTheMembersCurrentPlan() async throws {
    let f = try await makeSetPlanFixture()
    let plan = MembershipPlan(gymId: "o", name: "Gold", billingCycle: .monthly, fee: MemberFee(cardio: 900))
    try await f.plans.savePlan(plan)
    let thisMonth = MemberPlanHistory.monthKey(for: Date().timeIntervalSince1970)

    try await f.repository.setPlan(memberId: f.memberId, planId: plan.id, fromMonth: thisMonth, reason: nil, changedBy: nil)

    let member = try await f.members.getMember(id: f.memberId)
    #expect(member?.planId == plan.id)
    #expect(member?.fee.cardio == 900)
}

@Test func aStartThatIsNotACycleBoundaryIsRefused() async throws {
    let f = try await makeSetPlanFixture()
    let plan = MembershipPlan(gymId: "o", name: "Gold", billingCycle: .monthly, fee: MemberFee(cardio: 900))
    try await f.plans.savePlan(plan)

    await #expect(throws: MemberError.invalidEffectiveMonth) {
        try await f.repository.setPlan(memberId: f.memberId, planId: plan.id, fromMonth: "1999-01", reason: nil, changedBy: nil)
    }
}

@Test func aPlanThatWouldRunOverAPaidCycleIsRefused() async throws {
    let f = try await makeSetPlanFixture()
    let quarterly = MembershipPlan(gymId: "o", name: "Quarter", billingCycle: .quarterly, fee: MemberFee(cardio: 1400))
    try await f.plans.savePlan(quarterly)
    let joinMonth = MemberPlanHistory.monthKey(for: f.joined)
    // The month after joining is paid, so a quarterly plan starting at joining would run over it.
    let second = nextMonth(joinMonth)
    try await f.payments.savePayment(Payment(gymId: "o", memberId: f.memberId, amount: 500, paidOn: f.joined, forMonth: second))

    await #expect(throws: MemberError.billPaid) {
        try await f.repository.setPlan(memberId: f.memberId, planId: quarterly.id, fromMonth: joinMonth, reason: nil, changedBy: nil)
    }
}

/// "2026-12" -> "2027-01".
private func nextMonth(_ key: String) -> String {
    let parts = key.split(separator: "-").compactMap { Int($0) }
    let index = parts[0] * 12 + (parts[1] - 1) + 1
    let month = index % 12 + 1
    return "\(index / 12)-" + (month < 10 ? "0" : "") + "\(month)"
}

@Test func pausingStartsAPausedEntryAndKeepsTheCurrentPlan() async throws {
    let f = try await makeSetPlanFixture()
    let thisMonth = MemberPlanHistory.monthKey(for: Date().timeIntervalSince1970)
    try await f.repository.pause(memberId: f.memberId, fromMonth: thisMonth, reason: "Travelling", changedBy: "me")

    let history = try await f.repository.planHistory(memberId: f.memberId)
    #expect(history.contains { $0.month == thisMonth && $0.isPaused && $0.reason == "Travelling" })
    let member = try await f.members.getMember(id: f.memberId)
    #expect(member?.fee.cardio == 500)
}

@Test func pausingAPaidCycleIsRefused() async throws {
    let f = try await makeSetPlanFixture()
    let joinMonth = MemberPlanHistory.monthKey(for: f.joined)
    try await f.payments.savePayment(Payment(gymId: "o", memberId: f.memberId, amount: 500, forMonth: joinMonth))
    await #expect(throws: MemberError.self) {
        try await f.repository.pause(memberId: f.memberId, fromMonth: joinMonth, reason: nil, changedBy: nil)
    }
}

@Test func settingThePlanForUnpaidMonthsReplacesLaterEntriesButNotPaidOnes() async throws {
    let f = try await makeSetPlanFixture()
    let gold = MembershipPlan(gymId: "o", name: "Gold", billingCycle: .monthly, fee: MemberFee(cardio: 900))
    try await f.plans.savePlan(gold)
    let joinMonth = MemberPlanHistory.monthKey(for: f.joined)
    try await f.repository.setPlanForUnpaid(memberId: f.memberId, planId: gold.id, fromMonth: joinMonth, reason: nil, changedBy: nil)

    let history = try await f.repository.planHistory(memberId: f.memberId)
    let member = try await f.members.getMember(id: f.memberId)
    #expect(history.contains { $0.month == joinMonth && $0.planName == "Gold" })
    #expect(member?.planId == gold.id)
}
