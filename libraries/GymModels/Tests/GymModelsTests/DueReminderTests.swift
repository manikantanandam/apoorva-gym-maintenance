import Testing
import Foundation
@testable import GymModels

@Test func tenDigitIndianNumberGetsCountryCode() {
    #expect(DueReminder.normalizedPhone("93477 72119", currency: "INR") == "919347772119")
    #expect(DueReminder.normalizedPhone("09347772119", currency: "INR") == "919347772119")
}

@Test func otherCurrenciesKeepTheNumberAsTyped() {
    #expect(DueReminder.normalizedPhone("+1 415 555 0100", currency: "USD") == "14155550100")
}

@Test func missingPhoneGivesNoLink() {
    #expect(DueReminder.normalizedPhone("", currency: "INR") == nil)
    #expect(DueReminder.whatsAppURL(phone: "", currency: "INR", message: "hi") == nil)
}

@Test func messageListsEachPendingMonth() {
    let pending = [
        PendingCycle(startMonth: "2026-01", months: 1, charged: 1000, paid: 400),
        PendingCycle(startMonth: "2026-02", months: 1, charged: 1000, paid: 0)
    ]
    let text = DueReminder.message(memberName: "Ravi Kumar", pending: pending, currency: "INR", gymName: "Iron Gym")
    #expect(text.contains("Hi Ravi"))
    #expect(text.contains("- Jan 2026: ₹600 (₹400 paid of ₹1000)"))
    #expect(text.contains("- Feb 2026: ₹1000"))
    #expect(text.contains("Total: ₹1600"))
    #expect(text.contains("Iron Gym"))
}

@Test func quarterlyCycleIsLabelledAsARange() {
    #expect(DueReminder.label(PendingCycle(startMonth: "2026-01", months: 3, charged: 3000, paid: 0)) == "Jan - Mar 2026")
    #expect(DueReminder.label(PendingCycle(startMonth: "2026-11", months: 3, charged: 3000, paid: 0)) == "Nov 2026 - Jan 2027")
}
