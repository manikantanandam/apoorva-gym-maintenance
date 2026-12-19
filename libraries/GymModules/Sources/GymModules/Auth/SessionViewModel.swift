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

    /// Email verification is skipped for now; set to true to send unverified accounts to the verify screen.
    private let requiresEmailVerification: Bool

    public init(authService: AuthServicing, requiresEmailVerification: Bool = false) {
        self.authService = authService
        self.requiresEmailVerification = requiresEmailVerification
    }

    public func observe() async {
        for await account in authService.accountStream {
            guard let account else { phase = .signedOut; continue }
            phase = (account.isEmailVerified || !requiresEmailVerification) ? .signedIn(account) : .needsEmailVerification(account)
            // The cached session outlives a server-side account deletion; a reload signs it out if the account is gone.
            let service = authService
            Task { _ = try? await service.reloadAccount() }
        }
    }

    public func signOut() {
        try? authService.logout()
    }
}
