import Foundation
import GymModels
import GymRepository
import GymStorage
import GymServices
import GymModules
import ManiLogger

private let logger = AppLogger(category: .storage)

/// Composition root. Dependencies are built lazily and passed down; there are no singletons.
@MainActor
public final class AppContainer {
    /// Placeholder until gym onboarding exists. Every record is scoped by this id.
    public static let localGymId = "local"

    public lazy var database: GymDatabase = {
        let directory = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory()
        do {
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            return try GymDatabase(filepath: "\(directory)/gym.sqlite")
        } catch {
            // Keep the app usable for this session; data will not persist.
            logger.error("Opening database failed, using in-memory: \(error.localizedDescription)")
            do {
                return try GymDatabase(filepath: ":memory:")
            } catch {
                fatalError("Cannot open any database: \(error.localizedDescription)")
            }
        }
    }()

    public lazy var memberRepository: any MemberRepositoryProtocol = MemberRepository(
        storage: MemberLocalStorage(database: database),
        gymId: AppContainer.localGymId
    )

    public lazy var membersViewModel = MembersViewModel(repository: memberRepository)

    /// Real Firebase Auth once a Firebase config file is bundled; otherwise an in-memory stand-in.
    public lazy var authService: any AuthServicing = {
        if FirebaseBootstrap.isConfigured { return AuthService() }
        logger.warning("Firebase is not configured; using FakeAuthService (\(FakeAuthService.validEmail) / \(FakeAuthService.validPassword))")
        return FakeAuthService()
    }()

    public lazy var userService: any UserServiceProtocol = FirebaseBootstrap.isConfigured ? UserService() : NoOpUserService()

    public lazy var sessionViewModel = SessionViewModel(authService: authService)
    public lazy var loginViewModel = LoginViewModel(authService: authService, userService: userService)

    public init() {
        FirebaseBootstrap.configureIfAvailable()
    }
}
