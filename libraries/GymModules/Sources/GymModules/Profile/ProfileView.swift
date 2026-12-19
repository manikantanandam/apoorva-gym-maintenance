import SwiftUI
import GymModels
import GymServices
import ManiSwiftUIComponents

/// Account details, sign out and, in debug builds, the Developer screen.
public struct ProfileView: View {
    @Environment(\.maniTheme) var theme
    let account: AuthAccount
    let onSignOut: () -> Void
    let makeDeveloperViewModel: () -> DeveloperSettingsViewModel
    let gymSetup: GymSetupViewModel
    @State var viewModel: DeveloperSettingsViewModel?
    @State var showingGym = false

    public init(account: AuthAccount, onSignOut: @escaping () -> Void,
                gymSetup: GymSetupViewModel,
                makeDeveloperViewModel: @escaping () -> DeveloperSettingsViewModel) {
        self.gymSetup = gymSetup
        self.account = account
        self.onSignOut = onSignOut
        self.makeDeveloperViewModel = makeDeveloperViewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Profile")
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.md) {
                    row("Email", account.email ?? "")
                    row("Environment", FirebaseEnvironment.active.title)
                    if let gym = gymSetup.gym {
                        row("Gym", gym.name)
                        ManiButton("Gym details") { showingGym = true }
                    }
                    if FirebaseEnvironment.showsDeveloperTools {
                        ManiButton("Developer settings") { viewModel = makeDeveloperViewModel() }
                    }
                    Button("Sign out", action: onSignOut)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.top, ManiSpacing.md)
                }
                .padding(ManiSpacing.xl)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .sheet(isPresented: $showingGym) {
            GymDetailsView(viewModel: gymSetup, canEdit: gymSetup.gym?.ownerUid == account.uid,
                           onClose: { showingGym = false })
        }
        .sheet(isPresented: Binding(get: { viewModel != nil }, set: { if !$0 { viewModel = nil } })) {
            if let viewModel {
                DeveloperSettingsView(viewModel: viewModel, onClose: { self.viewModel = nil })
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(theme.base.textSecondary)
            Text(value)
                .foregroundStyle(theme.base.text)
        }
    }
}
