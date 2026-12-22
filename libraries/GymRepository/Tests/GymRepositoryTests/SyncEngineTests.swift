import Foundation
import Testing
import GymModels
import GymServices
import GymStorage
@testable import GymRepository

/// In-memory stand-in for Firestore that applies the `serverUpdatedAt` filter the real query would.
private final class FakeStore: FirestoreStoring, @unchecked Sendable {
    var documents: [String: [String: Any]] = [:]
    private(set) var reads = 0

    func getDocument(path: String) async throws -> StoreDocument? { nil }

    func getDocuments(path: String, updatedAfter: Date?) async throws -> [StoreDocument] {
        reads += 1
        return documents.filter { $0.key.hasPrefix(path + "/") }.compactMap { key, data in
            if let updatedAfter, let stamp = data["serverUpdatedAt"] as? Date, stamp <= updatedAfter { return nil }
            return StoreDocument(id: String(key.dropFirst(path.count + 1)), data: data)
        }
    }

    func commitData(_ data: [String: Any], path: String, merge: Bool) async throws {
        try setData(data, path: path, merge: merge)
    }

    func setData(_ data: [String: Any], path: String, merge: Bool) throws {
        var stored = data
        stored["serverUpdatedAt"] = Date()
        documents[path] = stored
    }
}

private func makeSyncer(_ store: FakeStore, database: GymDatabase) -> RecordSyncer<Member> {
    RecordSyncer(
        remote: RecordSync<Member>(store: store),
        cursors: SyncCursorStorage(database: database),
        gymId: "g",
        localRecords: { try await database.allRecords(Member.self, gymId: "g") },
        applyRemote: { try await database.applyRemote($0) }
    )
}

@Test func firstSyncUploadsLocalOnlyMembers() async throws {
    let store = FakeStore()
    let database = try GymDatabase(filepath: ":memory:")
    try await MemberLocalStorage(database: database).saveMember(Member(id: "m", gymId: "g", name: "Asha"))

    _ = try await makeSyncer(store, database: database).sync(force: false)

    #expect(store.documents["gyms/g/members/m"]?["name"] as? String == "Asha")
    #expect(store.documents["gyms/g/members/m"]?["serverUpdatedAt"] != nil)
}

@Test func syncBringsRemoteMembersIntoAnEmptyDatabase() async throws {
    let store = FakeStore()
    RecordSync<Member>(store: store).push(Member(id: "m", gymId: "g", name: "Asha"))
    let database = try GymDatabase(filepath: ":memory:")

    let changed = try await makeSyncer(store, database: database).sync(force: false)

    #expect(changed == 1)
    #expect(try await MemberLocalStorage(database: database).getMember(id: "m")?.name == "Asha")
}

@Test func syncDoesNotEchoRemoteRecordsBackToFirestore() async throws {
    let store = FakeStore()
    RecordSync<Member>(store: store).push(Member(id: "m", gymId: "g", name: "Asha", updatedAt: 100))
    let stamp = store.documents["gyms/g/members/m"]?["serverUpdatedAt"] as? Date
    let database = try GymDatabase(filepath: ":memory:")

    _ = try await makeSyncer(store, database: database).sync(force: false)

    #expect(store.documents["gyms/g/members/m"]?["serverUpdatedAt"] as? Date == stamp)
}

@Test func legacyMemberDocumentsWithoutUpdatedAtStillLoad() async throws {
    let store = FakeStore()
    store.documents["gyms/g/members/old"] = [
        "id": "old", "gymId": "g", "name": "Old", "phone": "", "joinedOn": 1.0, "billingCycle": "monthly",
        "fee": ["cardio": 500, "strength": 0, "personal": 0], "status": "active", "createdAt": 1.0,
        "updatedTimestamp": 5.0, "isDeleted": false
    ]
    let database = try GymDatabase(filepath: ":memory:")

    _ = try await makeSyncer(store, database: database).sync(force: false)

    let member = try await MemberLocalStorage(database: database).getMember(id: "old")
    #expect(member?.fee.cardio == 500)
    #expect(member?.updatedAt == 5)
}

@Test func engineKeepsGoingWhenOneCollectionFails() async {
    struct Failing: SyncableCollection { let key = "bad"; func sync(force: Bool) async throws -> Int { throw URLError(.notConnectedToInternet) } }
    struct Working: SyncableCollection { let key = "good"; func sync(force: Bool) async throws -> Int { 3 } }
    let engine = SyncEngine(collections: [Failing(), Working()])

    let changed = await engine.syncAll()

    #expect(changed == 3)
    #expect(await engine.failedCount == 1)
}
