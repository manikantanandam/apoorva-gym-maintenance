import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// Email sign-in, with a toggle to create an account.
public struct LoginView: View {
    @Environment(\.maniTheme) var theme
    @Bindable var viewModel: LoginViewModel

    public init(viewModel: LoginViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ManiSpacing.md) {
                Text(viewModel.isRegistering ? "Create account" : "Sign in")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(theme.base.text)
                    .padding(.top, ManiSpacing.xl)
                if viewModel.isRegistering {
                    ManiInputField(label: "Name", text: $viewModel.name, placeholder: "Your name")
                }
                ManiInputField(label: "Email", text: $viewModel.email, placeholder: "you@gym.in", keyboard: .email)
                ManiInputField(label: "Password", text: $viewModel.password, isSecure: true)
                if !viewModel.isRegistering {
                    Button("Forgot password?") { viewModel.sendPasswordReset() }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                if let error = viewModel.errorMessage {
                    ManiNote(error, kind: .error)
                }
                if let info = viewModel.infoMessage {
                    ManiNote(info)
                }
                ManiButton(viewModel.isRegistering ? "Create account" : "Sign in",
                           isLoading: viewModel.isWorking, isEnabled: viewModel.canSubmit) {
                    viewModel.submit()
                }
                ManiButton("Continue with Google", isLoading: viewModel.isWorking) {
                    viewModel.signInWithGoogle()
                }
                Button(viewModel.isRegistering ? "Have an account? Sign in" : "No account? Create one") {
                    viewModel.toggleMode()
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, ManiSpacing.xl)
        }
        .background(theme.base.background.ignoresSafeArea())
    }
}

/// Shown after registering until the emailed link is tapped.
public struct VerifyEmailView: View {
    @Environment(\.maniTheme) var theme
    @Bindable var viewModel: LoginViewModel
    let email: String
    let onSignOut: () -> Void

    public init(viewModel: LoginViewModel, email: String, onSignOut: @escaping () -> Void) {
        self.viewModel = viewModel
        self.email = email
        self.onSignOut = onSignOut
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.md) {
            Text("Verify your email")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(theme.base.text)
            Text("We sent a link to \(email). Tap it, then come back here.")
                .foregroundStyle(theme.base.textSecondary)
            if let error = viewModel.errorMessage {
                ManiNote(error, kind: .error)
            }
            if let info = viewModel.infoMessage {
                ManiNote(info)
            }
            ManiButton("I've verified", isLoading: viewModel.isWorking) { viewModel.checkVerified() }
            Button("Resend link") { viewModel.resendVerification() }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
            Button("Use a different account", action: onSignOut)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
            Spacer()
        }
        .padding(ManiSpacing.xl)
        .background(theme.base.background.ignoresSafeArea())
    }
}
