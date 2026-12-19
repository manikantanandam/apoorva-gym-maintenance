import Foundation
import GymModels
import SkipFirebaseAuth
import ManiLogger

public enum AuthServiceError: Error, LocalizedError, Equatable {
    case notSignedIn
    case unsupported
    case message(String)

    public var errorDescription: String? {
        switch self {
        case .notSignedIn: "You're not signed in."
        case .unsupported: "This sign-in method isn't available yet."
        case .message(let text): text
        }
    }
}

public protocol AuthServicing: Sendable {
    /// Emits the signed-in account (with email-verified state) or nil, on every auth change.
    var accountStream: AsyncStream<AuthAccount?> { get }
    var currentAccount: AuthAccount? { get }
    func login(email: String, password: String) async throws
    func logout() throws
    func register(name: String, email: String, password: String) async throws
    func sendEmailVerification() async throws
    /// Re-reads the account from the server (e.g. after the user taps the verify link).
    @discardableResult func reloadAccount() async throws -> AuthAccount?
    func sendPasswordReset(email: String) async throws
}

/// What the service needs to know about the signed-in Firebase user.
struct AuthUserInfo: Sendable, Equatable {
    let uid: String
    let email: String?
    let displayName: String?
    let isEmailVerified: Bool
    let providerIDs: [String]
}

/// Thin seam over `FirebaseAuth` so `AuthService`'s logic can be tested without a Firebase backend.
protocol AuthBackend: Sendable {
    var currentUser: AuthUserInfo? { get }
    func signIn(email: String, password: String) async throws
    func signOut() throws
    /// Creates the account, sets its display name and sends the verification email.
    func createUser(name: String, email: String, password: String) async throws
    func sendEmailVerification() async throws
    func reloadUser() async throws
    func sendPasswordReset(email: String) async throws
    /// Calls `handler` now and on every auth change; the returned closure removes the listener.
    func observe(_ handler: @escaping @Sendable (AuthUserInfo?) -> Void) -> @Sendable () -> Void
}

public final class AuthService: AuthServicing {

    private let backend: AuthBackend

    public convenience init() {
        self.init(backend: FirebaseAuthBackend())
    }

    init(backend: AuthBackend) {
        self.backend = backend
    }

    public func login(email: String, password: String) async throws {
        do {
            try await backend.signIn(email: email, password: password)
        } catch {
            throw Self.mapped(error, email: email)
        }
    }

    public func logout() throws {
        try backend.signOut()
    }

    public func register(name: String, email: String, password: String) async throws {
        do {
            try await backend.createUser(name: name, email: email, password: password)
        } catch {
            throw Self.mapped(error, email: email)
        }
    }

    public func sendEmailVerification() async throws {
        guard backend.currentUser != nil else { throw AuthServiceError.notSignedIn }
        try await backend.sendEmailVerification()
    }

    @discardableResult
    public func reloadAccount() async throws -> AuthAccount? {
        guard backend.currentUser != nil else { return nil }
        do {
            try await backend.reloadUser()
        } catch {
            // The account was deleted or disabled on the server; drop the cached session.
            if Self.isAccountGone(error) {
                try? backend.signOut()
                return nil
            }
            throw error
        }
        return Self.account(from: backend.currentUser)
    }

    static func isAccountGone(_ error: Error) -> Bool {
        #if os(Android)
        let description = String(describing: error)
        return ["InvalidUserException", "USER_NOT_FOUND", "USER_DISABLED", "USER_TOKEN_EXPIRED"].contains(where: description.contains)
        #else
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain else { return false }
        switch AuthErrorCode(rawValue: nsError.code) {
        case .userNotFound, .userDisabled, .userTokenExpired, .invalidUserToken: return true
        default: return false
        }
        #endif
    }

    public func sendPasswordReset(email: String) async throws {
        do {
            try await backend.sendPasswordReset(email: email)
        } catch {
            throw Self.mapped(error, email: email)
        }
    }

    public var currentAccount: AuthAccount? {
        Self.account(from: backend.currentUser)
    }

    public var accountStream: AsyncStream<AuthAccount?> {
        let backend = self.backend
        return AsyncStream { continuation in
            let remove = backend.observe { user in
                continuation.yield(Self.account(from: user))
            }
            continuation.onTermination = { _ in remove() }
        }
    }

    static func account(from user: AuthUserInfo?) -> AuthAccount? {
        guard let user else { return nil }
        // Accounts with no email sign-in (phone/Google) don't need email verification.
        let hasPassword = user.providerIDs.contains(EmailAuthProviderID)
        return AuthAccount(uid: user.uid, email: user.email, isEmailVerified: user.isEmailVerified || !hasPassword)
    }

    static func mapped(_ error: Error, email: String) -> Error {
        #if os(Android)
        return androidMapped(error)
        #else
        let nsError = error as NSError
        let code = nsError.domain == AuthErrorDomain ? AuthErrorCode(rawValue: nsError.code) : nil
        switch code {
        case .emailAlreadyInUse:
            return AuthServiceError.message("An account with this email already exists. Sign in instead.")
        case .wrongPassword, .invalidCredential:
            return AuthServiceError.message("Email or password is incorrect.")
        case .userNotFound:
            return AuthServiceError.message("No account found for this email.")
        case .weakPassword:
            return AuthServiceError.message("Use at least 6 characters for your password.")
        case .invalidEmail:
            return AuthServiceError.message("Enter a valid email address.")
        case .networkError:
            return AuthServiceError.message("No internet connection. Try again when you're online.")
        case .tooManyRequests:
            return AuthServiceError.message("Too many attempts. Wait a minute and try again.")
        default:
            return error
        }
        #endif
    }

    #if os(Android)
    /// Firebase's Java exceptions arrive as `SwiftJNI.ThrowableError` with no `AuthErrorDomain` code, so match
    /// on the exception class or message in its description instead.
    private static func androidMapped(_ error: Error) -> Error {
        let description = String(describing: error)
        logger.warning("Auth error: \(description)")
        let checks: [(needles: [String], mapped: Error)] = [
            (["UserCollisionException", "EMAIL_ALREADY_IN_USE"],
             AuthServiceError.message("An account with this email already exists. Sign in instead.")),
            (["WeakPasswordException"], AuthServiceError.message("Use at least 6 characters for your password.")),
            (["badly formatted", "INVALID_EMAIL"], AuthServiceError.message("Enter a valid email address.")),
            (["InvalidCredentialsException", "auth credential is incorrect", "WRONG_PASSWORD"],
             AuthServiceError.message("Email or password is incorrect.")),
            (["InvalidUserException", "USER_NOT_FOUND"], AuthServiceError.message("No account found for this email.")),
            (["FirebaseNetworkException"], AuthServiceError.message("No internet connection. Try again when you're online.")),
            (["TooManyRequestsException"], AuthServiceError.message("Too many attempts. Wait a minute and try again."))
        ]
        return checks.first { $0.needles.contains(where: description.contains) }?.mapped ?? error
    }
    #endif
}

private let logger = AppLogger(category: .auth)

// MARK: - Firebase adapter (SDK calls only, no logic)

#if os(Android)
// skip-firebase names the listener handle `AuthStateListener` and doesn't define the provider-id constant.
private typealias AuthStateDidChangeListenerHandle = AuthStateListener
private let EmailAuthProviderID = "password"
#endif

private struct SendableAuthHandle: @unchecked Sendable {
    let value: AuthStateDidChangeListenerHandle
}

struct FirebaseAuthBackend: AuthBackend {

    var currentUser: AuthUserInfo? { Self.info(Auth.auth().currentUser) }

    func signIn(email: String, password: String) async throws {
        try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func signOut() throws {
        try Auth.auth().signOut()
    }

    func createUser(name: String, email: String, password: String) async throws {
        let result = try await Auth.auth().createUser(withEmail: email, password: password)
        let change = result.user.createProfileChangeRequest()
        change.displayName = name
        try await change.commitChanges()
        try await result.user.sendEmailVerification()
    }

    func sendEmailVerification() async throws {
        try await Auth.auth().currentUser?.sendEmailVerification()
    }

    func reloadUser() async throws {
        try await Auth.auth().currentUser?.reload()
    }

    func sendPasswordReset(email: String) async throws {
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    func observe(_ handler: @escaping @Sendable (AuthUserInfo?) -> Void) -> @Sendable () -> Void {
        let handle = SendableAuthHandle(value: Auth.auth().addStateDidChangeListener { _, user in
            handler(Self.info(user))
        })
        return { Auth.auth().removeStateDidChangeListener(handle.value) }
    }

    private static func info(_ user: User?) -> AuthUserInfo? {
        user.map {
            AuthUserInfo(uid: $0.uid, email: $0.email, displayName: $0.displayName,
                         isEmailVerified: $0.isEmailVerified, providerIDs: $0.providerData.map(\.providerID))
        }
    }
}
