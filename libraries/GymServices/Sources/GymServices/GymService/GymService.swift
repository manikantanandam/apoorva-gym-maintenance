import Foundation
import GymModels

public protocol GymServiceProtocol: Sendable {
    /// The gyms this user belongs to, from `users/{uid}.assignedGymIds`. Empty when there is no profile yet.
    func assignedGymIds(for uid: String) async throws -> [String]
    /// Creates `gyms/{id}` owned by `owner` and adds it to the owner's `assignedGymIds`.
    func createGym(name: String, owner: AuthAccount) async throws -> Gym
}

public final class GymService: GymServiceProtocol {
    private let store: FirestoreStoring

    public init(store: FirestoreStoring = FirebaseFirestoreStore()) {
        self.store = store
    }

    public func assignedGymIds(for uid: String) async throws -> [String] {
        guard let doc = try await store.getDocument(path: "\(String.users)/\(uid)") else { return [] }
        return (doc.data["assignedGymIds"] as? [Any])?.compactMap { $0 as? String } ?? []
    }

    public func createGym(name: String, owner: AuthAccount) async throws -> Gym {
        let gym = Gym(name: name, ownerUid: owner.uid)
        let gymData: [String: Any] = [
            "id": gym.id,
            "name": gym.name,
            "ownerUid": gym.ownerUid,
            "createdAt": gym.createdAt,
            "updatedTimestamp": gym.updatedTimestamp,
            "isDeleted": false
        ]
        try store.setData(gymData, path: "\(String.gyms)/\(gym.id)", merge: false)
        let existing = try await assignedGymIds(for: owner.uid)
        let userData: [String: Any] = [
            "assignedGymIds": existing + [gym.id],
            "updatedTimestamp": gym.updatedTimestamp
        ]
        try store.setData(userData, path: "\(String.users)/\(owner.uid)", merge: true)
        return gym
    }
}

/// Used when Firebase isn't configured. Gyms live only for the process.
public final class LocalGymService: GymServiceProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var gymIdsByUid: [String: [String]] = [:]

    public init() {}

    public func assignedGymIds(for uid: String) async throws -> [String] {
        lock.withLock { gymIdsByUid[uid] ?? [] }
    }

    public func createGym(name: String, owner: AuthAccount) async throws -> Gym {
        let gym = Gym(name: name, ownerUid: owner.uid)
        lock.withLock { gymIdsByUid[owner.uid, default: []].append(gym.id) }
        return gym
    }
}
