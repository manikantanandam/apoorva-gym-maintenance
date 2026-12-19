import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

struct AddMemberView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    @Binding var isPresented: Bool

    @State var name = ""
    @State var phone = ""
    @State var notes = ""
    @State var joinedOn = Date()
    @State var billingCycle = BillingCycle.monthly
    @State var cardio = ""
    @State var strength = ""
    @State var personal = ""
    @State var isSaving = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Add member", leading: {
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

                    Text("Amount per \(billingCycle.title.lowercased()) cycle (₹)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.base.text)
                    ManiInputField(label: "Cardio", text: $cardio, placeholder: "0", keyboard: .decimal, submitKind: .next)
                    ManiInputField(label: "Strength", text: $strength, placeholder: "0", keyboard: .decimal, submitKind: .next)
                    ManiInputField(label: "Personal training", text: $personal, placeholder: "0", keyboard: .decimal, submitKind: .next)
                    HStack {
                        Text("Total").fontWeight(.semibold)
                        Spacer()
                        Text(rupees(totalPaise)).fontWeight(.semibold)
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

    /// Rupee text to paise. Blank counts as zero; anything unreadable is nil.
    private func paise(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        guard let value = Double(trimmed), value >= 0 else { return nil }
        return Int((value * 100).rounded())
    }

    private var totalPaise: Int {
        (paise(cardio) ?? 0) + (paise(strength) ?? 0) + (paise(personal) ?? 0)
    }

    private func rupees(_ paise: Int) -> String {
        let whole = paise / 100
        let cents = paise % 100
        return cents == 0 ? "₹\(whole)" : "₹\(whole).\(cents < 10 ? "0" : "")\(cents)"
    }

    private func save() async {
        viewModel.errorMessage = nil
        guard let cardioFee = paise(cardio), let strengthFee = paise(strength), let personalFee = paise(personal) else {
            viewModel.errorMessage = "Enter valid amounts."
            return
        }
        isSaving = true
        let saved = await viewModel.addMember(NewMember(
            name: name,
            phone: phone,
            notes: notes,
            joinedOn: joinedOn.timeIntervalSince1970,
            billingCycle: billingCycle,
            fee: MemberFee(cardio: cardioFee, strength: strengthFee, personal: personalFee)
        ))
        isSaving = false
        if saved { isPresented = false }
    }
}
