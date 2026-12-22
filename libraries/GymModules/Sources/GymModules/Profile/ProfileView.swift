import SwiftUI
import GymModels
import GymServices
import ManiSwiftUIComponents

/// Account details, gym, appearance, sign out and, in debug builds, the Developer screen.
public struct ProfileView: View {
    @Environment(\.maniTheme) var theme
    let account: AuthAccount
    let onSignOut: () -> Void
    let makeDeveloperViewModel: () -> DeveloperSettingsViewModel
    let gymSetup: GymSetupViewModel
    let themeStore: ThemeStore
    let plans: PlansViewModel?
    let sync: MembersViewModel?
    @State var viewModel: DeveloperSettingsViewModel?
    @State var showingGym = false
    @State var showingAppearance = false

    public init(account: AuthAccount, onSignOut: @escaping () -> Void,
                gymSetup: GymSetupViewModel,
                themeStore: ThemeStore,
                plans: PlansViewModel? = nil,
                sync: MembersViewModel? = nil,
                makeDeveloperViewModel: @escaping () -> DeveloperSettingsViewModel) {
        self.gymSetup = gymSetup
        self.themeStore = themeStore
        self.plans = plans
        self.sync = sync
        self.account = account
        self.onSignOut = onSignOut
        self.makeDeveloperViewModel = makeDeveloperViewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Profile")
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    header
                    ManiCard(padding: 0) {
                        VStack(spacing: 0) {
                            if let gym = gymSetup.gym {
                                GymIconRow(icon: .store, title: gym.name, subtitle: "Gym details", action: { showingGym = true })
                            }
                            if let sync, sync.syncFromRemote != nil {
                                GymIconRow(icon: .sync, title: "Sync", subtitle: Self.syncSubtitle(sync),
                                           action: { Task { await sync.sync() } })
                            }
                            GymIconRow(icon: .palette, title: "Appearance",
                                       subtitle: "\(themeStore.preference.accent.title) · \(themeStore.preference.style.title)",
                                       action: { showingAppearance = true })
                            if FirebaseEnvironment.showsDeveloperTools {
                                GymIconRow(icon: .settings, title: "Developer settings",
                                           subtitle: FirebaseEnvironment.active.title,
                                           action: { viewModel = makeDeveloperViewModel() })
                            }
                        }
                    }
                    Button(action: onSignOut) {
                        Text("Sign out")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.base.error)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, ManiSpacing.md)
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .sheet(isPresented: $showingGym) {
            GymDetailsView(viewModel: gymSetup, canEdit: gymSetup.gym?.ownerUid == account.uid, plans: plans,
                           onClose: { showingGym = false })
        }
        .sheet(isPresented: $showingAppearance) {
            AppearanceView(store: themeStore, onClose: { showingAppearance = false })
        }
        .sheet(isPresented: Binding(get: { viewModel != nil }, set: { if !$0 { viewModel = nil } })) {
            if let viewModel {
                DeveloperSettingsView(viewModel: viewModel, onClose: { self.viewModel = nil })
            }
        }
    }

    /// What the Sync row says: working, failed (with the first error), the last success, or not yet.
    static func syncSubtitle(_ sync: MembersViewModel) -> String {
        if sync.isSyncing { return "Syncing…" }
        if let failure = sync.lastSyncFailures.first { return "Failed · \(failure) · Tap to retry" }
        guard let last = sync.lastSyncedAt else { return "Not synced yet · Tap to sync" }
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM, h:mm a"
        return "Up to date · \(formatter.string(from: last))"
    }

    private var header: some View {
        ManiCard {
            HStack(spacing: ManiSpacing.md) {
                ManiAvatar(initials: String((account.email ?? "?").prefix(1)).uppercased(), size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.email ?? "").font(.headline).foregroundStyle(theme.base.text)
                    Text(gymSetup.gym?.name ?? "No gym yet").font(.footnote).foregroundStyle(theme.base.textSecondary)
                }
                Spacer()
            }
        }
    }
}
