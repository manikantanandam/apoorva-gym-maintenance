import Testing
import Foundation
@testable import GymModels

private func epoch(year: Int, month: Int) -> Double {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar.date(from: DateComponents(year: year, month: month, day: 10))?.timeIntervalSince1970 ?? 0
}

@Test func snapshotCountsMembersAndMoney() {
    let plan = MembershipPlan(gymId: "g", name: "Monthly", fee: MemberFee(cardio: 1000))
    let a = Member(gymId: "g", name: "A", joinedOn: epoch(year: 2026, month: 12), planId: plan.id)
    let b = Member(gymId: "g", name: "B", joinedOn: epoch(year: 2026, month: 1), status: .inactive)
    let c = Member(gymId: "g", name: "C", joinedOn: epoch(year: 2026, month: 1))
    let payments = [
        Payment(gymId: "g", memberId: a.id, amount: 400, paidOn: epoch(year: 2026, month: 12)),
        Payment(gymId: "g", memberId: a.id, amount: 250, paidOn: epoch(year: 2026, month: 11)),
        Payment(gymId: "g", memberId: a.id, amount: 999, paidOn: epoch(year: 2026, month: 12), deletedAt: 1)
    ]
    let dues = [
        MemberDues(memberId: a.id, charged: 1000, paid: 400),
        MemberDues(memberId: b.id, charged: 1000, paid: 1000),
        MemberDues(memberId: c.id, charged: 1000, paid: 0)
    ]
    let snapshot = GymSnapshot.make(members: [a, b, c], plans: [plan], payments: payments, dues: dues, now: epoch(year: 2026, month: 12))
    #expect(snapshot.totalMembers == 3 && snapshot.activeMembers == 2 && snapshot.inactiveMembers == 1)
    #expect(snapshot.joinedThisMonth == 1)
    #expect(snapshot.collectedThisMonth == 400 && snapshot.collectedLastMonth == 250)
    #expect(snapshot.outstanding == 1600)
    #expect(snapshot.paidUp == 1 && snapshot.partlyPaid == 1 && snapshot.unpaid == 1)
    #expect(snapshot.planCounts.map { $0.name } == ["Custom", "Monthly"])
    #expect(snapshot.recentPayments.count == 2)
}

@Test func previousMonthWrapsAroundTheYear() {
    #expect(GymSnapshot.previousMonth(of: "2026-01") == "2025-12")
    #expect(GymSnapshot.previousMonth(of: "2026-03") == "2026-02")
}
