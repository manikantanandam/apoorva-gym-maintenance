import SwiftUI
import ManiSwiftUIComponents

/// A small heading above a card, the shape most screens are built from.
struct GymSection<Content: View>: View {
    @Environment(\.maniTheme) var theme
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            GymHeading(title)
            ManiCard {
                VStack(alignment: .leading, spacing: ManiSpacing.md) {
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// The small capitalised label above a card.
struct GymHeading: View {
    @Environment(\.maniTheme) var theme
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(theme.base.textSecondary)
            .padding(.horizontal, ManiSpacing.xs)
    }
}
