import Foundation
import SkipFirebaseCore

/// Starts Firebase when this build has a config file for it. Without one (no Firebase project registered yet)
/// the app falls back to `FakeAuthService`, so it still runs instead of crashing in `Auth.auth()`.
public enum FirebaseBootstrap {
    /// Call once at launch, before anything touches Firebase.
    public static func configureIfAvailable() {
        FirebaseEnvironment.markActive(FirebaseEnvironment.selected)
        #if os(iOS) || os(macOS)
        // MainView can rebuild its container; configuring twice raises an exception.
        if FirebaseApp.app() == nil,
           let path = Bundle.main.path(forResource: plistName, ofType: "plist"),
           let options = FirebaseOptions(contentsOfFile: path) {
            FirebaseApp.configure(options: options)
        }
        #endif
        // Android: the google-services Gradle plugin initialises Firebase itself when google-services.json exists.
    }

    /// Debug builds start on the debug project unless the Profile tab switched them; release builds use production.
    private static var plistName: String {
        switch FirebaseEnvironment.selected {
        case .debug: "GoogleService-Info-debug"
        case .production: "GoogleService-Info-production"
        }
    }

    public static var isConfigured: Bool {
        FirebaseApp.app() != nil
    }
}
