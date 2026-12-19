import Foundation
import SkipFuse
import Observation
import GymServices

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

    private let authService: AuthServicing

    public init(authService: AuthServicing) {
        self.authService = authService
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
                try await self.authService.register(name: self.name.trimmingCharacters(in: .whitespaces),
                                                    email: trimmedEmail, password: self.password)
            } else {
                try await self.authService.login(email: trimmedEmail, password: self.password)
            }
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
