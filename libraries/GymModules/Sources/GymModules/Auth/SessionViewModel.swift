import Foundation
import SkipFuse
import Observation
import GymModels
import GymServices

public enum SessionPhase: Equatable {
    /// Waiting for the first auth state from Firebase.
    case loading
    case signedOut
    case needsEmailVerification(AuthAccount)
    case signedIn(AuthAccount)
}

/// Follows the auth stream and tells the root view which screen to show.
@MainActor
@Observable
public final class SessionViewModel {
    public private(set) var phase: SessionPhase = .loading

    private let authService: AuthServicing

    public init(authService: AuthServicing) {
        self.authService = authService
    }

    public func observe() async {
        for await account in authService.accountStream {
            guard let account else { phase = .signedOut; continue }
            phase = account.isEmailVerified ? .signedIn(account) : .needsEmailVerification(account)
        }
    }

    public func signOut() {
        try? authService.logout()
    }
}
