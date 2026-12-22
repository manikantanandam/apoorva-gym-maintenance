import SwiftUI
import GymModels
import GymModules
import GymServices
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
        .maniTheme(from: container.themeStore)
        .task { await session.observe() }
        #if !os(Android)
        // SwiftUI apps don't get Firebase's URL swizzling, so the Google sign-in redirect must be forwarded by hand.
        .onOpenURL { url in AuthService.handleOpenURL(url) }
        #endif
    }
}

/// Signed-in shell. Home and Profile are always reachable; Home asks a user without a gym to create one first.
struct SignedInView: View {
    let container: AppContainer
    let account: AuthAccount
    @Environment(\.scenePhase) var scenePhase

    var body: some View {
        let setup = container.gymSetupViewModel
        TabView {
            home(setup)
                .tabItem { Label("Home", systemImage: "house") }
            membersTab(setup)
                .tabItem { Label("Members", systemImage: "person.2") }
            dues(setup)
                .tabItem { Label("Dues", systemImage: "indianrupeesign.circle") }
            reports(setup)
                .tabItem { Label("Reports", systemImage: "chart.bar") }
            ProfileView(account: account, onSignOut: { container.sessionViewModel.signOut() },
                        gymSetup: setup,
                        themeStore: container.themeStore,
                        plans: plansViewModel(setup),
                        sync: syncViewModel(setup),
                        makeDeveloperViewModel: { container.makeDeveloperSettingsViewModel() })
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
        }
        .task(id: account.uid) { await setup.load(for: account) }
        .task(id: "\(account.uid) \(syncTrigger(setup))") { container.identify(uid: account.uid, gymId: gymId(setup)) }
        // Once the gym is known, and again each time the app comes back to the foreground.
        .task(id: syncTrigger(setup)) { await syncNow(setup) }
    }

    private func gymId(_ setup: GymSetupViewModel) -> String? {
        guard case .ready(let gymIds) = setup.state else { return nil }
        return gymIds[0]
    }

    private func syncTrigger(_ setup: GymSetupViewModel) -> String {
        guard case .ready(let gymIds) = setup.state else { return "" }
        return "\(gymIds[0]) \(scenePhase == .active)"
    }

    private func syncNow(_ setup: GymSetupViewModel) async {
        guard scenePhase == .active, case .ready(let gymIds) = setup.state else { return }
        await container.membersViewModel(gymId: gymIds[0], currency: setup.currency, gymName: setup.gym?.name ?? "").sync()
    }

    /// Drives the Profile sync row; nil until a gym exists.
    private func syncViewModel(_ setup: GymSetupViewModel) -> MembersViewModel? {
        guard case .ready(let gymIds) = setup.state else { return nil }
        return container.membersViewModel(gymId: gymIds[0], currency: setup.currency, gymName: setup.gym?.name ?? "")
    }

    /// The gym's plans, shared with the Members tab; nil until a gym exists.
    private func plansViewModel(_ setup: GymSetupViewModel) -> PlansViewModel? {
        guard case .ready(let gymIds) = setup.state else { return nil }
        return container.membersViewModel(gymId: gymIds[0], currency: setup.currency, gymName: setup.gym?.name ?? "").plans
    }

    /// The Members tab needs a gym, so it stays empty until Home has one.
    @ViewBuilder
    private func membersTab(_ setup: GymSetupViewModel) -> some View {
        if case .ready(let gymIds) = setup.state {
            MembersView(viewModel: {
                let viewModel = container.membersViewModel(gymId: gymIds[0], currency: setup.currency, gymName: setup.gym?.name ?? "")
                viewModel.changedBy = account.email
                return viewModel
            }())
        } else {
            Text("Create or join a gym to see members.").foregroundStyle(.secondary)
        }
    }

    /// The Reports tab needs a gym, so it stays empty until Home has one.
    @ViewBuilder
    private func reports(_ setup: GymSetupViewModel) -> some View {
        if case .ready(let gymIds) = setup.state {
            let members = container.membersViewModel(gymId: gymIds[0], currency: setup.currency, gymName: setup.gym?.name ?? "")
            ReportsView(viewModel: members.reports)
        } else {
            Text("Create or join a gym to see reports.").foregroundStyle(.secondary)
        }
    }

    /// The Dues tab needs a gym, so it stays empty until Home has one.
    @ViewBuilder
    private func dues(_ setup: GymSetupViewModel) -> some View {
        if case .ready(let gymIds) = setup.state {
            let members = container.membersViewModel(gymId: gymIds[0], currency: setup.currency, gymName: setup.gym?.name ?? "")
            DuesView(viewModel: members.payments, membersViewModel: members)
        } else {
            Text("Create or join a gym to see dues.").foregroundStyle(.secondary)
        }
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
            HomeView(members: container.membersViewModel(gymId: gymIds[0], currency: setup.currency, gymName: setup.gym?.name ?? ""))
        }
    }
}
