import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// One card per billing cycle: the plan it is on, its offers, and the final price. Plan and offers are changed on the card.
struct PlanTimelineSection: View {
    @Environment(\.maniTheme) var theme
    let rows: [PlanTimelineRow]
    let currency: String
    let formatted: (Int) -> String
    let errorMessage: String?
    let onSetPlan: (PlanTimelineRow) -> Void
    /// Starts a discount on a plan card (and whether it is the plan running now).
    let onAddOffer: (PlanTimelineGroup, Bool) -> Void
    let onEditOffer: (MemberDiscount) -> Void
    let onRemoveOffer: (MemberDiscount) -> Void

    /// The offer whose tag was tapped, while its Edit / Remove choice is showing.
    @State var chosenOffer: MemberDiscount?

    var body: some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: ManiSpacing.sm) {
                HStack {
                    GymHeading("Plan timeline")
                    Spacer()
                    currentPlanActions
                }
                ForEach(Array(PlanTimelineGroup.displayed(rows).reversed())) { group in
                    ManiCard { card(group) }
                }
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(theme.base.error)
                }
            }
            .confirmationDialog(chosenOffer.map { $0.label(currency: currency) + " · " + Self.range($0) } ?? "Discount",
                                isPresented: Binding(get: { chosenOffer != nil }, set: { if !$0 { chosenOffer = nil } }), titleVisibility: .visible) {
                if let offer = chosenOffer {
                    // A change that would touch a paid cycle is refused by the repository, with a message.
                    Button("Edit") { onEditOffer(offer) }
                    Button("Remove", role: .destructive) { onRemoveOffer(offer) }
                    Button("Cancel", role: .cancel) {}
                }
            }
        }
    }

    /// Change plan (Set plan while there is none) for the current plan, at the right of the heading. They start from the current
    /// plan's first unpaid cycle; the plan sheet's From picker reaches any earlier unpaid cycle.
    @ViewBuilder
    private var currentPlanActions: some View {
        let current = PlanTimelineGroup.displayed(rows).last
        if let open = current?.firstOpen ?? rows.last(where: { !$0.isLocked }) {
            let paused = (current?.first.isPaused ?? false) || !(current?.first.hasPlan ?? true)
            ManiChip(paused ? "Set plan" : "Change plan") { onSetPlan(open) }
        }
    }

    private func card(_ group: PlanTimelineGroup) -> some View {
        let row = group.first
        return VStack(alignment: .leading, spacing: ManiSpacing.md) {
            HStack(alignment: .firstTextBaseline) {
                if row.isPaused {
                    Text("No plan").font(.headline).foregroundStyle(theme.base.text)
                } else if row.hasPlan {
                    Text(row.planName ?? "Custom").font(.headline).foregroundStyle(theme.base.text)
                } else {
                    Text("No plan set").font(.headline).foregroundStyle(theme.base.error)
                }
                Spacer()
                if row.hasPlan && !row.isPaused {
                    ManiStatusBadge(row.billingCycle.title, kind: .neutral)
                }
            }
            discountRow(group)
            VStack(spacing: ManiSpacing.sm) {
                if row.isPaused && group.rows.count > 1 {
                    pausedRunLine(group)
                } else {
                    ForEach(Array(group.rows.reversed())) { line in
                        cycleLine(line)
                    }
                }
            }
            if let note = row.note {
                Text(note).font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
            if group.isLocked {
                Text("Locked: every cycle here has a payment, so its plan and discounts can't change.")
                    .font(.caption).foregroundStyle(theme.base.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One cycle inside a card, on its own panel. Left: dates over the status badge. Right: final price over the struck
    /// original when discounted.
    private func cycleLine(_ line: PlanTimelineRow) -> some View {
        HStack(alignment: .top, spacing: ManiSpacing.sm) {
            VStack(alignment: .leading, spacing: ManiSpacing.sm) {
                Text(Self.dateRange(line)).font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
                ManiStatusBadge(statusText(line), kind: statusKind(line))
            }
            Spacer(minLength: ManiSpacing.sm)
            if !line.isPaused {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(formatted(line.charged)).font(.title3.weight(.bold)).foregroundStyle(theme.base.text)
                    if line.discount > 0 {
                        Text(formatted(line.gross)).font(.caption).strikethrough(color: theme.base.error).foregroundStyle(theme.base.error)
                    }
                }
            }
        }
        .padding(ManiSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.base.background.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// A run of paused cycles on one panel: nothing is billed, so there is no price or offers to show per cycle.
    private func pausedRunLine(_ group: PlanTimelineGroup) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Self.dayText(group.first.startDate) + " - " + Self.dayText(group.last.endDate))
                .font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
            Spacer()
            ManiStatusBadge("\(group.rows.count) cycles", kind: .neutral)
        }
        .padding(ManiSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.base.background.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func statusKind(_ row: PlanTimelineRow) -> ManiStatusKind {
        if row.isUpcoming || row.isPaused { return .neutral }
        return row.status == .paid ? .success : .warning
    }

    /// The plan's discounts as tags (tap to edit or remove) and one "+ Discount" for the whole card. Discounts are set on
    /// the plan, not on single cycles; one that was added per cycle earlier still shows here with its own range.
    @ViewBuilder
    private func discountRow(_ group: PlanTimelineGroup) -> some View {
        let canAdd = group.first.hasPlan && !group.first.isPaused && group.firstOpen != nil && group.offers.isEmpty
        if !group.offers.isEmpty || canAdd {
            let isCurrent = group.id == PlanTimelineGroup.displayed(rows).last?.id
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ManiSpacing.sm) {
                    ForEach(group.offers) { offer in
                        ManiChip(offer.label(currency: currency) + " · " + Self.range(offer)) { chosenOffer = offer }
                    }
                    if canAdd {
                        Button("+ Discount") { onAddOffer(group, isCurrent) }
                            .font(.footnote.weight(.semibold))
                    }
                }
            }
        }
    }

    private func statusText(_ row: PlanTimelineRow) -> String {
        if row.isUpcoming { return "Next cycle" }
        if row.isPaused { return "No plan" }
        switch row.status {
        case .paid: return "Paid"
        case .partial: return "Partly paid · \(formatted(row.balance)) due"
        case .unpaid: return "Unpaid"
        }
    }

    /// "Jan 2026 - Mar 2026", or "Jan 2026 onwards" while it is still running.
    static func range(_ discount: MemberDiscount) -> String {
        guard let to = discount.toMonth else { return "\(monthText(discount.fromMonth)) onwards" }
        return "\(monthText(discount.fromMonth)) - \(monthText(to))"
    }

    /// "15 Aug 2026 - 14 Nov 2026": the cycle's real first and last day, which follow the joining day.
    static func dateRange(_ row: PlanTimelineRow) -> String {
        dayText(row.startDate) + " - " + dayText(row.endDate)
    }

    static func dayText(_ epoch: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM yyyy"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: Date(timeIntervalSince1970: epoch))
    }

    static func monthText(_ key: String) -> String {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM"
        parser.timeZone = TimeZone(identifier: "UTC")
        guard let date = parser.date(from: key) else { return key }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: date)
    }
}

/// What the plan sheet opens on: the cycle, and whether it should replace every unpaid cycle from there.
struct SetPlanRequest: Identifiable {
    let row: PlanTimelineRow
    let allUnpaid: Bool
    var pause = false
    var id: String { row.id + (allUnpaid ? "-unpaid" : "") + (pause ? "-pause" : "") }
}

/// A plan picked for a cycle (nil pauses it) and how far it reaches.
struct PlanDraft: Equatable {
    var planId: String?
    var scope: PlanScope
    /// A custom period: its last day and amount. Then `planId` is nil and it isn't a pause.
    var customEnd: Double?
    var customAmount: Int?
    var key: String { customEnd != nil ? "custom" : (planId ?? "paused") }
}

/// Cycle-first plan editor: one panel per cycle that can still change, oldest first, each with a menu of the gym's
/// plans (or a pause), so the list stays the same length however many plans the gym has. Picks are drafts: after each
/// one the cycles are laid out again by the repository, so a longer or shorter plan shows the cycles it really makes.
/// Save applies all picks together.
struct SetPlanSheet: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    let memberId: String
    /// Every cycle as saved, oldest first; paid ones are locked and decide which plans a cycle can take.
    let rows: [PlanTimelineRow]
    let request: SetPlanRequest
    let onClose: () -> Void

    static let reasonSuggestions = ["Upgrade", "Downgrade", "Member request", "Fee change"]

    @State var drafts: [String: PlanDraft] = [:]
    /// The cycles after the drafts, from the repository. Starts as the saved ones.
    @State var shown: [PlanTimelineRow] = []
    @State var reason = ""
    @State var isSaving = false
    @State var confirming = false
    /// Paused runs opened up into one card per cycle, by the id of their first cycle.
    @State var expandedRuns: Set<String> = []
    /// The cycle a custom period is being set for.
    @State var customRow: PlanTimelineRow?

    private var lockedCount: Int { rows.filter { $0.isLocked }.count }
    private var openRows: [PlanTimelineRow] { (shown.isEmpty ? rows : shown).filter { !$0.isLocked } }

    private static func index(_ key: String) -> Int {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]) else { return 0 }
        return year * 12 + month - 1
    }

    private static func key(_ row: PlanTimelineRow) -> String {
        row.isPaused ? "paused" : (row.planId ?? "none")
    }

    private var picks: [PlanPick] {
        drafts.map { PlanPick(month: $0.key, planId: $0.value.planId, scope: $0.value.scope, customEnd: $0.value.customEnd, customAmount: $0.value.customAmount) }.sorted { $0.month < $1.month }
    }

    /// The saved cycle holding `month`, to say what a changed cycle was.
    private func saved(containing month: String) -> PlanTimelineRow? {
        rows.first { $0.startMonth <= month && month <= $0.lastMonth }
    }

    /// True when no saved cycle has the same start, plan and length.
    private func isChanged(_ row: PlanTimelineRow) -> Bool {
        !rows.contains { $0.startMonth == row.startMonth && Self.key($0) == Self.key(row) && $0.months == row.months }
    }

    private var changedRows: [PlanTimelineRow] { openRows.filter { isChanged($0) } }

    /// The first paid cycle after `row`, which caps how long a plan starting there can be.
    private func blocker(after row: PlanTimelineRow) -> PlanTimelineRow? {
        rows.first { $0.isLocked && Self.index($0.startMonth) > Self.index(row.startMonth) }
    }

    /// False when a plan of `months` months starting at `row` would run over a cycle that has a payment.
    private func fits(_ row: PlanTimelineRow, months: Int) -> Bool {
        let first = Self.index(row.startMonth)
        let last = first + max(months, 1) - 1
        return !rows.contains { $0.isLocked && Self.index($0.startMonth) <= last && first <= Self.index($0.lastMonth) }
    }

    private func plan(_ id: String?) -> MembershipPlan? {
        id.flatMap { id in viewModel.plans.activePlans.first { $0.id == id } }
    }

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Set plan", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: ManiSpacing.md) {
                        Text("Pick a plan for a cycle. It applies to that cycle and every unpaid cycle after it. Cycles above it stay as they are.")
                            .font(.footnote).foregroundStyle(theme.base.textSecondary)
                        if viewModel.plans.activePlans.isEmpty {
                            Text("The gym has no plans yet. Add one in Gym details.").foregroundStyle(theme.base.error)
                        }
                        if lockedCount > 0 {
                            Text("\(lockedCount) earlier \(lockedCount == 1 ? "cycle has" : "cycles have") a payment and can't change.")
                                .font(.footnote).foregroundStyle(theme.base.textSecondary)
                        }
                        ForEach(runs, id: \.first?.id) { run in
                            if run.count > 1 && !expandedRuns.contains(run[0].id), run[0].isPaused {
                                pausedRunPanel(run).id(run[0].id)
                            } else {
                                if run.count > 1, run[0].isPaused {
                                    Button("Show no-plan cycles together") { expandedRuns.remove(run[0].id) }
                                        .font(.footnote.weight(.semibold))
                                }
                                ForEach(run) { row in
                                    cyclePanel(row).id(row.id)
                                }
                            }
                        }
                        if !changedRows.isEmpty {
                            GymSection("Summary") { summaryBlock }
                            GymSection("Reason") {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: ManiSpacing.sm) {
                                        ForEach(Self.reasonSuggestions, id: \.self) { text in
                                            ManiChip(text, isSelected: reason == text) { reason = text }
                                        }
                                    }
                                }
                                ManiInputField(label: "Reason", text: $reason, placeholder: "Optional")
                            }
                        }
                        if let message = viewModel.errorMessage {
                            Text(message).foregroundStyle(theme.base.error)
                        }
                        Text("The last plan renews on its own: new cycles are billed on it until you change it.")
                            .font(.footnote).foregroundStyle(theme.base.textSecondary)
                        ManiButton("Save", isLoading: isSaving, isEnabled: !changedRows.isEmpty && !isSaving) {
                            if changedRows.count > 1 || drafts.values.contains(where: { $0.planId == nil }) { confirming = true } else { Task { await save() } }
                        }
                    }
                    .padding(ManiSpacing.lg)
                }
                .task {
                    viewModel.errorMessage = nil
                    if request.pause { drafts[request.row.id] = PlanDraft(planId: nil, scope: .allUnpaid) }
                    proxy.scrollTo(request.row.id, anchor: .top)
                }
                .task(id: picks.map { "\($0.month)|\($0.planId ?? "-")|\(String(describing: $0.scope))|\($0.customEnd ?? 0)|\($0.customAmount ?? 0)" }.joined(separator: ",")) {
                    await refresh()
                }
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .sheet(item: $customRow) { row in
            CustomPeriodSheet(row: row, viewModel: viewModel) { end, amount in
                drafts = drafts.filter { $0.key < row.id }
                drafts[row.id] = PlanDraft(planId: nil, scope: .allUnpaid, customEnd: end, customAmount: amount)
                customRow = nil
            } onCancel: { customRow = nil }
        }
        .confirmationDialog("Save \(changedRows.count) \(changedRows.count == 1 ? "change" : "changes")?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Save") { Task { await save() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Cycles with a payment are never changed.")
        }
    }

    /// Lays the cycles out again for the drafts. A draft whose cycle no longer starts anywhere (a longer plan above it
    /// swallowed it) is dropped.
    private func refresh() async {
        if picks.isEmpty { shown = rows; return }
        guard let after = await viewModel.previewPlans(memberId: memberId, picks: picks) else { return }
        shown = after
        let starts = Set(after.map { $0.startMonth })
        let kept = drafts.filter { starts.contains($0.key) }
        if kept.count != drafts.count { drafts = kept }
    }

    /// One cycle: dates and status, then the plan menu with what it was before when changed.
    private func cyclePanel(_ row: PlanTimelineRow) -> some View {
        let changed = isChanged(row)
        return ManiCard { VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(PlanTimelineSection.dateRange(row)).font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
                Spacer()
                if changed {
                    ManiStatusBadge("Changed", kind: .warning)
                } else if row.isUpcoming { ManiStatusBadge("Next cycle", kind: .neutral) }
            }
            planMenu(for: row, title: label(row), fee: viewModel.formatted(row.isPaused ? 0 : row.gross))
            if changed, let was = saved(containing: row.startMonth) {
                Text("Was \(label(was)) · \(viewModel.formatted(was.isPaused ? 0 : was.gross))")
                    .font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
            if let paid = blocker(after: row), let months = longestFit(row), months < 12 {
                Text("Plans longer than \(months) \(months == 1 ? "month" : "months") are greyed out: \(PlanTimelineSection.dayText(paid.startDate)) has a payment.")
                    .font(.caption).foregroundStyle(theme.base.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading) }
    }

    /// The plan menu for a cycle: every plan, a pause, and Undo when the cycle has a pick.
    private func planMenu(for row: PlanTimelineRow, title: String, fee: String) -> some View {
        Menu {
            ForEach(viewModel.plans.activePlans) { option in
                Button("\(option.name) · \(option.billingCycle.title) · \(viewModel.formatted(option.fee.total))") {
                    choose(planId: option.id, for: row)
                }
                .disabled(!fits(row, months: option.billingCycle.months))
            }
            Button("No plan") { choose(planId: nil, for: row) }
            Button("Custom period...") { customRow = row }
            if drafts[row.id] != nil {
                Button("Undo change") { drafts[row.id] = nil }
            }
        } label: {
            HStack {
                Text(title).foregroundStyle(theme.base.text)
                Spacer()
                Text(fee).font(.headline).foregroundStyle(theme.base.text)
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
            .padding(ManiSpacing.md)
            .background(theme.base.background.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    /// Consecutive paused cycles as one card: the run's whole date range, one menu (it acts on the first cycle, which
    /// covers the rest), and a way to open the cycles up to resume from a later one.
    private func pausedRunPanel(_ run: [PlanTimelineRow]) -> some View {
        let first = run[0]
        let last = run[run.count - 1]
        let was = run.compactMap { saved(containing: $0.startMonth) }.filter { !$0.isPaused }
        var names: [String] = []
        for row in was where !names.contains(label(row)) { names.append(label(row)) }
        return ManiCard { VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(PlanTimelineSection.dayText(first.startDate) + " - " + PlanTimelineSection.dayText(last.endDate))
                    .font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
                Spacer()
                if run.contains(where: { isChanged($0) }) { ManiStatusBadge("Changed", kind: .warning) }
            }
            planMenu(for: first, title: "No plan · \(run.count) cycles", fee: viewModel.formatted(0))
            if !names.isEmpty {
                Text("Was \(names.joined(separator: ", "))").font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
            Button("Show each cycle") { expandedRuns.insert(first.id) }
                .font(.footnote.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading) }
    }

    /// Open cycles in order, consecutive paused ones grouped so they can share a card.
    private var runs: [[PlanTimelineRow]] {
        var result: [[PlanTimelineRow]] = []
        for row in openRows {
            if row.isPaused, let last = result.last?.last, last.isPaused {
                result[result.count - 1].append(row)
            } else {
                result.append([row])
            }
        }
        return result
    }

    /// How many months a plan starting at `row` can run before it meets a paid cycle.
    private func longestFit(_ row: PlanTimelineRow) -> Int? {
        guard let paid = blocker(after: row) else { return nil }
        return Self.index(paid.startMonth) - Self.index(row.startMonth)
    }

    private func label(_ row: PlanTimelineRow) -> String {
        if row.isPaused { return "No plan" }
        return row.hasPlan ? "\(row.planName ?? "Custom") · \(row.billingCycle.title)" : "No plan set"
    }

    /// A pick covers its cycle and every unpaid cycle after it, so picks already made below it are dropped. Cycles above
    /// it are never touched.
    private func choose(planId: String?, for row: PlanTimelineRow) {
        drafts = drafts.filter { $0.key < row.id }
        drafts[row.id] = PlanDraft(planId: planId, scope: .allUnpaid)
    }

    /// Cycles changed, the fees on them before and after, and any offer that no longer fits.
    @ViewBuilder
    private var summaryBlock: some View {
        let rowsChanged = changedRows
        let next = rowsChanged.reduce(0) { $0 + ($1.isPaused ? 0 : $1.gross) }
        let before = rowsChanged.reduce(0) { total, row in
            total + (saved(containing: row.startMonth).map { $0.isPaused ? 0 : $0.gross } ?? 0)
        }
        VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            Text("\(rowsChanged.count) \(rowsChanged.count == 1 ? "cycle changes" : "cycles change")")
                .font(.headline).foregroundStyle(theme.base.text)
            Text("Billed on these cycles: \(viewModel.formatted(before)) now, \(viewModel.formatted(next)) after.")
                .font(.footnote).foregroundStyle(theme.base.textSecondary)
            if let warning = discountWarning(rowsChanged) {
                Text(warning).font(.footnote).foregroundStyle(theme.base.error)
            }
            Text("Discounts stay as they are.").font(.footnote).foregroundStyle(theme.base.textSecondary)
        }
    }

    /// A fixed or final-amount offer on a changed cycle that no longer makes sense against its new fee.
    private func discountWarning(_ changed: [PlanTimelineRow]) -> String? {
        for row in changed where !row.isPaused {
            let fee = row.gross
            for offer in row.offers {
                if (offer.kind == .amount && offer.value >= fee) || (offer.kind == .percent && offer.value >= 100) {
                    return "An offer on \(PlanTimelineSection.dateRange(row)) takes off the whole new fee. Check it after saving."
                }
                if offer.kind == .final && offer.value > fee {
                    return "A final-amount offer on \(PlanTimelineSection.dateRange(row)) is higher than the new fee. Check it after saving."
                }
            }
        }
        return nil
    }

    private func save() async {
        isSaving = true
        let done = await viewModel.applyPlans(memberId: memberId, picks: picks, reason: reason)
        isSaving = false
        if done { onClose() }
    }
}

/// A one-off period for a cycle, ending on a day the owner picks, with an amount (prorated from the cycle's fee by default).
/// The cycle after it starts the day after, which is how a member's billing day moves (16th to the 1st).
struct CustomPeriodSheet: View {
    @Environment(\.maniTheme) var theme
    let row: PlanTimelineRow
    let viewModel: MembersViewModel
    let onDone: (Double, Int) -> Void
    let onCancel: () -> Void

    @State var end = Date()
    @State var amount = ""
    /// The amount last filled in from the proration, so a new end date only replaces an amount the owner hasn't typed over.
    @State var autoAmount = ""

    private static let day = 86_400.0

    /// The picker works in local days; the repository counts UTC days, so a picked day goes over as UTC noon.
    private var endEpoch: Double {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: end)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        var noon = DateComponents(year: parts.year, month: parts.month, day: parts.day)
        noon.hour = 12
        return utc.date(from: noon)?.timeIntervalSince1970 ?? end.timeIntervalSince1970
    }

    private var days: Int { max(0, Int(((endEpoch - row.startDate) / Self.day).rounded()) + 1) }
    private var cycleDays: Int { max(1, Int(((row.endDate - row.startDate) / Self.day).rounded()) + 1) }
    private var prorated: Int { row.isPaused ? 0 : row.gross * days / cycleDays }
    /// The next cycle starts the day after the end, so the end must be in a later month than the start.
    private var isValid: Bool {
        DuesCalculator.customMonths(startMonth: row.startMonth, end: endEpoch) > 0 && Int(amount) != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ManiSpacing.md) {
                Text("Custom period").font(.title3.weight(.semibold)).foregroundStyle(theme.base.text)
                Text("Starts \(PlanTimelineSection.dayText(row.startDate)). The next cycle starts the day after it ends.")
                    .font(.footnote).foregroundStyle(theme.base.textSecondary)
                DatePicker("Ends on", selection: $end, displayedComponents: .date).foregroundStyle(theme.base.text)
                ManiInputField(label: "Amount", text: $amount, placeholder: "Amount")
                Text("Prorated: \(viewModel.formatted(prorated)) for \(days) of \(cycleDays) days. Change the amount to agree a fixed one, or 0 to waive.")
                    .font(.footnote).foregroundStyle(theme.base.textSecondary)
                if !isValid {
                    Text("It must end after the last day of \(row.startMonth), and needs an amount.")
                        .font(.footnote).foregroundStyle(theme.base.error)
                }
                ManiButton("Use this period", isEnabled: isValid) { onDone(endEpoch, Int(amount) ?? 0) }
                ManiChip("Cancel") { onCancel() }
            }   
            .padding(ManiSpacing.lg)
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            // Start with the last day of the month the period begins in, plus one day: the 1st of the next month.
            var utc = Calendar(identifier: .gregorian)
            utc.timeZone = TimeZone(identifier: "UTC") ?? .current
            let start = Date(timeIntervalSince1970: row.startDate)
            if let next = utc.date(byAdding: .month, value: 1, to: utc.date(from: utc.dateComponents([.year, .month], from: start)) ?? start) {
                let parts = utc.dateComponents([.year, .month, .day], from: next.addingTimeInterval(-Self.day))
                end = Calendar.current.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12)) ?? end
            }
            amount = String(prorated)
            autoAmount = amount
        }
        .onChange(of: end) { _, _ in
            if amount == autoAmount { amount = String(prorated); autoAmount = amount }
        }
    }
}
