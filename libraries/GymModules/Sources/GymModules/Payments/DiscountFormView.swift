import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// The plan card a discount is for: the plan and the cycles it covers, from the member's timeline.
struct PlanDiscountCard {
    var planName: String
    var billingCycle: BillingCycle
    /// Oldest first.
    var rows: [PlanTimelineRow]
    /// True for the plan running now: a new discount then runs on with it, with no end.
    var isCurrent: Bool

    init(group: PlanTimelineGroup, isCurrent: Bool) {
        self.planName = group.first.planName ?? "Custom"
        self.billingCycle = group.first.billingCycle
        self.rows = group.rows
        self.isCurrent = isCurrent
    }
}

/// Gives a member a discount on one of their plans. It covers every unpaid cycle of the plan card, so there are no cycles
/// to pick: the form lists the cycles it reaches, and the first one's bill as it becomes.
struct DiscountFormView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let member: Member
    let card: PlanDiscountCard
    /// The discount being edited, or nil for a fresh one. Editing is also how a discount is ended or resumed.
    let editing: MemberDiscount?
    let onClose: () -> Void

    @State var kind = DiscountKind.final
    @State var value = ""
    @State var choices: [CycleChoice] = []
    @State var existing: [MemberDiscount] = []
    @State var note = ""
    @State var splitByService = false
    @State var cardio = ""
    @State var strength = ""
    @State var personal = ""
    @State var isSaving = false
    /// The last cycle that gets the discount, by row id. Nil: it runs on for as long as the plan does.
    @State var lastRowId: String?

    init(viewModel: PaymentsViewModel, member: Member, card: PlanDiscountCard, editing: MemberDiscount?, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.member = member
        self.card = card
        self.editing = editing
        self.onClose = onClose
        // Fill the form from the discount being edited right away, not after the cycles load, so nothing is lost.
        _kind = State(initialValue: editing?.kind ?? .final)
        _value = State(initialValue: editing.map { String($0.value) } ?? "")
        _note = State(initialValue: editing?.note ?? "")
        _splitByService = State(initialValue: editing?.split != nil)
        _lastRowId = State(initialValue: Self.initialLast(card: card, editing: editing))
        _cardio = State(initialValue: Self.text(editing?.split?.cardio))
        _strength = State(initialValue: Self.text(editing?.split?.strength))
        _personal = State(initialValue: Self.text(editing?.split?.personal))
    }

    /// A new discount on the running plan has no end; on an earlier plan it ends with the card. An edited one keeps its end.
    private static func initialLast(card: PlanDiscountCard, editing: MemberDiscount?) -> String? {
        if let editing {
            guard let to = editing.toMonth else { return nil }
            return card.rows.first { $0.startMonth <= to && to <= $0.lastMonth }?.id
        }
        if card.isCurrent { return nil }
        return card.rows.last { !$0.isLocked }?.id
    }

    private static func text(_ amount: Int?) -> String {
        guard let amount, amount != 0 else { return "" }
        return String(amount)
    }

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: editing == nil ? "Add discount" : "Edit discount", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    planSection
                    GymSection("Discount") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: ManiSpacing.sm) {
                                ForEach(Self.kindOrder, id: \.self) { option in
                                    ManiChip(option.title, isSelected: kind == option) { select(option) }
                                }
                            }
                        }
                        if kind != .percent && splitByService {
                            ManiInputField(label: serviceLabel("Cardio"), text: $cardio, placeholder: "0", keyboard: .number, submitKind: .next)
                            ManiInputField(label: serviceLabel("Strength"), text: $strength, placeholder: "0", keyboard: .number, submitKind: .next)
                            ManiInputField(label: serviceLabel("Personal training"), text: $personal, placeholder: "0", keyboard: .number, submitKind: .next)
                            HStack {
                                Text(kind == .final ? "Final amount each cycle" : "Total off each cycle").fontWeight(.semibold)
                                Spacer()
                                Text(viewModel.formatted(splitTotal)).fontWeight(.semibold)
                            }
                            .foregroundStyle(theme.base.text)
                        } else {
                            if kind == .percent {
                                HStack(spacing: ManiSpacing.sm) {
                                    ForEach([10, 20, 30, 40, 50], id: \.self) { percent in
                                        ManiChip("\(percent)%", isSelected: value == String(percent)) { value = String(percent) }
                                    }
                                }
                            }
                            ManiInputField(label: valueLabel, text: $value, placeholder: "0", keyboard: .number, submitKind: .next)
                        }
                        if kind != .percent {
                            Toggle(kind == .final ? "Set the final amount per service" : "Choose how it splits across services", isOn: splitBinding).foregroundStyle(theme.base.text)
                            Text(splitByService
                                 ? "Each service never goes below zero."
                                 : "Without this, it is shared across cardio, strength and personal training in proportion to their fees.")
                                .font(.footnote)
                                .foregroundStyle(theme.base.textSecondary)
                        }
                        ManiInputField(label: "Reason", text: $note, placeholder: "Optional")
                    }
                    coveredSection
                    resultSection
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !isSaving && selectedStart != nil) {
                        Task { await save() }
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            viewModel.errorMessage = nil
            choices = await viewModel.cycleChoices(memberId: member.id)
            existing = await viewModel.discounts(memberId: member.id).filter { $0.id != editing?.id }
        }
    }

    // MARK: Sections

    /// The plan the discount is for, with what it charges per cycle before any discount.
    private var planSection: some View {
        let fee = selectedStart?.fee ?? MemberFee()
        return GymSection("Discount for") {
            ManiKeyValueSummary(rows: [
                ManiKeyValue("Plan", card.planName),
                ManiKeyValue("Billing cycle", card.billingCycle.title),
                ManiKeyValue("Cardio", viewModel.formatted(fee.cardio)),
                ManiKeyValue("Strength", viewModel.formatted(fee.strength)),
                ManiKeyValue("Personal training", viewModel.formatted(fee.personal)),
                ManiKeyValue("Total per cycle", viewModel.formatted(selectedStart?.fee.total ?? card.rows.first?.gross ?? 0))
            ])
        }
    }

    /// The cycles the discount reaches, read only: the plan's unpaid cycles, then any a payment keeps out. Changing which
    /// cycles belong to a plan is done in Change plan, not here.
    private var coveredSection: some View {
        GymSection("Applies to") {
            ForEach(covered) { row in
                let on = discounted.contains { $0.id == row.id }
                Button { toggle(row) } label: {
                    HStack {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? theme.base.text : theme.base.textSecondary)
                        Text(PlanTimelineSection.dateRange(row)).foregroundStyle(on ? theme.base.text : theme.base.textSecondary)
                        Spacer()
                        if !on { Text("Full price").font(.footnote).foregroundStyle(theme.base.textSecondary) }
                    }
                    #if !os(Android)
                    .contentShape(Rectangle())
                    #endif
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(PlanTimelineSection.dateRange(row)), \(on ? "discounted" : "full price")")
            }
            ForEach(excluded) { row in
                HStack {
                    Image(systemName: "lock").foregroundStyle(theme.base.textSecondary)
                    Text(PlanTimelineSection.dateRange(row)).foregroundStyle(theme.base.textSecondary)
                    Spacer()
                    Text("Paid").font(.footnote).foregroundStyle(theme.base.textSecondary)
                }
            }
            Text(footnote).font(.footnote).foregroundStyle(theme.base.textSecondary)
        }
    }

    /// A discount is one run of cycles from the first, so a tap moves its end. Tapping a discounted cycle stops the
    /// discount before it; tapping a full-price one extends the discount up to it. On the running plan, reaching the last
    /// listed cycle means it runs on with new cycles. The first cycle always keeps it.
    private func toggle(_ row: PlanTimelineRow) {
        guard let at = covered.firstIndex(where: { $0.id == row.id }) else { return }
        if discounted.contains(where: { $0.id == row.id }) {
            if at > 0 { lastRowId = covered[at - 1].id }
        } else {
            lastRowId = (card.isCurrent && at == covered.count - 1) ? nil : row.id
        }
    }

    /// The covered cycles up to and including the chosen last one; all of them when it runs on.
    private var discounted: [PlanTimelineRow] {
        guard let lastRowId, let at = covered.firstIndex(where: { $0.id == lastRowId }) else { return covered }
        return Array(covered[...at])
    }

    private var footnote: String {
        let tap = "Tap a cycle to stop the discount before it, or to extend it up to it."
        if editing != nil { return tap + " Refused when it would change a bill that already has payments." }
        return lastRowId == nil && card.isCurrent
            ? tap + " As it is, it runs on with new cycles until you end it."
            : tap + " Cycles after the last one are charged in full."
    }

    /// What the first discounted bill becomes, so the owner sees the final plan before saving.
    @ViewBuilder
    private var resultSection: some View {
        if let start = selectedStart {
            let net = MemberDiscount.net(of: start.fee, discounts: existing + draft(start), firstMonth: start.startMonth, lastMonth: start.lastMonth)
            GymSection("Plan after discount") {
                ManiKeyValueSummary(rows: [
                    ManiKeyValue("Bill", title(start)),
                    row("Cardio", before: start.fee.cardio, after: net.cardio),
                    row("Strength", before: start.fee.strength, after: net.strength),
                    row("Personal training", before: start.fee.personal, after: net.personal),
                    row("Total", before: start.fee.total, after: net.total)
                ])
            }
        }
    }

    private func row(_ title: String, before: Int, after: Int) -> ManiKeyValue {
        let now = viewModel.formatted(after)
        return ManiKeyValue(title, before == after ? now : "\(viewModel.formatted(before)) → \(now)")
    }

    // MARK: Helpers

    /// The cycles the discount reaches: an edited discount keeps its start and can end anywhere on the card; a new one takes the card's unpaid cycles
    /// from the first open one, up to the first paid one after it (a discount can't run over a paid bill).
    private var covered: [PlanTimelineRow] {
        if let editing {
            return card.rows.filter { $0.lastMonth >= editing.fromMonth }
        }
        guard let first = card.rows.firstIndex(where: { !$0.isLocked }) else { return [] }
        return Array(card.rows[first...].prefix { !$0.isLocked })
    }

    private var excluded: [PlanTimelineRow] {
        card.rows.filter { row in !covered.contains { $0.id == row.id } && row.isLocked }
    }

    private var rangeFrom: String? { editing?.fromMonth ?? covered.first?.startMonth }

    /// Nil runs on with the plan; otherwise the end of the chosen last cycle.
    private var rangeTo: String? {
        guard let lastRowId else { return nil }
        return card.rows.first { $0.id == lastRowId }?.lastMonth
    }

    private var selectedStart: CycleChoice? {
        guard let from = covered.first?.startMonth else { return nil }
        return choices.first { $0.startMonth == from }
    }

    private var valueLabel: String {
        switch kind {
        case .percent: "Percent off (1 to 100)"
        case .amount: "Amount off each cycle (\(viewModel.currency))"
        case .final: "Final amount each cycle (\(viewModel.currency))"
        }
    }

    private func serviceLabel(_ name: String) -> String { kind == .final ? "\(name) pays" : "Off \(name.lowercased())" }

    /// Switching kind re-expresses what was typed instead of keeping the same number: 30% becomes the rupees it takes
    /// off for Amount, or what is left to pay for Final amount, for the selected cycle.
    private func select(_ option: DiscountKind) {
        defer { kind = option }
        guard option != kind, !splitByService, let typed = Int(value.trimmingCharacters(in: .whitespaces)) else { return }
        let total = selectedStart?.fee.total ?? member.fee.total
        let off: Int
        switch kind {
        case .percent: off = total * min(max(typed, 0), 100) / 100
        case .amount: off = min(max(typed, 0), total)
        case .final: off = max(total - max(typed, 0), 0)
        }
        switch option {
        case .percent: value = total > 0 ? String((off * 100 + total / 2) / total) : ""
        case .amount: value = String(off)
        case .final: value = String(total - off)
        }
    }

    /// Final amount first, as it is the quickest way to quote a price.
    private static let kindOrder: [DiscountKind] = [.final, .percent, .amount]

    /// Turning the split on for a final amount starts from what each service charges now, so only the changes are typed.
    private var splitBinding: Binding<Bool> {
        Binding(
            get: { splitByService },
            set: { on in
                splitByService = on
                guard on, kind == .final, (cardio + strength + personal).isEmpty else { return }
                let fee = selectedStart?.fee ?? member.fee
                cardio = fee.cardio == 0 ? "" : String(fee.cardio)
                strength = fee.strength == 0 ? "" : String(fee.strength)
                personal = fee.personal == 0 ? "" : String(fee.personal)
            }
        )
    }

    private var splitTotal: Int { number(cardio) + number(strength) + number(personal) }

    /// Blank or unreadable counts as zero.
    private func number(_ text: String) -> Int { Int(text.trimmingCharacters(in: .whitespaces)) ?? 0 }

    private var hasInput: Bool {
        splitByService && kind != .percent
            ? !(cardio + strength + personal).trimmingCharacters(in: .whitespaces).isEmpty
            : !value.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var currentSplit: MemberFee? {
        kind != .percent && splitByService ? MemberFee(cardio: number(cardio), strength: number(strength), personal: number(personal)) : nil
    }

    private var enteredValue: Int { currentSplit?.total ?? Int(value.trimmingCharacters(in: .whitespaces)) ?? 0 }

    /// The discount as typed so far, for the preview. Nothing until something is entered.
    private func draft(_ start: CycleChoice) -> [MemberDiscount] {
        guard hasInput else { return [] }
        return [MemberDiscount(gymId: member.gymId, memberId: member.id, kind: kind, value: enteredValue, split: currentSplit,
                               fromMonth: rangeFrom ?? start.startMonth, toMonth: rangeTo)]
    }

    /// "Mar 2026", or "Jan - Mar 2026" for a longer cycle.
    private func title(_ choice: CycleChoice) -> String {
        DueReminder.label(PendingCycle(startMonth: choice.startMonth, months: choice.months, charged: 0, paid: 0))
    }

    private func save() async {
        viewModel.errorMessage = nil
        guard let start = selectedStart else { return }
        let valid = kind == .final ? hasInput : enteredValue > 0
        guard valid, currentSplit.map({ $0.cardio >= 0 && $0.strength >= 0 && $0.personal >= 0 }) ?? true else {
            viewModel.errorMessage = kind == .final ? "Enter the final amount, 0 or more." : "Enter a whole number above zero."
            return
        }
        isSaving = true
        let details = NewDiscount(
            kind: kind,
            value: enteredValue,
            split: currentSplit,
            fromMonth: rangeFrom ?? start.startMonth,
            toMonth: rangeTo,
            note: note
        )
        let saved: Bool
        if let editing {
            saved = await viewModel.updateDiscount(id: editing.id, details)
        } else {
            saved = await viewModel.addDiscount(memberId: member.id, details)
        }
        isSaving = false
        if saved { onClose() }
    }
}
