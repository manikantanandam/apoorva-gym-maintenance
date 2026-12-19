import SwiftUI
import GymModels
import GymModules
import ManiSwiftUIComponents

/// The app's root view. Shows the screen for the current auth state; tabs for the other modules are added as they are built.
public struct MainView: View {
    @State var container = AppContainer()

    public init() {}

    public var body: some View {
        let session = container.sessionViewModel
        Group {
            switch session.phase {
            case .loading:
                ProgressView()
            case .signedOut:
                LoginView(viewModel: container.loginViewModel)
            case .needsEmailVerification(let account):
                VerifyEmailView(viewModel: container.loginViewModel, email: account.email ?? "",
                                onSignOut: { session.signOut() })
            case .signedIn(let account):
                SignedInView(container: container, account: account)
            }
        }
        .maniTheme(.apoorvaInk)
        .task { await session.observe() }
    }
}

/// Signed-in shell. Home and Profile are always reachable; Home asks a user without a gym to create one first.
struct SignedInView: View {
    let container: AppContainer
    let account: AuthAccount

    var body: some View {
        let setup = container.gymSetupViewModel
        TabView {
            home(setup)
                .tabItem { Label("Home", systemImage: "house") }
            ProfileView(account: account, onSignOut: { container.sessionViewModel.signOut() },
                        gymSetup: setup,
                        makeDeveloperViewModel: { container.makeDeveloperSettingsViewModel() })
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
        }
        .task(id: account.uid) { await setup.load(for: account) }
    }

    @ViewBuilder
    private func home(_ setup: GymSetupViewModel) -> some View {
        switch setup.state {
        case .loading:
            ProgressView()
        case .needsGym:
            NoGymView(viewModel: setup, account: account)
        case .failed(let message):
            GymLoadFailedView(message: message, onRetry: { Task { await setup.load(for: account) } })
        case .ready(let gymIds):
            MembersView(viewModel: container.membersViewModel(gymId: gymIds[0], currency: setup.currency))
        }
    }
}
