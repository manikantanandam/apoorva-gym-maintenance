import Foundation
import GymModels

/// In-memory AuthServicing for runs without a Firebase project (and for UI tests).
/// Accounts live only for the process; nothing is persisted or sent anywhere.
public final class FakeAuthService: AuthServicing, @unchecked Sendable {
    public static let validEmail = "owner@gym.test"
    public static let validPassword = "Gym@123"

    private let lock = NSLock()
    private var account: AuthAccount?
    private var continuations: [UUID: AsyncStream<AuthAccount?>.Continuation] = [:]

    public init() {}

    public var currentAccount: AuthAccount? {
        lock.withLock { account }
    }

    public var accountStream: AsyncStream<AuthAccount?> {
        AsyncStream { continuation in
            let id = UUID()
            lock.withLock {
                continuations[id] = continuation
                continuation.yield(account)
            }
            continuation.onTermination = { [weak self] _ in
                self?.lock.withLock { _ = self?.continuations.removeValue(forKey: id) }
            }
        }
    }

    public func login(email: String, password: String) async throws {
        guard email == Self.validEmail, password == Self.validPassword else {
            throw AuthServiceError.message("Email or password is incorrect.")
        }
        publish(AuthAccount(uid: "local-uid", email: email, isEmailVerified: true))
    }

    public func register(name: String, email: String, password: String) async throws {
        publish(AuthAccount(uid: "local-uid", email: email, isEmailVerified: true))
    }

    public func signInWithGoogle() async throws -> Bool {
        publish(AuthAccount(uid: "local-google-uid", email: "google@gym.test", isEmailVerified: true))
        return true
    }

    public func sendPasswordReset(email: String) async throws {}

    public func sendEmailVerification() async throws {}

    public func reloadAccount() async throws -> AuthAccount? { currentAccount }

    public func logout() throws {
        publish(nil)
    }

    private func publish(_ newAccount: AuthAccount?) {
        lock.withLock {
            account = newAccount
            continuations.values.forEach { $0.yield(newAccount) }
        }
    }
}
