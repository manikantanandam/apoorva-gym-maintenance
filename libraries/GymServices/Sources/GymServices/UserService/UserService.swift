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
        let data: [String: Any] = [
            "id": account.uid,
            "name": name,
            "email": account.email ?? "",
            "role": role.rawValue,
            "status": "active",
            "assignedGyms": [],
            "assignedGymIds": [],
            "createdAt": Date(),
            "updatedAt": Date(),
            "updatedTimestamp": Date().timeIntervalSince1970,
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
        return try Firestore.Decoder().decode(AppUser.self, from: data)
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
