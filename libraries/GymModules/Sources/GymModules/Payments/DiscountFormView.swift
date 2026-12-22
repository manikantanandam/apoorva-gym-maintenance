import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// Gives a member a discount from one of their billing cycles. Starts and ends line up with the plan's cycles, and the
/// form shows what the first affected bill becomes. Leave "Ends" off to keep it going until it is ended later.
struct DiscountFormView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let member: Member
    let planTitle: String
    /// The discount being edited, or nil for a fresh one. Editing is also how a discount is ended or resumed.
    let editing: MemberDiscount?
    let onClose: () -> Void

    @State var kind = DiscountKind.final
    @State var value = ""
    @State var choices: [CycleChoice] = []
    @State var existing: [MemberDiscount] = []
    @State var startId: String?
    @State var hasEnd = false
    @State var endId: String?
    @State var note = ""
    @State var splitByService = false
    @State var cardio = ""
    @State var strength = ""
    @State var personal = ""
    @State var isSaving = false

    /// For a new discount opened from a timeline row: the cycle to start from.
    let initialStartMonth: String?

    init(viewModel: PaymentsViewModel, member: Member, planTitle: String, editing: MemberDiscount?, initialStartMonth: String? = nil, onClose: @escaping () -> Void) {
        self.initialStartMonth = initialStartMonth
        self.viewModel = viewModel
        self.member = member
        self.planTitle = planTitle
        self.editing = editing
        self.onClose = onClose
        // Fill the form from the discount being edited right away, not after the cycles load, so nothing is lost.
        _kind = State(initialValue: editing?.kind ?? .final)
        _value = State(initialValue: editing.map { String($0.value) } ?? "")
        _note = State(initialValue: editing?.note ?? "")
        _hasEnd = State(initialValue: editing?.toMonth != nil)
        _splitByService = State(initialValue: editing?.split != nil)
        _cardio = State(initialValue: Self.text(editing?.split?.cardio))
        _strength = State(initialValue: Self.text(editing?.split?.strength))
        _personal = State(initialValue: Self.text(editing?.split?.personal))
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
                    GymSection("Billing cycles") {
                        if choices.isEmpty {
                            Text("No billing cycles yet.").foregroundStyle(theme.base.textSecondary)
                        } else {
                            Picker("Starts", selection: $startId) {
                                ForEach(startChoices) { choice in Text(title(choice)).tag(Optional(choice.id)) }
                            }
                            .foregroundStyle(theme.base.text)
                            Toggle("Ends", isOn: $hasEnd).foregroundStyle(theme.base.text)
                            if hasEnd {
                                Picker("Last discounted cycle", selection: $endId) {
                                    ForEach(endChoices) { choice in Text(title(choice)).tag(Optional(choice.id)) }
                                }
                                .foregroundStyle(theme.base.text)
                            }
                            Text(editing != nil
                                 ? "Moving the start or end is refused when it would change a bill that already has payments."
                                 : hasEnd
                                 ? "Applies to every billing cycle from the first to the last one chosen."
                                 : "Applies from that cycle until you end it. A bill that already has payments can't change.")
                                .font(.footnote)
                                .foregroundStyle(theme.base.textSecondary)
                        }
                    }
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
        // A last cycle before the new start makes no sense; follow the start instead.
        .onChange(of: startId) {
            if let start = selectedStart, let end = choices.first(where: { $0.id == endId }), end.startMonth < start.startMonth {
                endId = start.id
            }
        }
        .task {
            viewModel.errorMessage = nil
            choices = await viewModel.cycleChoices(memberId: member.id)
            existing = await viewModel.discounts(memberId: member.id).filter { $0.id != editing?.id }
            // The cycle running now: the last one that has begun (the final choice is the next one). A paid bill can't
            // take a discount, so when it is paid the next cycle is the default.
            let running = choices.count > 1 ? choices[choices.count - 2] : choices.first
            startId = (running.map { !$0.isPaid } ?? false) ? running?.id : choices.last?.id
            if editing == nil, let month = initialStartMonth, let choice = startChoices.first(where: { $0.startMonth == month }) {
                startId = choice.id
                // Opened from one cycle: the offer covers just that cycle until the owner extends it.
                hasEnd = true
            }
            endId = startId
            if let editing {
                startId = choices.first { $0.startMonth <= editing.fromMonth && editing.fromMonth <= $0.lastMonth }?.id ?? choices.first?.id
                if let to = editing.toMonth {
                    endId = choices.first { $0.startMonth <= to && to <= $0.lastMonth }?.id ?? choices.last?.id
                }
            }
        }
    }

    // MARK: Sections

    private var planSection: some View {
        GymSection("Current plan") {
            ManiKeyValueSummary(rows: [
                ManiKeyValue("Plan", planTitle),
                ManiKeyValue("Billing cycle", member.billingCycle.title),
                ManiKeyValue("Cardio", viewModel.formatted(member.fee.cardio)),
                ManiKeyValue("Strength", viewModel.formatted(member.fee.strength)),
                ManiKeyValue("Personal training", viewModel.formatted(member.fee.personal)),
                ManiKeyValue("Total per cycle", viewModel.formatted(member.fee.total))
            ])
        }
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

    private var selectedStart: CycleChoice? { choices.first { $0.id == startId } }

    /// Cycles a discount can start from: those whose bill has no payment. The one an edited discount already starts or
    /// ends on stays listed so the form can still show it.
    private var startChoices: [CycleChoice] {
        choices.filter { !$0.isPaid || isEditedBoundary($0) }
    }

    /// Cycles from the chosen start onwards, up to the first paid bill: a discount can't run over one.
    private var endChoices: [CycleChoice] {
        guard let start = selectedStart else { return choices }
        let from = choices.filter { $0.startMonth >= start.startMonth }
        return Array(from.prefix { !$0.isPaid || $0.id == start.id || isEditedBoundary($0) })
    }

    private func isEditedBoundary(_ choice: CycleChoice) -> Bool {
        guard let editing else { return false }
        let covers = { (month: String) in choice.startMonth <= month && month <= choice.lastMonth }
        return covers(editing.fromMonth) || (editing.toMonth.map(covers) ?? false)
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

    private var selectedEnd: CycleChoice? {
        guard hasEnd else { return nil }
        return endChoices.first { $0.id == endId } ?? endChoices.first
    }

    /// The discount as typed so far, for the preview. Nothing until something is entered.
    private func draft(_ start: CycleChoice) -> [MemberDiscount] {
        guard hasInput else { return [] }
        return [MemberDiscount(gymId: member.gymId, memberId: member.id, kind: kind, value: enteredValue, split: currentSplit,
                               fromMonth: start.startMonth, toMonth: selectedEnd?.lastMonth)]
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
            fromMonth: start.startMonth,
            toMonth: selectedEnd?.lastMonth,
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
