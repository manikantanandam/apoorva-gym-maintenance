import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// One card per billing cycle: the plan it is on, its offers, and the final price. Plan and offers are changed on the card.
struct PlanTimelineSection: View {
    @Environment(\.maniTheme) var theme
    let rows: [PlanTimelineRow]
    let currency: String
    let formatted: (Int) -> String
    let errorMessage: String?
    let onSetPlan: (PlanTimelineRow) -> Void
    /// Opens the plan sheet on the first unpaid cycle, set to replace every unpaid cycle from there.
    let onSetUnpaid: (PlanTimelineRow) -> Void
    let onPause: (PlanTimelineRow) -> Void
    let onAddOffer: (PlanTimelineRow) -> Void
    let onEditOffer: (MemberDiscount) -> Void
    let onRemoveOffer: (MemberDiscount) -> Void

    /// The offer whose tag was tapped, while its Edit / Remove choice is showing.
    @State var chosenOffer: MemberDiscount?

    var body: some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: ManiSpacing.sm) {
                GymHeading("Plan timeline")
                if let first = rows.first(where: { !$0.isLocked }) {
                    ManiChip("Set plan for unpaid months") { onSetUnpaid(first) }
                }
                ForEach(Array(PlanTimelineGroup.displayed(rows).reversed())) { group in
                    ManiCard { card(group) }
                }
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(theme.base.error)
                }
            }
            .confirmationDialog(chosenOffer.map { $0.label(currency: currency) + " · " + Self.range($0) } ?? "Offer",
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

    private func card(_ group: PlanTimelineGroup) -> some View {
        let row = group.first
        return VStack(alignment: .leading, spacing: ManiSpacing.md) {
            HStack(alignment: .firstTextBaseline) {
                if row.isPaused {
                    Text("Paused").font(.headline).foregroundStyle(theme.base.text)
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
            VStack(spacing: ManiSpacing.sm) {
                ForEach(Array(group.rows.reversed())) { line in
                    cycleLine(line)
                }
            }
            if let note = row.note {
                Text(note).font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
            if let open = group.firstOpen {
                if group.rows.contains(where: { $0.isLocked }) {
                    Text("Cycles with a payment are locked. Changes start from \(Self.dayText(open.startDate)).")
                        .font(.caption).foregroundStyle(theme.base.textSecondary)
                }
                HStack(spacing: ManiSpacing.sm) {
                    ManiChip(row.isPaused ? "Resume" : (row.hasPlan ? "Change plan" : "Set plan")) { onSetPlan(open) }
                    if !row.isPaused {
                        ManiChip("Pause") { onPause(open) }
                    }
                }
            } else {
                Text("Locked: every cycle here has a payment, so its plan and offers can't change.")
                    .font(.caption).foregroundStyle(theme.base.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One cycle inside a card, on its own panel: dates, price after offers, status, then its offers.
    private func cycleLine(_ line: PlanTimelineRow) -> some View {
        VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.dateRange(line)).font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
                    ManiStatusBadge(statusText(line), kind: statusKind(line))
                }
                Spacer()
                if !line.isPaused {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(formatted(line.charged)).font(.headline).foregroundStyle(theme.base.text)
                        if line.discount > 0 {
                            Text(formatted(line.gross)).font(.caption).strikethrough().foregroundStyle(theme.base.textSecondary)
                        }
                    }
                }
            }
            if !line.isPaused {
                offerTags(line)
            }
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

    /// The offers on this cycle as tags (tap to edit or remove), and a "+ Offer" that starts a new one on just this cycle.
    /// Offers can run over several cycles, so the tag shows its range; changing it changes every cycle it covers.
    @ViewBuilder
    private func offerTags(_ line: PlanTimelineRow) -> some View {
        if !line.offers.isEmpty || !line.isLocked {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ManiSpacing.sm) {
                    ForEach(line.offers) { offer in
                        ManiChip(offer.label(currency: currency) + " · " + Self.range(offer)) { chosenOffer = offer }
                    }
                    if !line.isLocked {
                        Button("+ Offer") { onAddOffer(line) }
                            .font(.footnote.weight(.semibold))
                    }
                }
            }
        }
    }

    private func statusText(_ row: PlanTimelineRow) -> String {
        if row.isUpcoming { return "Next cycle" }
        if row.isPaused { return "Paused" }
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

/// Picks one of the gym's plans, or a pause, from a cycle. It runs until the member's next plan entry, or, with
/// "all unpaid cycles", replaces the plan on every later unpaid cycle too. Resuming after a pause is an explicit pick.
struct SetPlanSheet: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    let memberId: String
    /// Cycles that can still change, oldest first.
    let rows: [PlanTimelineRow]
    let request: SetPlanRequest
    let onClose: () -> Void

    static let pausedId = "__paused__"

    @State var selectedPlanId = ""
    @State var fromMonth = ""
    @State var allUnpaid = false
    @State var reason = ""
    @State var isSaving = false

    private var isPause: Bool { selectedPlanId == Self.pausedId }
    private var chosenPlan: MembershipPlan? { viewModel.plans.activePlans.first { $0.id == selectedPlanId } }

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Set plan", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    GymSection("Plan") {
                        if viewModel.plans.activePlans.isEmpty {
                            Text("The gym has no plans yet. Add one in Gym details.").foregroundStyle(theme.base.textSecondary)
                        }
                        ForEach(viewModel.plans.activePlans) { plan in
                            option(id: plan.id, title: plan.name, detail: "\(plan.billingCycle.title) · \(viewModel.formatted(plan.fee.total))")
                        }
                        option(id: Self.pausedId, title: "No plan (paused)", detail: "Nothing is billed until a plan is picked again")
                    }
                    GymSection("Applies to") {
                        Picker("From", selection: $fromMonth) {
                            ForEach(rows) { row in
                                Text(PlanTimelineSection.dateRange(row)).tag(row.startMonth)
                            }
                        }
                        .foregroundStyle(theme.base.text)
                        HStack(spacing: ManiSpacing.sm) {
                            ManiChip("Until next change", isSelected: !allUnpaid) { allUnpaid = false }
                            ManiChip("All unpaid cycles", isSelected: allUnpaid) { allUnpaid = true }
                        }
                        ManiInputField(label: "Reason", text: $reason, placeholder: "Optional")
                        Text(summary).font(.footnote).foregroundStyle(theme.base.textSecondary)
                    }
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !selectedPlanId.isEmpty && !fromMonth.isEmpty && !isSaving) {
                        Task { await save() }
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            viewModel.errorMessage = nil
            fromMonth = request.row.startMonth
            allUnpaid = request.allUnpaid
            if request.pause { selectedPlanId = Self.pausedId }
        }
    }

    private func option(id: String, title: String, detail: String) -> some View {
        Button { selectedPlanId = id } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(title).foregroundStyle(theme.base.text)
                    Text(detail).font(.footnote).foregroundStyle(theme.base.textSecondary)
                }
                Spacer()
                if selectedPlanId == id { Image(systemName: "checkmark").foregroundStyle(theme.base.text) }
            }
        }
        .buttonStyle(.plain)
    }

    /// Says what Save will do, before it does it.
    private var summary: String {
        let from = PlanTimelineSection.monthText(fromMonth)
        let what = isPause ? "Paused" : (chosenPlan.map { "\($0.name) · \($0.billingCycle.title)" } ?? "The plan")
        let scope = allUnpaid ? "on every unpaid cycle from \(from)" : "from \(from) until the next plan change"
        return "\(what) \(scope). Cycles with a payment are never changed. Offers stay as they are."
    }

    private func save() async {
        isSaving = true
        let saved: Bool
        if allUnpaid {
            saved = await viewModel.setPlanForUnpaid(memberId: memberId, planId: isPause ? nil : selectedPlanId, fromMonth: fromMonth, reason: reason)
        } else if isPause {
            saved = await viewModel.pause(memberId: memberId, fromMonth: fromMonth, reason: reason)
        } else {
            saved = await viewModel.setPlan(memberId: memberId, planId: selectedPlanId, fromMonth: fromMonth, reason: reason)
        }
        isSaving = false
        if saved { onClose() }
    }
}
