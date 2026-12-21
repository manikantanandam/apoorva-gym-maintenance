import Foundation
import SkipFirebaseFirestore
import GymModels
import ManiLogger

private let logger = AppLogger(category: .auth)

public protocol UserServiceProtocol: Sendable {
    /// Creates the `users/{uid}` profile doc for a new account. Merges, so calling it twice is safe.
    func createProfile(for account: AuthAccount, name: String, role: AppUserRole) async throws
    func fetchUserProfile(uid: String) async throws -> AppUser
}

public final class UserService: UserServiceProtocol {
    private let store: FirestoreStoring

    public init(store: FirestoreStoring = FirebaseFirestoreStore()) {
        self.store = store
    }

    enum UserServiceError: Error, LocalizedError {
        case userDocumentNotFound

        var errorDescription: String? {
            "User profile data was not found in the database."
        }
    }

    public func createProfile(for account: AuthAccount, name: String, role: AppUserRole) async throws {
        let now = Date().timeIntervalSince1970
        let data: [String: Any] = [
            "id": account.uid,
            "name": name,
            "email": account.email ?? "",
            "role": role.rawValue,
            "status": "active",
            "assignedGymIds": [],
            "createdAt": now,
            "updatedTimestamp": now,
            "isDeleted": false
        ]
        try store.setData(data, path: "\(String.users)/\(account.uid)", merge: true)
    }

    public func fetchUserProfile(uid: String) async throws -> AppUser {
        guard let doc = try await store.getDocument(path: "\(String.users)/\(uid)") else {
            logger.warning("User document does not exist in Firestore for UID:\(uid)")
            throw UserServiceError.userDocumentNotFound
        }
        var data = doc.data
        if data["id"] == nil { data["id"] = doc.id }
        // Firestore.Decoder is unavailable in Skip's Android Firestore; decode via JSON on both platforms.
        let jsonData = try JSONSerialization.data(withJSONObject: Self.jsonSafe(data))
        return try JSONDecoder().decode(AppUser.self, from: jsonData)
    }

    private static func jsonSafe(_ data: [String: Any]) -> [String: Any] {
        func string(_ key: String) -> String { data[key] as? String ?? "" }
        func number(_ key: String) -> Double {
            switch data[key] {
            case let value as Double: return value
            case let value as Int: return Double(value)
            case let value as Int64: return Double(value)
            case let value as Float: return Double(value)
            case let value as Date: return value.timeIntervalSince1970
            default: return 0
            }
        }
        return [
            "id": string("id"),
            "name": string("name"),
            "email": string("email"),
            "role": string("role"),
            "status": string("status"),
            "assignedGymIds": data["assignedGymIds"] as? [String] ?? [],
            "createdAt": number("createdAt"),
            "updatedTimestamp": number("updatedTimestamp"),
            "isDeleted": data["isDeleted"] as? Bool ?? false
        ]
    }
}

/// Used when Firebase isn't configured: there is no Firestore to write to.
public final class NoOpUserService: UserServiceProtocol {
    public init() {}

    public func createProfile(for account: AuthAccount, name: String, role: AppUserRole) async throws {}

    public func fetchUserProfile(uid: String) async throws -> AppUser {
        throw UserService.UserServiceError.userDocumentNotFound
    }
}
