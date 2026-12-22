import Testing
import GymModels
@testable import GymStorage

@Test func remoteRecordReplacesAnOlderLocalOne() async throws {
    let database = try GymDatabase(filepath: ":memory:")
    let storage = MemberLocalStorage(database: database)
    try await storage.saveMember(Member(id: "m", gymId: "g", name: "Old", updatedAt: 100))

    let applied = try await database.applyRemote([Member(id: "m", gymId: "g", name: "New", updatedAt: 200)])

    #expect(applied == 1)
    #expect(try await storage.getMember(id: "m")?.name == "New")
}

@Test func remoteRecordNeverOverwritesANewerLocalOne() async throws {
    let database = try GymDatabase(filepath: ":memory:")
    let storage = MemberLocalStorage(database: database)
    try await storage.saveMember(Member(id: "m", gymId: "g", name: "Local edit", updatedAt: 300))

    let applied = try await database.applyRemote([Member(id: "m", gymId: "g", name: "Stale", updatedAt: 200)])

    #expect(applied == 0)
    #expect(try await storage.getMember(id: "m")?.name == "Local edit")
}

@Test func remoteDeletionReachesTheLocalCopy() async throws {
    let database = try GymDatabase(filepath: ":memory:")
    let storage = MemberLocalStorage(database: database)
    try await storage.saveMember(Member(id: "m", gymId: "g", name: "Asha", updatedAt: 100))

    _ = try await database.applyRemote([Member(id: "m", gymId: "g", name: "Asha", updatedAt: 200, deletedAt: 200)])

    #expect(try await storage.getMembers(gymId: "g").isEmpty)
    #expect(try await database.allRecords(Member.self, gymId: "g").count == 1)
}

@Test func localWritesFireTheSaveHookButRemoteOnesDoNot() async throws {
    let database = try GymDatabase(filepath: ":memory:")
    let pushed = Pushed()
    let storage = MemberLocalStorage(database: database, onSave: { pushed.add($0.id) })

    try await storage.saveMember(Member(id: "local", gymId: "g", name: "A"))
    try await storage.markAsDeleted(id: "local")
    _ = try await database.applyRemote([Member(id: "remote", gymId: "g", name: "B")])

    #expect(pushed.ids == ["local", "local"])
}

@Test func cursorsAreKeptPerGymAndCollection() async throws {
    let cursors = SyncCursorStorage(database: try GymDatabase(filepath: ":memory:"))
    #expect(try await cursors.cursor(gymId: "g", collection: "members") == nil)

    try await cursors.setCursor(42, gymId: "g", collection: "members")

    #expect(try await cursors.cursor(gymId: "g", collection: "members") == 42)
    #expect(try await cursors.cursor(gymId: "g", collection: "payments") == nil)
    #expect(try await cursors.cursor(gymId: "other", collection: "members") == nil)
}

private final class Pushed: @unchecked Sendable {
    private(set) var ids: [String] = []
    func add(_ id: String) { ids.append(id) }
}

@Test func applyingSeveralRemoteRecordsInOneBatchWorks() async throws {
    let database = try GymDatabase(filepath: ":memory:")
    let batch = (1...3).map { Member(id: "m\($0)", gymId: "g", name: "Member \($0)", updatedAt: Double($0)) }

    let applied = try await database.applyRemote(batch)

    #expect(applied == 3)
    #expect(try await MemberLocalStorage(database: database).getMembers(gymId: "g").count == 3)
}
