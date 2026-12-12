import Testing
@testable import GymModels

@Test func initialsUseFirstTwoWords() {
    #expect(Member(orgId: "o", name: "ravi kumar singh").initials == "RK")
    #expect(Member(orgId: "o", name: "Asha").initials == "A")
    #expect(Member(orgId: "o", name: "").initials == "")
}

@Test func deletedAtMarksMemberDeleted() {
    var member = Member(orgId: "o", name: "Asha")
    #expect(!member.isDeleted)
    member.deletedAt = 1
    #expect(member.isDeleted)
}
