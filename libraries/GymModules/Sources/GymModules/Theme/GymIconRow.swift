import SwiftUI
import ManiSwiftUIComponents

/// A tappable row with an icon in a soft accent circle, a title, an optional subtitle and a chevron.
struct GymIconRow: View {
    @Environment(\.maniTheme) var theme
    let icon: ManiIconName
    let title: String
    let subtitle: String?
    let action: () -> Void

    init(icon: ManiIconName, title: String, subtitle: String? = nil, action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: ManiSpacing.md) {
                ZStack {
                    Circle().fill(theme.accent.accent.opacity(0.12))
                    IconView(icon, size: 18, color: theme.accent.accent)
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(theme.base.text)
                    if let subtitle {
                        Text(subtitle).font(.footnote).foregroundStyle(theme.base.textSecondary)
                    }
                }
                Spacer()
                IconView(.chevronRight, size: 14, color: theme.base.textSecondary)
            }
            .padding(.horizontal, ManiSpacing.lg)
            .padding(.vertical, ManiSpacing.md)
        }
    }
}
