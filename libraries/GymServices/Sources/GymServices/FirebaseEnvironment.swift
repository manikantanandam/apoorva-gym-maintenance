import Foundation

/// Which Firebase project the app talks to. Release builds are always production. Debug builds on iOS can
/// switch; the choice is saved and applied on the next launch, because Firebase is configured once per launch.
/// Android picks its project through the build type (google-services.json), so it can't switch at runtime.
public enum FirebaseEnvironment: String, Sendable {
    case debug
    case production

    public var title: String { self == .debug ? "Debug" : "Production" }

    public var other: FirebaseEnvironment { self == .debug ? .production : .debug }

    public var firebaseProjectId: String { self == .debug ? "gym-maintenance-debug" : "gym-maintenance-prod" }

    private static let selectedKey = "firebaseEnvironment"
    private static let activeKey = "firebaseEnvironmentActive"

    public static var buildDefault: FirebaseEnvironment {
        #if DEBUG
        .debug
        #else
        .production
        #endif
    }

    /// Developer settings exist only in debug builds, so a release build never offers them.
    public static var showsDeveloperTools: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    public static var canSwitch: Bool {
        #if DEBUG && !os(Android)
        true
        #else
        false
        #endif
    }

    /// The environment the next launch will use.
    public static var selected: FirebaseEnvironment {
        guard canSwitch, let raw = UserDefaults.standard.string(forKey: selectedKey),
              let saved = FirebaseEnvironment(rawValue: raw) else { return buildDefault }
        return saved
    }

    /// The environment this launch is running on.
    public static var active: FirebaseEnvironment {
        guard let raw = UserDefaults.standard.string(forKey: activeKey),
              let current = FirebaseEnvironment(rawValue: raw) else { return buildDefault }
        return current
    }

    public static func select(_ environment: FirebaseEnvironment) {
        guard canSwitch else { return }
        UserDefaults.standard.set(environment.rawValue, forKey: selectedKey)
    }

    static func markActive(_ environment: FirebaseEnvironment) {
        UserDefaults.standard.set(environment.rawValue, forKey: activeKey)
    }
}
