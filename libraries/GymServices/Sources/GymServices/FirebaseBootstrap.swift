import Foundation
import SkipFirebaseCore
import ManiLogger

private let logger = AppLogger(category: .auth)

/// Starts Firebase when this build has a config file for it. Without one (no Firebase project registered yet)
/// the app falls back to `FakeAuthService`, so it still runs instead of crashing in `Auth.auth()`.
public enum FirebaseBootstrap {
    /// Call once at launch, before anything touches Firebase.
    public static func configureIfAvailable() {
        let environment = resolvedEnvironment()
        FirebaseEnvironment.markActive(environment)
        #if os(iOS) || os(macOS)
        // MainView can rebuild its container; configuring twice raises an exception.
        if FirebaseApp.app() == nil {
            guard let path = Bundle.main.path(forResource: plistName(for: environment), ofType: "plist"),
                  let options = FirebaseOptions(contentsOfFile: path) else {
                logger.error("\(plistName(for: environment)).plist is missing from the app bundle or unreadable. Firebase not configured.")
                return
            }
            // A plist for another bundle ID makes Auth's redirect (e.g. Google sign-in) fail silently on a blank page.
            if let bundleID = Bundle.main.bundleIdentifier, options.bundleID != bundleID {
                logger.error("\(plistName(for: environment)).plist is for \(options.bundleID), but this app is \(bundleID). Firebase not configured; switch the environment in Developer settings.")
            } else {
                FirebaseApp.configure(options: options)
                logger.info("Firebase configured for \(options.projectID ?? "unknown project")")
            }
        }
        #endif
        // Android: the google-services Gradle plugin initialises Firebase itself when google-services.json exists.
    }

    /// The bundle ID is the source of truth: the debug app (`.debug` suffix) only ever talks to the debug project and
    /// the release app only to production, so a stale saved choice can't point one build at the other's data.
    private static func resolvedEnvironment() -> FirebaseEnvironment {
        let selected = FirebaseEnvironment.selected
        guard let bundleID = Bundle.main.bundleIdentifier else { return selected }
        let matching: FirebaseEnvironment = bundleID.hasSuffix(".debug") ? .debug : .production
        if matching != selected {
            logger.warning("Saved environment \(selected.title) doesn't match bundle \(bundleID); using \(matching.title).")
            FirebaseEnvironment.select(matching)
        }
        return matching
    }

    private static func plistName(for environment: FirebaseEnvironment) -> String {
        switch environment {
        case .debug: "GoogleService-Info-debug"
        case .production: "GoogleService-Info-production"
        }
    }

    public static var isConfigured: Bool {
        FirebaseApp.app() != nil
    }
}
