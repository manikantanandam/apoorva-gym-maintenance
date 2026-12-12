import Testing
import GymModels
@testable import GymStorage

private func makeStorage() throws -> MemberLocalStorage {
    MemberLocalStorage(database: try GymDatabase(filepath: ":memory:"))
}

@Test func savedMembersAreReturnedSortedByName() async throws {
    let storage = try makeStorage()
    try await storage.saveMember(Member(orgId: "o", name: "Zoya"))
    try await storage.saveMember(Member(orgId: "o", name: "asha"))

    let members = try await storage.getMembers(orgId: "o")

    #expect(members.map(\.name) == ["asha", "Zoya"])
}

@Test func membersOfOtherOrgsAreNotReturned() async throws {
    let storage = try makeStorage()
    try await storage.saveMember(Member(orgId: "a", name: "Asha"))
    try await storage.saveMember(Member(orgId: "b", name: "Bala"))

    #expect(try await storage.getMembers(orgId: "a").map(\.name) == ["Asha"])
}

@Test func softDeletedMembersAreHiddenButKept() async throws {
    let storage = try makeStorage()
    let member = Member(orgId: "o", name: "Asha")
    try await storage.saveMember(member)

    try await storage.markAsDeleted(id: member.id)

    #expect(try await storage.getMembers(orgId: "o").isEmpty)
    #expect(try await storage.getMember(id: member.id)?.deletedAt != nil)
}

@Test func savingAgainUpdatesTheSameRow() async throws {
    let storage = try makeStorage()
    var member = Member(orgId: "o", name: "Asha")
    try await storage.saveMember(member)
    member.phone = "9876543210"
    try await storage.saveMember(member)

    let members = try await storage.getMembers(orgId: "o")
    #expect(members.count == 1)
    #expect(members.first?.phone == "9876543210")
}
