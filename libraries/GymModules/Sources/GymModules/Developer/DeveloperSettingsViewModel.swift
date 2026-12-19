import Foundation
import SkipFuse
import Observation
import GymServices
import ManiLogger

private let logger = AppLogger(category: .app)

/// Backs the debug-only Developer screen: environment switch and clearing local data.
@MainActor
@Observable
public final class DeveloperSettingsViewModel {
    private let authService: AuthServicing
    private let clearLocalDatabaseAction: () async -> Void
    private let terminateAppAction: () -> Void

    /// Environment this launch runs on; a switch only takes effect after relaunch.
    public let activeEnvironment = FirebaseEnvironment.active
    public var pendingEnvironment = FirebaseEnvironment.active
    public var errorMessage: String?

    public init(authService: AuthServicing,
                clearLocalDatabase: @escaping () async -> Void,
                terminateApp: @escaping () -> Void) {
        self.authService = authService
        self.clearLocalDatabaseAction = clearLocalDatabase
        self.terminateAppAction = terminateApp
    }

    public var canSwitchEnvironment: Bool {
        FirebaseEnvironment.canSwitch && pendingEnvironment != activeEnvironment
    }

    /// Signs out, wipes local data so the two backends never mix, saves the choice, then closes the app.
    func confirmEnvironmentSwitch() async {
        guard canSwitchEnvironment else { return }
        logger.info("Switching environment \(activeEnvironment.title) -> \(pendingEnvironment.title)")
        do {
            try authService.logout()
            await clearLocalDatabaseAction()
            FirebaseEnvironment.select(pendingEnvironment)
            terminateAppAction()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Restarts afterwards so view models don't keep showing the cleared rows.
    func clearLocalDatabase() async {
        await clearLocalDatabaseAction()
        terminateAppAction()
    }
}
