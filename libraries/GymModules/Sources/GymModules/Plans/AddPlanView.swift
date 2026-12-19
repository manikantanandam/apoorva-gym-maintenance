import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

struct AddPlanView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PlansViewModel
    @Binding var isPresented: Bool
    /// Set when editing an existing plan; nil when adding.
    let editing: MembershipPlan?

    @State var name: String
    @State var billingCycle: BillingCycle
    @State var cardio: String
    @State var strength: String
    @State var personal: String
    @State var isActive: Bool
    @State var isSaving = false

    init(viewModel: PlansViewModel, isPresented: Binding<Bool>, editing: MembershipPlan? = nil) {
        self.viewModel = viewModel
        _isPresented = isPresented
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _billingCycle = State(initialValue: editing?.billingCycle ?? .monthly)
        _cardio = State(initialValue: Self.text(editing?.fee.cardio))
        _strength = State(initialValue: Self.text(editing?.fee.strength))
        _personal = State(initialValue: Self.text(editing?.fee.personal))
        _isActive = State(initialValue: editing?.isActive ?? true)
    }

    private static func text(_ amount: Int?) -> String {
        guard let amount, amount != 0 else { return "" }
        return String(amount)
    }

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: editing == nil ? "Add plan" : "Edit plan", leading: {
                Button("Cancel") { isPresented = false }
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                  GymSection("Plan") {
                    ManiInputField(label: "Name", text: $name, placeholder: "e.g. Monthly standard", submitKind: .next)
                    Picker("Billing cycle", selection: $billingCycle) {
                        ForEach(BillingCycle.allCases, id: \.self) { cycle in
                            Text(cycle.title).tag(cycle)
                        }
                    }
                    .foregroundStyle(theme.base.text)

                    Text("Amount per \(billingCycle.title.lowercased()) cycle (\(viewModel.currency))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.base.text)
                    ManiInputField(label: "Cardio", text: $cardio, placeholder: "0", keyboard: .number, submitKind: .next)
                    ManiInputField(label: "Strength", text: $strength, placeholder: "0", keyboard: .number, submitKind: .next)
                    ManiInputField(label: "Personal training", text: $personal, placeholder: "0", keyboard: .number, submitKind: .next)
                    HStack {
                        Text("Total").fontWeight(.semibold)
                        Spacer()
                        Text(viewModel.formatted(total)).fontWeight(.semibold)
                    }
                    .foregroundStyle(theme.base.text)

                    if editing != nil {
                        Toggle("Active", isOn: $isActive).foregroundStyle(theme.base.text)
                    }
                  }
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !isSaving) {
                        Task { await save() }
                    }
                    if let editing {
                        Button("Delete plan") {
                            Task {
                                await viewModel.deletePlan(id: editing.id)
                                isPresented = false
                            }
                        }
                        .foregroundStyle(theme.base.error)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
    }

    /// Whole rupees. Blank counts as zero; anything unreadable or negative is nil.
    private func amount(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        guard let value = Int(trimmed), value >= 0 else { return nil }
        return value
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
        isSaving = true
        let details = NewMembershipPlan(
            name: name,
            billingCycle: billingCycle,
            fee: MemberFee(cardio: cardioFee, strength: strengthFee, personal: personalFee)
        )
        let saved: Bool
        if let editing {
            saved = await viewModel.updatePlan(id: editing.id, details)
            if saved, isActive != editing.isActive { await viewModel.setActive(id: editing.id, isActive) }
        } else {
            saved = await viewModel.addPlan(details)
        }
        isSaving = false
        if saved { isPresented = false }
    }
}
