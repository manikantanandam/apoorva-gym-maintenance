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
