import Testing
@testable import GymModels

@Test func initialsUseFirstTwoWords() {
    #expect(Member(gymId: "o", name: "ravi kumar singh").initials == "RK")
    #expect(Member(gymId: "o", name: "Asha").initials == "A")
    #expect(Member(gymId: "o", name: "").initials == "")
}

@Test func deletedAtMarksMemberDeleted() {
    var member = Member(gymId: "o", name: "Asha")
    #expect(!member.isDeleted)
    member.deletedAt = 1
    #expect(member.isDeleted)
}
