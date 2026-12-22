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

@Test func aDeleteTheServerRefusesChangesNothingLocally() async throws {
    let database = try GymDatabase(filepath: ":memory:")
    let pushed = Pushed()
    let storage = PaymentLocalStorage(
        database: database,
        onSave: { pushed.add($0.id) },
        remoteWrite: { _ in .rejected("permission-denied") }
    )
    try await database.withContext { try $0.save(Payment(id: "p", gymId: "g", memberId: "m", amount: 500)) }

    await #expect(throws: RemoteWriteError.rejected("permission-denied")) {
        try await storage.markAsDeleted(id: "p")
    }

    #expect(try await storage.getPayment(id: "p")?.isDeleted == false)
    #expect(pushed.ids.isEmpty)
}

@Test(arguments: [RemoteWriteResult.confirmed, .queued])
func aDeleteTheServerAcceptsOrQueuesIsAppliedLocallyWithoutASecondPush(result: RemoteWriteResult) async throws {
    let database = try GymDatabase(filepath: ":memory:")
    let pushed = Pushed()
    let storage = PaymentLocalStorage(database: database, onSave: { pushed.add($0.id) }, remoteWrite: { _ in result })
    try await database.withContext { try $0.save(Payment(id: "p", gymId: "g", memberId: "m", amount: 500)) }

    try await storage.markAsDeleted(id: "p")

    #expect(try await storage.getPayment(id: "p")?.isDeleted == true)
    #expect(pushed.ids.isEmpty)
}

@Test func discountsAndAdjustmentsDeleteRemoteFirstToo() async throws {
    let database = try GymDatabase(filepath: ":memory:")
    let discounts = MemberDiscountLocalStorage(database: database, remoteWrite: { _ in .rejected("no") })
    try await database.withContext {
        try $0.save(MemberDiscount(id: "d", gymId: "g", memberId: "m", kind: .percent, value: 10, fromMonth: "2026-07"))
    }

    await #expect(throws: RemoteWriteError.rejected("no")) {
        try await discounts.markAsDeleted(id: "d")
    }
    #expect(try await discounts.getDiscount(id: "d")?.isDeleted == false)
}
