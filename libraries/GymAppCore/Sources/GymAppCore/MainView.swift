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
            case .signedIn:
                MembersView(viewModel: container.membersViewModel, onSignOut: { session.signOut() })
            }
        }
        .maniTheme(.apoorvaInk)
        .task { await session.observe() }
    }
}
