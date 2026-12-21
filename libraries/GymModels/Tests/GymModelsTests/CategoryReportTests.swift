import Testing
import Foundation
@testable import GymModels

private func epoch(month: Int) -> Double {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar.date(from: DateComponents(year: 2026, month: month, day: 10))?.timeIntervalSince1970 ?? 0
}

private func member() -> Member {
    Member(gymId: "g", name: "A", joinedOn: epoch(month: 1), fee: MemberFee(cardio: 500, strength: 300, personal: 200))
}

@Test func chargesAreSplitByService() {
    let report = CategoryReport.make(members: [member()], history: [], payments: [], year: 2026, now: epoch(month: 2))
    #expect(report.figures(.cardio).charged == 1000)
    #expect(report.figures(.strength).charged == 600)
    #expect(report.figures(.personal).charged == 400)
}

@Test func aPartPaymentIsSharedInProportionToTheFees() {
    let m = member()
    let payment = Payment(gymId: "g", memberId: m.id, amount: 500)
    let report = CategoryReport.make(members: [m], history: [], payments: [payment], year: 2026, now: epoch(month: 1))
    #expect(report.figures(.cardio).paid == 250)
    #expect(report.figures(.strength).paid == 150)
    #expect(report.figures(.personal).paid == 100)
    #expect(report.figures(.cardio).balance == 250)
}

@Test func roundingNeverLosesMoney() {
    let m = Member(gymId: "g", name: "B", joinedOn: epoch(month: 1), fee: MemberFee(cardio: 333, strength: 333, personal: 334))
    let payment = Payment(gymId: "g", memberId: m.id, amount: 100)
    let report = CategoryReport.make(members: [m], history: [], payments: [payment], year: 2026, now: epoch(month: 1))
    let paid = FeeCategory.allCases.reduce(0) { $0 + report.figures($1).paid }
    #expect(paid == 100)
}

@Test func otherYearsAreLeftOut() {
    let report = CategoryReport.make(members: [member()], history: [], payments: [], year: 2025, now: epoch(month: 2))
    #expect(report.figures(.cardio).charged == 0)
    #expect(report.months(.cardio).count == 12)
}

@Test func monthlyFiguresLandInTheCycleStartMonth() {
    let report = CategoryReport.make(members: [member()], history: [], payments: [], year: 2026, now: epoch(month: 2))
    let months = report.months(.cardio)
    #expect(months[0].figures.charged == 500 && months[1].figures.charged == 500 && months[2].figures.charged == 0)
}
