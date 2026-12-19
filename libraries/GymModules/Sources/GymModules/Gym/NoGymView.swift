import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// Shown after sign-in when the user has no gyms yet. Creating one lets them into the app.
public struct NoGymView: View {
    @Environment(\.maniTheme) var theme
    @Bindable var viewModel: GymSetupViewModel
    let account: AuthAccount

    public init(viewModel: GymSetupViewModel, account: AuthAccount) {
        self.viewModel = viewModel
        self.account = account
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ManiSpacing.md) {
                Text("You don't have any gyms")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(theme.base.text)
                    .padding(.top, ManiSpacing.xl)
                Text("Create your gym to start adding members and payments.")
                    .foregroundStyle(theme.base.textSecondary)
                ManiInputField(label: "Gym name", text: $viewModel.gymName, placeholder: "e.g. Iron Works Fitness")
                if let error = viewModel.errorMessage {
                    ManiNote(error, kind: .error)
                }
                ManiButton("Create gym", isLoading: viewModel.isWorking, isEnabled: viewModel.canCreate) {
                    viewModel.createGym(for: account)
                }
            }
            .padding(.horizontal, ManiSpacing.xl)
        }
        .background(theme.base.background.ignoresSafeArea())
    }
}

/// Shown when the profile couldn't be loaded, so a flaky network doesn't look like "no gyms".
public struct GymLoadFailedView: View {
    @Environment(\.maniTheme) var theme
    let message: String
    let onRetry: () -> Void

    public init(message: String, onRetry: @escaping () -> Void) {
        self.message = message
        self.onRetry = onRetry
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.md) {
            Text("Couldn't load your gyms")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(theme.base.text)
            ManiNote(message, kind: .error)
            ManiButton("Try again", action: onRetry)
            Spacer()
        }
        .padding(ManiSpacing.xl)
        .background(theme.base.background.ignoresSafeArea())
    }
}
