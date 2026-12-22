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

    /// Real Crashlytics and Analytics once Firebase is configured; silent stand-ins otherwise and in UI tests.
    public lazy var crashReportingService: any CrashReportingServicing =
        FirebaseBootstrap.isConfigured && !Self.isUITesting ? FirebaseCrashReportingService() : NoOpCrashReportingService()
    public lazy var analyticsService: any AnalyticsServicing =
        FirebaseBootstrap.isConfigured && !Self.isUITesting ? FirebaseAnalyticsService() : NoOpAnalyticsService()
    #if !os(Android)
    private var hangMonitor: AppHangMonitor?
    #endif

    /// nil when Firebase isn't configured (and in UI tests): local-only, nothing syncs.
    private lazy var firestoreStore: (any FirestoreStoring)? = FirebaseBootstrap.isConfigured && !Self.isUITesting ? FirebaseFirestoreStore() : nil
    private lazy var cursorStorage = SyncCursorStorage(database: database)

    private lazy var memberRemote = RecordSync<Member>(store: firestoreStore)
    private lazy var planRemote = RecordSync<MembershipPlan>(store: firestoreStore)
    private lazy var historyRemote = RecordSync<MemberPlanHistory>(store: firestoreStore)
    private lazy var paymentRemote = RecordSync<Payment>(store: firestoreStore)
    private lazy var discountRemote = RecordSync<MemberDiscount>(store: firestoreStore)
    private lazy var adjustmentRemote = RecordSync<MemberBillAdjustment>(store: firestoreStore)

    // One instance of each storage, so every local write goes through the hook that pushes it to Firestore.
    private lazy var memberStorage = MemberLocalStorage(database: database, onSave: { [remote = memberRemote] in remote.push($0) },
        remoteWrite: { [remote = memberRemote] in await remote.commit($0) })
    private lazy var planStorage = MembershipPlanLocalStorage(database: database, onSave: { [remote = planRemote] in remote.push($0) },
        remoteWrite: { [remote = planRemote] in await remote.commit($0) })
    private lazy var historyStorage = MemberPlanHistoryLocalStorage(database: database, onSave: { [remote = historyRemote] in remote.push($0) })
    private lazy var paymentStorage = PaymentLocalStorage(database: database, onSave: { [remote = paymentRemote] in remote.push($0) },
        remoteWrite: { [remote = paymentRemote] in await remote.commit($0) })
    private lazy var discountStorage = MemberDiscountLocalStorage(database: database, onSave: { [remote = discountRemote] in remote.push($0) },
        remoteWrite: { [remote = discountRemote] in await remote.commit($0) })
    private lazy var adjustmentStorage = MemberBillAdjustmentLocalStorage(database: database, onSave: { [remote = adjustmentRemote] in remote.push($0) },
        remoteWrite: { [remote = adjustmentRemote] in await remote.commit($0) })

    /// Keeps the local database equal to Firestore for one gym. Members first, since everything else refers to them.
    private func makeSyncEngine(gymId: String) -> SyncEngine {
        let database = database
        let cursors = cursorStorage
        return SyncEngine(collections: [
            RecordSyncer(remote: memberRemote, cursors: cursors, gymId: gymId,
                         localRecords: { try await database.allRecords(Member.self, gymId: gymId) },
                         applyRemote: { try await database.applyRemote($0) }),
            RecordSyncer(remote: planRemote, cursors: cursors, gymId: gymId,
                         localRecords: { try await database.allRecords(MembershipPlan.self, gymId: gymId) },
                         applyRemote: { try await database.applyRemote($0) }),
            RecordSyncer(remote: historyRemote, cursors: cursors, gymId: gymId,
                         localRecords: { try await database.allRecords(MemberPlanHistory.self, gymId: gymId) },
                         applyRemote: { try await database.applyRemote($0) }),
            RecordSyncer(remote: paymentRemote, cursors: cursors, gymId: gymId,
                         localRecords: { try await database.allRecords(Payment.self, gymId: gymId) },
                         applyRemote: { try await database.applyRemote($0) }),
            RecordSyncer(remote: discountRemote, cursors: cursors, gymId: gymId,
                         localRecords: { try await database.allRecords(MemberDiscount.self, gymId: gymId) },
                         applyRemote: { try await database.applyRemote($0) }),
            RecordSyncer(remote: adjustmentRemote, cursors: cursors, gymId: gymId,
                         localRecords: { try await database.allRecords(MemberBillAdjustment.self, gymId: gymId) },
                         applyRemote: { try await database.applyRemote($0) })
        ], crashReporting: crashReportingService, analytics: analyticsService)
    }

    /// Ties crash reports and analytics to the signed-in user and gym. Ids only: no names, emails or phone numbers.
    public func identify(uid: String?, gymId: String?) {
        crashReportingService.setUserId(uid)
        crashReportingService.setGymId(gymId)
        analyticsService.setUserId(uid)
    }

    private var membersViewModels: [String: MembersViewModel] = [:]

    /// One view model per gym, so switching tabs keeps the loaded list.
    public func membersViewModel(gymId: String, currency: String, gymName: String = "") -> MembersViewModel {
        if let existing = membersViewModels[gymId] {
            existing.currency = currency
            existing.gymName = gymName
            return existing
        }
        let repository = MemberRepository(
            storage: memberStorage,
            planStorage: planStorage,
            historyStorage: historyStorage,
            gymId: gymId,
            paymentStorage: paymentStorage,
            discountStorage: discountStorage,
            adjustmentStorage: adjustmentStorage
        )
        let paymentRepository = PaymentRepository(
            storage: paymentStorage,
            memberStorage: memberStorage,
            historyStorage: historyStorage,
            discountStorage: discountStorage,
            adjustmentStorage: adjustmentStorage,
            gymId: gymId
        )
        let paymentsViewModel = PaymentsViewModel(repository: paymentRepository)
        let reportsViewModel = ReportsViewModel(repository: paymentRepository)
        let plansViewModel = PlansViewModel(repository: MembershipPlanRepository(storage: planStorage, gymId: gymId))
        let viewModel = MembersViewModel(repository: repository, plans: plansViewModel, payments: paymentsViewModel, reports: reportsViewModel)
        viewModel.currency = currency
        viewModel.gymName = gymName
        let engine = makeSyncEngine(gymId: gymId)
        viewModel.syncFromRemote = { force in await engine.syncAll(force: force) }
        viewModel.analytics = analyticsService
        paymentsViewModel.analytics = analyticsService
        viewModel.syncFailures = { await engine.failures() }
        membersViewModels[gymId] = viewModel
        return viewModel
    }

    /// Real Firebase Auth once a Firebase config file is bundled. Only debug builds may fall back to an in-memory
    /// stand-in; a release build without Firebase stops here rather than run on fake accounts and local-only data.
    private lazy var usesFirebase: Bool = {
        if FirebaseBootstrap.isConfigured { return true }
        #if !DEBUG
        fatalError("Firebase is not configured in a release build. Check the bundled GoogleService-Info / google-services.json.")
        #else
        return false
        #endif
    }()

    public lazy var authService: any AuthServicing = {
        if usesFirebase { return AuthService() }
        logger.warning("Firebase is not configured; using FakeAuthService (\(FakeAuthService.validEmail) / \(FakeAuthService.validPassword))")
        return FakeAuthService()
    }()

    public lazy var userService: any UserServiceProtocol = usesFirebase ? UserService() : NoOpUserService()

    public lazy var gymService: any GymServiceProtocol = usesFirebase ? GymService() : LocalGymService()

    public lazy var gymSetupViewModel = GymSetupViewModel(gymService: gymService)
    public lazy var sessionViewModel = SessionViewModel(authService: authService)
    public lazy var loginViewModel: LoginViewModel = {
        let viewModel = LoginViewModel(authService: authService, userService: userService)
        viewModel.analytics = analyticsService
        return viewModel
    }()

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
        // Warnings ride along on crash reports; errors in most categories also become non-fatals.
        LogSinks.shared.add(CrashReportingLogSink(crashReportingService: crashReportingService))
        // Debug-project builds stay out of the production Analytics numbers.
        analyticsService.setAnalyticsCollectionEnabled(FirebaseEnvironment.active == .production)
        crashReportingService.setLaunchContext(appVersion: Self.appVersion, buildFlavor: FirebaseEnvironment.active.rawValue)
        #if !os(Android) && !DEBUG
        // Debug builds are excluded: a paused debugger looks like a hang.
        if !Self.isUITesting {
            let monitor = AppHangMonitor(crashReporting: crashReportingService, analytics: analyticsService)
            monitor.start()
            hangMonitor = monitor
        }
        #endif
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }
}
