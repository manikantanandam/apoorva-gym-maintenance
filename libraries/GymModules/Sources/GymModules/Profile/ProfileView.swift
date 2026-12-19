import SwiftUI
import GymModels
import GymServices
import ManiSwiftUIComponents

/// Account details, the Firebase environment switch (debug iOS builds only) and sign out.
public struct ProfileView: View {
    @Environment(\.maniTheme) var theme
    let account: AuthAccount
    let onSignOut: () -> Void
    @State var selected = FirebaseEnvironment.selected

    public init(account: AuthAccount, onSignOut: @escaping () -> Void) {
        self.account = account
        self.onSignOut = onSignOut
    }

    private var restartNeeded: Bool {
        selected != FirebaseEnvironment.active
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Profile")
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.md) {
                    row("Email", account.email ?? "")
                    row("Environment", FirebaseEnvironment.active.title)
                    if FirebaseEnvironment.canSwitch {
                        ManiButton("Switch to \(selected.other.title)") {
                            FirebaseEnvironment.select(selected.other)
                            selected = FirebaseEnvironment.selected
                        }
                        if restartNeeded {
                            ManiNote("Saved. Fully close and reopen the app to use the \(selected.title) project.")
                        }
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
