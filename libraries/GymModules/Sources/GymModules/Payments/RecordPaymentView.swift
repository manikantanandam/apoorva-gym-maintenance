import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// Records one payment, which may cover only part of what the member owes.
struct RecordPaymentView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let memberId: String
    /// Pre-filled with the balance so a full payment is one tap.
    let suggestedAmount: Int
    let onClose: () -> Void

    @State var amount = ""
    @State var paidOn = Date()
    @State var mode = PaymentMode.cash
    @State var note = ""
    @State var isSaving = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Record payment", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ManiInputField(label: "Amount (\(viewModel.currency))", text: $amount, placeholder: "0", keyboard: .number, submitKind: .next)
                    DatePicker("Paid on", selection: $paidOn, displayedComponents: .date)
                        .foregroundStyle(theme.base.text)
                    Picker("Mode", selection: $mode) {
                        ForEach(PaymentMode.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .foregroundStyle(theme.base.text)
                    ManiInputField(label: "Note", text: $note, placeholder: "Optional")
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
        .onAppear {
            viewModel.errorMessage = nil
            if suggestedAmount > 0 { amount = String(suggestedAmount) }
        }
    }

    private func save() async {
        viewModel.errorMessage = nil
        guard let value = Int(amount.trimmingCharacters(in: .whitespaces)), value > 0 else {
            viewModel.errorMessage = "Enter a whole-rupee amount above zero."
            return
        }
        isSaving = true
        let saved = await viewModel.addPayment(
            memberId: memberId,
            NewPayment(amount: value, paidOn: paidOn.timeIntervalSince1970, mode: mode, note: note)
        )
        isSaving = false
        if saved { onClose() }
    }
}
