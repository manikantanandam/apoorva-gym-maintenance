import ManiSwiftUIComponents
import SkipFuse
import SwiftUI
import Observation
import GymModels

/// Owns the app's resolved theme (accent, Clean or Bold, and light or dark) and the user's saved choice.
@MainActor
@Observable
public final class ThemeStore {
    public private(set) var preference: ThemePreference
    public private(set) var theme: any ManiTheme
    public private(set) var style: ManiStyle

    private static let key = "gym.theme"

    public init() {
        let saved = Self.load()
        self.preference = saved
        self.theme = Self.maniTheme(for: saved.accent, style: saved.style)
        self.style = saved.style == .bold ? .bold : .clean
    }

    /// SwiftUI colour scheme override, nil to follow the system.
    public var colorScheme: ColorScheme? {
        switch preference.scheme {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    public func update(_ change: (inout ThemePreference) -> Void) {
        change(&preference)
        theme = Self.maniTheme(for: preference.accent, style: preference.style)
        style = preference.style == .bold ? .bold : .clean
        if let data = try? JSONEncoder().encode(preference) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    private static func load() -> ThemePreference {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(ThemePreference.self, from: data) else {
            return ThemePreference()
        }
        return decoded
    }

    public static func maniTheme(for accent: AccentKey, style: VisualStyle) -> ManiAccentTheme {
        switch (accent, style) {
        case (.ink, .clean): .apoorvaInk
        case (.ink, .bold): .boldIndigo
        case (.sage, .clean): .kiranaSage
        case (.sage, .bold): .boldTeal
        case (.plum, .clean): .fancyPlum
        case (.plum, .bold): .boldOrchid
        case (.brass, .clean): .jewelleryBrass
        case (.brass, .bold): .boldGold
        case (.rose, .clean): .parlourRose
        case (.rose, .bold): .boldRose
        case (.slate, _):
            ManiAccentTheme(name: "Slate",
                            lightAccent: ManiAccentColors(accent: Color(red: 51 / 255, green: 65 / 255, blue: 85 / 255), on: .white),
                            darkAccent: ManiAccentColors(accent: Color(red: 148 / 255, green: 163 / 255, blue: 184 / 255),
                                                         on: Color(red: 15 / 255, green: 23 / 255, blue: 42 / 255)))
        }
    }

    /// Swatch colour shown in the accent picker.
    public static func swatchColor(for accent: AccentKey) -> Color {
        maniTheme(for: accent, style: .clean).accentColors(for: .light).accent
    }
}

public extension View {
    /// Applies the store's current theme at the app root.
    func maniTheme(from store: ThemeStore) -> some View {
        maniThemeErased(store.theme, style: store.style)
            .preferredColorScheme(store.colorScheme)
            .tint(store.theme.accentColors(for: .light).accent)
    }
}
