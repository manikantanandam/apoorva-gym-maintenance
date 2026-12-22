import Foundation
import SkipFuse
import Observation
import GymModels
import GymRepository
import GymServices
import ManiLogger

private let logger = AppLogger(category: .ui)

@MainActor
@Observable
public final class MembersViewModel {
    public private(set) var members: [Member] = []
    public private(set) var isLoading = false
    public var errorMessage: String?
    public var searchText = ""
    /// The gym's currency, set by the app shell from `Gym.currency`.
    public var currency = "INR" {
        didSet {
            plans.currency = currency
            payments.currency = currency
            reports.currency = currency
        }
    }

    /// The gym's fee plans, offered when adding a member.
    public let plans: PlansViewModel
    /// The signed-in user's email, recorded on plan changes.
    public var changedBy: String?
    /// The gym's name, set by the app shell. Signs the reminder messages.
    public var gymName = ""
    /// Payments and dues, shown on the member detail screen and the Dues tab.
    public let payments: PaymentsViewModel
    /// Revenue and dues summaries for the Reports tab.
    public let reports: ReportsViewModel

    /// Brings the local database up to date with Firestore and returns how many rows changed. Set by the app shell;
    /// nil means this build doesn't sync.
    public var syncFromRemote: (@Sendable (Bool) async -> Int)?

    /// Lines like "members: <error>" for collections whose last sync failed. Set by the app shell.
    /// Set by the app shell; silent until then.
    public var analytics: AnalyticsServicing = NoOpAnalyticsService()
    public var syncFailures: (@Sendable () async -> [String])?
    public private(set) var isSyncing = false
    public private(set) var lastSyncedAt: Date?
    public private(set) var lastSyncFailures: [String] = []

    private let repository: any MemberRepositoryProtocol

    public init(repository: any MemberRepositoryProtocol, plans: PlansViewModel, payments: PaymentsViewModel, reports: ReportsViewModel) {
        self.repository = repository
        self.plans = plans
        self.payments = payments
        self.reports = reports
    }

    public enum Filter: String, CaseIterable {
        case all, active, inactive, owing

        var title: String {
            switch self {
            case .all: "All"
            case .active: "Active"
            case .inactive: "Inactive"
            case .owing: "Owes"
            }
        }
    }

    public var filter = Filter.all

    /// What `memberId` still owes, from the loaded dues. Zero when paid up or not loaded yet.
    func dueBalance(_ memberId: String) -> Int {
        max(reports.dueRows.first { $0.member.id == memberId }?.dues.balance ?? 0, 0)
    }

    /// Members matching the filter chip and the search text by name or phone.
    public var filteredMembers: [Member] {
        let byFilter: [Member]
        switch filter {
        case .all: byFilter = members
        case .active: byFilter = members.filter { $0.status == .active }
        case .inactive: byFilter = members.filter { $0.status == .inactive }
        case .owing: byFilter = members.filter { dueBalance($0.id) > 0 }
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return byFilter }
        return byFilter.filter { $0.name.lowercased().contains(query) || $0.phone.contains(query) }
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            members = try await repository.members()
        } catch {
            logger.error("Loading members failed: \(error.localizedDescription)")
            errorMessage = "Could not load members."
        }
    }

    /// Pulls what changed in Firestore (and uploads what's only local), then reloads every list if anything changed.
    public func sync(force: Bool = false) async {
        guard let syncFromRemote, !isSyncing else { return }
        isSyncing = true
        let changed = await syncFromRemote(force)
        lastSyncFailures = await syncFailures?() ?? []
        if lastSyncFailures.isEmpty { lastSyncedAt = Date() }
        isSyncing = false
        guard changed > 0 else { return }
        await plans.load()
        await load()
        await payments.load()
        await reports.load()
    }

    /// Puts the member on `planId` from the cycle starting in `fromMonth`. Returns true when saved, so the sheet can close.
    func setPlan(memberId: String, planId: String, fromMonth: String, reason: String) async -> Bool {
        await savePlan { try await self.repository.setPlan(memberId: memberId, planId: planId, fromMonth: fromMonth, reason: reason, changedBy: self.changedBy) }
    }

    /// Pauses the member from the cycle starting in `fromMonth`.
    func pause(memberId: String, fromMonth: String, reason: String) async -> Bool {
        await savePlan { try await self.repository.pause(memberId: memberId, fromMonth: fromMonth, reason: reason, changedBy: self.changedBy) }
    }

    /// Puts the member on `planId` (nil pauses) from `fromMonth` and on every later unpaid cycle.
    func setPlanForUnpaid(memberId: String, planId: String?, fromMonth: String, reason: String) async -> Bool {
        await savePlan { try await self.repository.setPlanForUnpaid(memberId: memberId, planId: planId, fromMonth: fromMonth, reason: reason, changedBy: self.changedBy) }
    }

    /// Saves every pick together. Returns true when saved, so the sheet can close.
    func applyPlans(memberId: String, picks: [PlanPick], reason: String) async -> Bool {
        await savePlan { try await self.repository.applyPlans(memberId: memberId, picks: picks, reason: reason, changedBy: self.changedBy) }
    }

    /// The timeline as it would be after `picks`, or nil when they can't be applied (the sheet keeps its last preview).
    func previewPlans(memberId: String, picks: [PlanPick]) async -> [PlanTimelineRow]? {
        try? await repository.previewPlans(memberId: memberId, picks: picks)
    }

    private func savePlan(_ work: () async throws -> Void) async -> Bool {
        errorMessage = nil
        do {
            try await work()
            await load()
            return true
        } catch MemberError.billPaid {
            errorMessage = "A payment sits inside that plan's length. Pick a later cycle or a shorter plan."
        } catch MemberError.invalidEffectiveMonth {
            errorMessage = "That isn't the start of a billing cycle."
        } catch MemberError.planNotFound {
            errorMessage = "That plan no longer exists."
        } catch MemberError.invalidCustomPeriod {
            errorMessage = "A custom period must end after the last day of the month it starts in, and needs an amount."
        } catch {
            logger.error("Setting the plan failed: \(error.localizedDescription)")
            errorMessage = "Could not save the plan."
        }
        return false
    }

    /// Returns true when the member was saved, so the caller can dismiss its form.
    func addMember(_ details: NewMember) async -> Bool {
        do {
            try await repository.addMember(details)
            analytics.log(.memberAdded)
            await load()
            return true
        } catch MemberError.nameRequired {
            errorMessage = "Enter the member's name."
            return false
        } catch MemberError.invalidFee {
            errorMessage = "Fees can't be negative."
            return false
        } catch {
            logger.error("Adding member failed: \(error.localizedDescription)")
            errorMessage = "Could not save the member."
            return false
        }
    }

    func updateMember(id: String, _ details: NewMember) async -> Bool {
        var details = details
        details.changedBy = changedBy
        do {
            try await repository.updateMember(id: id, details)
            await load()
            return true
        } catch MemberError.nameRequired {
            errorMessage = "Enter the member's name."
            return false
        } catch MemberError.invalidFee {
            errorMessage = "Fees can't be negative."
            return false
        } catch MemberError.billPaid {
            errorMessage = "That bill already has payments. Start the change from the next cycle, or delete its payments first."
            return false
        } catch MemberError.invalidEffectiveMonth {
            errorMessage = "Pick the start of a billing cycle."
            return false
        } catch {
            logger.error("Updating member failed: \(error.localizedDescription)")
            errorMessage = "Could not save the member."
            return false
        }
    }

    func setStatus(id: String, _ status: MemberStatus) async {
        do {
            try await repository.setStatus(id: id, status)
            await load()
        } catch {
            logger.error("Changing member status failed: \(error.localizedDescription)")
            errorMessage = "Could not update the member."
        }
    }

    /// "₹500" for INR, "500 USD" for other codes.
    func formatted(_ amount: Int) -> String {
        currency == "INR" ? "₹\(amount)" : "\(amount) \(currency)"
    }

    /// The member's plan history, oldest first, for the detail screen.
    func planHistory(memberId: String) async -> [MemberPlanHistory] {
        do {
            return try await repository.planHistory(memberId: memberId)
        } catch {
            logger.error("Loading plan history failed: \(error.localizedDescription)")
            return []
        }
    }

    func member(id: String) -> Member? {
        members.first { $0.id == id }
    }

    public func deleteMember(id: String) async {
        do {
            try await repository.deleteMember(id: id)
            await load()
        } catch {
            logger.error("Deleting member failed: \(error.localizedDescription)")
            errorMessage = "Could not delete the member."
        }
    }
}
