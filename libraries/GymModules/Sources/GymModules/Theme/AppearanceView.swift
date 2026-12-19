import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// Pick an accent colour, Clean or Bold, and light or dark. Changes apply immediately and are remembered.
public struct AppearanceView: View {
    @Environment(\.maniTheme) var theme
    let store: ThemeStore
    let onClose: () -> Void

    public init(store: ThemeStore, onClose: @escaping () -> Void) {
        self.store = store
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Appearance", leading: {
                Button("Done", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    preview
                    GymSection("Colour") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: ManiSpacing.md)], spacing: ManiSpacing.md) {
                            ForEach(AccentKey.allCases, id: \.self) { accent in
                                swatch(accent)
                            }
                        }
                    }
                    GymSection("Style") {
                        ManiSegmentedControl(
                            selection: Binding(get: { store.preference.style }, set: { value in store.update { $0.style = value } }),
                            options: VisualStyle.allCases.map { (value: $0, title: $0.title) }
                        )
                    }
                    GymSection("Mode") {
                        ManiSegmentedControl(
                            selection: Binding(get: { store.preference.scheme }, set: { value in store.update { $0.scheme = value } }),
                            options: ColorSchemePreference.allCases.map { (value: $0, title: $0.title) }
                        )
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
    }

    /// A small sample so the choice is visible before leaving the screen.
    private var preview: some View {
        ManiCard {
            VStack(alignment: .leading, spacing: ManiSpacing.sm) {
                HStack {
                    ManiAvatar(initials: "AB")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Asha Bhat").font(.headline).foregroundStyle(theme.base.text)
                        Text("Monthly plan").font(.footnote).foregroundStyle(theme.base.textSecondary)
                    }
                    Spacer()
                    ManiStatusBadge("Paid", kind: .success)
                }
                ManiButton("Record payment") {}
            }
        }
    }

    private func swatch(_ accent: AccentKey) -> some View {
        let selected = store.preference.accent == accent
        return Button { store.update { $0.accent = accent } } label: {
            VStack(spacing: ManiSpacing.xs) {
                Circle()
                    .fill(ThemeStore.swatchColor(for: accent))
                    .frame(width: 44, height: 44)
                    .overlay(Circle().stroke(theme.base.text, lineWidth: selected ? 3 : 0).padding(-4))
                Text(accent.title).font(.footnote).foregroundStyle(theme.base.text)
            }
            .frame(maxWidth: .infinity)
        }
    }
}
