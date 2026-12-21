import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

struct AddMemberView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    @Binding var isPresented: Bool
    /// Set when editing an existing member; nil when adding.
    let editing: Member?

    @State var name: String
    @State var phone: String
    @State var notes: String
    @State var joinedOn: Date
    @State var billingCycle: BillingCycle
    @State var cardio: String
    @State var strength: String
    @State var personal: String
    @State var planId = ""
    @State var showingAddPlan = false
    @State var planIdsBeforeAdd: Set<String> = []
    @State var isSaving = false
    @State var cycleChoices: [CycleChoice] = []
    @State var effectiveId: String?
    @State var changeReason = ""

    init(viewModel: MembersViewModel, isPresented: Binding<Bool>, editing: Member? = nil) {
        self.viewModel = viewModel
        _isPresented = isPresented
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _phone = State(initialValue: editing?.phone ?? "")
        _notes = State(initialValue: editing?.notes ?? "")
        _joinedOn = State(initialValue: editing.map { Date(timeIntervalSince1970: $0.joinedOn) } ?? Date())
        _billingCycle = State(initialValue: editing?.billingCycle ?? .monthly)
        _cardio = State(initialValue: Self.text(editing?.fee.cardio))
        _strength = State(initialValue: Self.text(editing?.fee.strength))
        _personal = State(initialValue: Self.text(editing?.fee.personal))
        _planId = State(initialValue: editing?.planId ?? "")
    }

    private static func text(_ amount: Int?) -> String {
        guard let amount, amount != 0 else { return "" }
        return String(amount)
    }

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: editing == nil ? "Add member" : "Edit member", leading: {
                Button("Cancel") { isPresented = false }
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    GymSection("Details") {
                        ManiInputField(label: "Name", text: $name, placeholder: "Full name", submitKind: .next)
                        ManiInputField(label: "Phone", text: $phone, placeholder: "10-digit number", keyboard: .phone, submitKind: .next)
                        DatePicker("Joining date", selection: $joinedOn, displayedComponents: .date)
                            .foregroundStyle(theme.base.text)
                        ManiInputField(label: "Notes", text: $notes, placeholder: "Optional")
                    }
                    GymSection("Plan and fees") {
                        planPicker
                        feeFields
                    }
                    if planChanged && !cycleChoices.isEmpty {
                        planChangeSection
                    }
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !isSaving) {
                        Task { await save() }
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            guard let editing else { return }
            cycleChoices = await viewModel.payments.cycleChoices(memberId: editing.id)
            // Default to the next cycle, so a bill already running isn't re-billed.
            effectiveId = cycleChoices.last?.id
        }
        .sheet(isPresented: $showingAddPlan, onDismiss: selectNewPlan) {
            AddPlanView(viewModel: viewModel.plans, isPresented: $showingAddPlan)
        }
    }

    @ViewBuilder
    private var planPicker: some View {
        if !viewModel.plans.activePlans.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ManiSpacing.sm) {
                    ManiChip("Custom", isSelected: planId.isEmpty) { select("") }
                    ForEach(viewModel.plans.activePlans) { plan in
                        ManiChip(plan.name, isSelected: planId == plan.id) { select(plan.id) }
                    }
                }
            }
        }
        if editing == nil {
            Button("Add new plan") {
                planIdsBeforeAdd = Set(viewModel.plans.plans.map { $0.id })
                showingAddPlan = true
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    @ViewBuilder
    private var feeFields: some View {
        if isPlanLocked {
            lockedRow("Billing cycle", billingCycle.title)
        } else {
            Picker("Billing cycle", selection: $billingCycle) {
                ForEach(BillingCycle.allCases, id: \.self) { cycle in
                    Text(cycle.title).tag(cycle)
                }
            }
            .foregroundStyle(theme.base.text)
        }
        Text("Amount per \(billingCycle.title.lowercased()) cycle (\(viewModel.currency))")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(theme.base.text)
        if isPlanLocked {
            lockedRow("Cardio", viewModel.formatted(amount(cardio) ?? 0))
            lockedRow("Strength", viewModel.formatted(amount(strength) ?? 0))
            lockedRow("Personal training", viewModel.formatted(amount(personal) ?? 0))
        } else {
            ManiInputField(label: "Cardio", text: $cardio, placeholder: "0", keyboard: .number, submitKind: .next)
            ManiInputField(label: "Strength", text: $strength, placeholder: "0", keyboard: .number, submitKind: .next)
            ManiInputField(label: "Personal training", text: $personal, placeholder: "0", keyboard: .number, submitKind: .next)
        }
        HStack {
            Text("Total").fontWeight(.semibold)
            Spacer()
            Text(viewModel.formatted(total)).fontWeight(.semibold)
        }
        .foregroundStyle(theme.base.text)
    }

    /// Picks a plan chip, or "Custom" (empty id), and fills the fees from the plan.
    private func select(_ id: String) {
        planId = id
        applyPlan(id: id)
    }

    /// True while an existing plan is chosen: its cycle and fees come from the plan and can't be edited here.
    /// Choose "Custom" to type them by hand.
    private var isPlanLocked: Bool {
        !planId.isEmpty && viewModel.plans.plans.contains { $0.id == planId }
    }

    private func lockedRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
        }
        .foregroundStyle(theme.base.textSecondary)
    }

    /// After the Add plan sheet closes, picks the plan it created (if any) and fills the fees from it.
    private func selectNewPlan() {
        guard let created = viewModel.plans.plans.first(where: { !planIdsBeforeAdd.contains($0.id) }) else { return }
        select(created.id)
    }

    /// Fills the billing cycle and fees from the chosen plan. They stay editable. "Custom" leaves them as they are.
    private func applyPlan(id: String) {
        guard let plan = viewModel.plans.activePlans.first(where: { $0.id == id }) else { return }
        billingCycle = plan.billingCycle
        cardio = Self.text(plan.fee.cardio)
        strength = Self.text(plan.fee.strength)
        personal = Self.text(plan.fee.personal)
    }

    /// Whole rupees. Blank counts as zero; anything unreadable or negative is nil.
    private func amount(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        guard let value = Int(trimmed), value >= 0 else { return nil }
        return value
    }

    /// True when editing and the plan, cycle or fees now differ from what the member is on.
    private var planChanged: Bool {
        guard let editing else { return false }
        let fee = MemberFee(cardio: amount(cardio) ?? 0, strength: amount(strength) ?? 0, personal: amount(personal) ?? 0)
        return (editing.planId ?? "") != (isPlanLocked ? planId : "") || editing.fee != fee || editing.billingCycle != billingCycle
    }

    /// When the new plan starts and why, kept in the member's plan history.
    private var planChangeSection: some View {
        GymSection("Plan change") {
            Picker("Starts from", selection: $effectiveId) {
                ForEach(cycleChoices) { choice in
                    Text(choiceTitle(choice) + (choice.id == cycleChoices.last?.id ? " (next cycle)" : "")).tag(Optional(choice.id))
                }
            }
            .foregroundStyle(theme.base.text)
            Text("Bills before this cycle stay as they were, and so do their discounts. Discounts end here, so add them again if they still apply. A bill that already has payments can't be changed.")
                .font(.footnote)
                .foregroundStyle(theme.base.textSecondary)
            ManiInputField(label: "Reason", text: $changeReason, placeholder: "Optional")
        }
    }

    private func choiceTitle(_ choice: CycleChoice) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: Date(timeIntervalSince1970: choice.startDate)) + " · " + choice.months.description + (choice.months == 1 ? " month" : " months")
    }

    private var total: Int {
        (amount(cardio) ?? 0) + (amount(strength) ?? 0) + (amount(personal) ?? 0)
    }

    private func save() async {
        viewModel.errorMessage = nil
        guard let cardioFee = amount(cardio), let strengthFee = amount(strength), let personalFee = amount(personal) else {
            viewModel.errorMessage = "Enter whole-rupee amounts."
            return
        }
        let fee = MemberFee(cardio: cardioFee, strength: strengthFee, personal: personalFee)
        isSaving = true
        let details = NewMember(
            name: name,
            phone: phone,
            notes: notes,
            joinedOn: joinedOn.timeIntervalSince1970,
            billingCycle: billingCycle,
            fee: fee,
            planId: isPlanLocked ? planId : nil,
            effectiveMonth: planChanged ? cycleChoices.first { $0.id == effectiveId }?.startMonth : nil,
            changeReason: planChanged ? changeReason : nil
        )
        let saved: Bool
        if let editing {
            saved = await viewModel.updateMember(id: editing.id, details)
        } else {
            saved = await viewModel.addMember(details)
        }
        isSaving = false
        if saved { isPresented = false }
    }
}
