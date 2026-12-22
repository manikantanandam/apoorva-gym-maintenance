import Foundation
import SkipFuse
import Observation
import GymModels
import GymServices
import ManiLogger

private let logger = AppLogger(category: .auth)

/// Email sign-in and registration. On success the session stream moves the app forward on its own.
@MainActor
@Observable
public final class LoginViewModel {
    var name = ""
    var email = ""
    var password = ""
    var isRegistering = false
    var isWorking = false
    var errorMessage: String?
    var infoMessage: String?

    /// Set by the app shell; silent until then.
    public var analytics: AnalyticsServicing = NoOpAnalyticsService()
    private let authService: AuthServicing
    private let userService: UserServiceProtocol

    public init(authService: AuthServicing, userService: UserServiceProtocol) {
        self.authService = authService
        self.userService = userService
    }

    var isEmailValid: Bool {
        let trimmed = email.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("@") && trimmed.contains(".") && trimmed.count >= 5
    }

    var canSubmit: Bool {
        if isRegistering {
            return !name.trimmingCharacters(in: .whitespaces).isEmpty && isEmailValid && password.count >= 6
        }
        return isEmailValid && !password.isEmpty
    }

    func submit() {
        guard canSubmit else { return }
        let trimmedEmail = email.trimmingCharacters(in: .whitespaces)
        run {
            if self.isRegistering {
                let trimmedName = self.name.trimmingCharacters(in: .whitespaces)
                try await self.authService.register(name: trimmedName, email: trimmedEmail, password: self.password)
                await self.createProfile(name: trimmedName)
                self.analytics.log(.signIn(method: "password", isNewAccount: true))
            } else {
                try await self.authService.login(email: trimmedEmail, password: self.password)
                self.analytics.log(.signIn(method: "password", isNewAccount: false))
            }
        }
    }

    func signInWithGoogle() {
        run {
            let isNew = try await self.authService.signInWithGoogle()
            if isNew {
                let name = self.authService.currentAccount?.email?.components(separatedBy: "@").first ?? "Owner"
                await self.createProfile(name: name)
            }
            self.analytics.log(.signIn(method: "google", isNewAccount: isNew))
        }
    }

    /// The account already exists at this point, so a failed profile write is logged, not shown. It's a merge write,
    /// so it can be repeated later.
    private func createProfile(name: String) async {
        guard let account = authService.currentAccount else { return }
        do {
            try await userService.createProfile(for: account, name: name, role: .standard)
        } catch {
            logger.error("Creating users/\(account.uid) failed: \(error.localizedDescription)")
        }
    }

    func sendPasswordReset() {
        guard isEmailValid else {
            errorMessage = "Enter the email you signed up with."
            return
        }
        run {
            try await self.authService.sendPasswordReset(email: self.email.trimmingCharacters(in: .whitespaces))
            self.infoMessage = "Check your inbox for a reset link."
        }
    }

    func toggleMode() {
        isRegistering.toggle()
        errorMessage = nil
        infoMessage = nil
    }

    func resendVerification() {
        run {
            try await self.authService.sendEmailVerification()
            self.infoMessage = "We sent a new link."
        }
    }

    func checkVerified() {
        run {
            let verified = try await self.authService.reloadAccount()?.isEmailVerified ?? false
            if !verified { self.infoMessage = "Not verified yet. Tap the link in your email, then try again." }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        errorMessage = nil
        infoMessage = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await work()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
