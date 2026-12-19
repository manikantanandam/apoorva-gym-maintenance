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
    @State var isSaving = false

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
                VStack(alignment: .leading, spacing: 16) {
                    ManiInputField(label: "Name", text: $name, placeholder: "Full name", submitKind: .next)
                    ManiInputField(label: "Phone", text: $phone, placeholder: "10-digit number", keyboard: .phone, submitKind: .next)
                    DatePicker("Joining date", selection: $joinedOn, displayedComponents: .date)
                        .foregroundStyle(theme.base.text)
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

                    ManiInputField(label: "Notes", text: $notes, placeholder: "Optional")
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !isSaving) {
                        Task { await save() }
                    }
                }
                .padding(16)
            }
        }
        .background(theme.base.background)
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
        let details = NewMember(
            name: name,
            phone: phone,
            notes: notes,
            joinedOn: joinedOn.timeIntervalSince1970,
            billingCycle: billingCycle,
            fee: MemberFee(cardio: cardioFee, strength: strengthFee, personal: personalFee)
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
