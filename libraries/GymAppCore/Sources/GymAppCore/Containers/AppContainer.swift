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
    /// UI tests launch with `-uiTesting`: no Firebase, fake auth, and a throwaway in-memory database.
    public static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")

    public lazy var database: GymDatabase = {
        if Self.isUITesting, let memory = try? GymDatabase(filepath: ":memory:") { return memory }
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

    /// The user's accent, Clean or Bold, and light or dark choice.
    public lazy var themeStore = ThemeStore()

    private lazy var memberSync: any MemberSyncing = FirebaseBootstrap.isConfigured ? MemberSyncService() : NoOpMemberSync()

    private var membersViewModels: [String: MembersViewModel] = [:]

    /// One view model per gym, so switching tabs keeps the loaded list.
    public func membersViewModel(gymId: String, currency: String, gymName: String = "") -> MembersViewModel {
        if let existing = membersViewModels[gymId] {
            existing.currency = currency
            existing.gymName = gymName
            return existing
        }
        let planStorage = MembershipPlanLocalStorage(database: database)
        let repository = MemberRepository(
            storage: MemberLocalStorage(database: database),
            planStorage: planStorage,
            historyStorage: MemberPlanHistoryLocalStorage(database: database),
            gymId: gymId,
            sync: memberSync,
            paymentStorage: PaymentLocalStorage(database: database),
            discountStorage: MemberDiscountLocalStorage(database: database),
            adjustmentStorage: MemberBillAdjustmentLocalStorage(database: database)
        )
        let paymentRepository = PaymentRepository(
            storage: PaymentLocalStorage(database: database),
            memberStorage: MemberLocalStorage(database: database),
            historyStorage: MemberPlanHistoryLocalStorage(database: database),
            discountStorage: MemberDiscountLocalStorage(database: database),
            adjustmentStorage: MemberBillAdjustmentLocalStorage(database: database),
            gymId: gymId
        )
        let paymentsViewModel = PaymentsViewModel(repository: paymentRepository)
        let reportsViewModel = ReportsViewModel(repository: paymentRepository)
        let plansViewModel = PlansViewModel(repository: MembershipPlanRepository(storage: planStorage, gymId: gymId))
        let viewModel = MembersViewModel(repository: repository, plans: plansViewModel, payments: paymentsViewModel, reports: reportsViewModel)
        viewModel.currency = currency
        viewModel.gymName = gymName
        membersViewModels[gymId] = viewModel
        return viewModel
    }

    /// Real Firebase Auth once a Firebase config file is bundled; otherwise an in-memory stand-in.
    public lazy var authService: any AuthServicing = {
        if FirebaseBootstrap.isConfigured { return AuthService() }
        logger.warning("Firebase is not configured; using FakeAuthService (\(FakeAuthService.validEmail) / \(FakeAuthService.validPassword))")
        return FakeAuthService()
    }()

    public lazy var userService: any UserServiceProtocol = FirebaseBootstrap.isConfigured ? UserService() : NoOpUserService()

    public lazy var gymService: any GymServiceProtocol = FirebaseBootstrap.isConfigured ? GymService() : LocalGymService()

    public lazy var gymSetupViewModel = GymSetupViewModel(gymService: gymService)
    public lazy var sessionViewModel = SessionViewModel(authService: authService)
    public lazy var loginViewModel = LoginViewModel(authService: authService, userService: userService)

    public func makeDeveloperSettingsViewModel() -> DeveloperSettingsViewModel {
        DeveloperSettingsViewModel(
            authService: authService,
            clearLocalDatabase: { [database] in
                do { try await database.clearAllLocalData() } catch { logger.error("Clearing local data failed: \(error.localizedDescription)") }
            },
            terminateApp: { exit(0) }
        )
    }

    public init() {
        if !Self.isUITesting { FirebaseBootstrap.configureIfAvailable() }
    }
}
