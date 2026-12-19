import Foundation

/// The accent colour families, matching Apoorva's so the two apps feel related.
public enum AccentKey: String, Codable, Sendable, CaseIterable, Hashable {
    case ink, sage, plum, brass, rose, slate

    public var title: String {
        switch self {
        case .ink: "Indigo"
        case .sage: "Teal"
        case .plum: "Orchid"
        case .brass: "Gold"
        case .rose: "Rose"
        case .slate: "Slate"
        }
    }
}

/// Clean is light and airy; Bold uses stronger colour and weight.
public enum VisualStyle: String, Codable, Sendable, CaseIterable, Hashable {
    case clean, bold

    public var title: String {
        switch self {
        case .clean: "Clean"
        case .bold: "Bold"
        }
    }
}

public enum ColorSchemePreference: String, Codable, Sendable, CaseIterable, Hashable {
    case system, light, dark

    public var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

/// The user's appearance choices, kept on the device.
public struct ThemePreference: Codable, Sendable, Hashable {
    public var accent: AccentKey
    public var style: VisualStyle
    public var scheme: ColorSchemePreference

    public init(accent: AccentKey = .ink, style: VisualStyle = .clean, scheme: ColorSchemePreference = .system) {
        self.accent = accent
        self.style = style
        self.scheme = scheme
    }
}
