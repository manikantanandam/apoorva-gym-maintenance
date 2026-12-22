import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// Records a payment against the months the owner ticks. The amount may be less than the ticked months owe, which is
/// how a month is paid in instalments: record again later for the same month.
struct RecordPaymentView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let memberId: String
    let onClose: () -> Void

    /// Months that still owe something, oldest first. Loaded when the form opens, so it is never stale.
    @State var pending: [PendingCycle] = []

    @State var selected: Set<String> = []
    @State var amount = ""
    /// Once the owner types an amount, ticking months no longer overwrites it.
    @State var amountEdited = false
    @State var paidOn = Date()
    @State var mode = PaymentMode.cash
    @State var billNumber = ""
    @State var note = ""
    @State var isSaving = false

    private var selectedCycles: [PendingCycle] { pending.filter { selected.contains($0.startMonth) } }

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Record payment", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    GymSection("Paying for") { monthsList }
                    GymSection("Payment") {
                        ManiInputField(
                            label: "Amount (\(viewModel.currency))",
                            text: Binding(get: { amount }, set: { amount = $0; amountEdited = true }),
                            placeholder: "0", keyboard: .number, submitKind: .next
                        )
                        if let hint = splitHint {
                            Text(hint).font(.footnote).foregroundStyle(theme.base.textSecondary)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: ManiSpacing.sm) {
                                ForEach(PaymentMode.allCases, id: \.self) { option in
                                    ManiChip(option.title, isSelected: mode == option) { mode = option }
                                }
                            }
                        }
                        DatePicker("Paid on", selection: $paidOn, displayedComponents: .date)
                            .foregroundStyle(theme.base.text)
                        ManiInputField(label: "Bill number", text: $billNumber, placeholder: "Optional")
                        ManiInputField(label: "Note", text: $note, placeholder: "Optional")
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
            viewModel.errorMessage = nil
            pending = await viewModel.pendingMonths(memberId: memberId)
            // The oldest pending month is ticked, so a normal payment is one tap.
            if selected.isEmpty, !amountEdited, let oldest = pending.first {
                selected = [oldest.startMonth]
                amount = String(oldest.balance)
            }
        }
    }

    @ViewBuilder
    private var monthsList: some View {
        if pending.isEmpty {
            Text("Nothing is pending. This will be saved as an advance.").foregroundStyle(theme.base.textSecondary)
        }
        ForEach(pending) { cycle in
            Button { toggle(cycle) } label: {
                HStack {
                    Image(systemName: selected.contains(cycle.startMonth) ? "checkmark.square.fill" : "square")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DueReminder.label(cycle))
                        if let detail = cycleDetail(cycle) {
                            Text(detail).font(.caption).foregroundStyle(theme.base.textSecondary)
                        }
                    }
                    Spacer()
                    Text(cycle.paid > 0
                         ? "\(viewModel.formatted(cycle.balance)) left of \(viewModel.formatted(cycle.charged))"
                         : viewModel.formatted(cycle.balance))
                }
                .foregroundStyle(theme.base.text)
            }
        }
    }

    private func cycleDetail(_ cycle: PendingCycle) -> String? {
        let parts = [cycle.billingCycle?.title, cycle.planName].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Shows how the amount will be shared when more than one month is ticked.
    private var splitHint: String? {
        guard selectedCycles.count > 1, let value = Int(amount.trimmingCharacters(in: .whitespaces)), value > 0 else { return nil }
        let parts = PaymentSplitter.split(amount: value, across: selectedCycles)
        return parts.compactMap { part in
            guard let month = part.month, let cycle = selectedCycles.first(where: { $0.startMonth == month }) else { return nil }
            return "\(DueReminder.label(cycle)): \(viewModel.formatted(part.amount))"
        }.joined(separator: " · ")
    }

    private func toggle(_ cycle: PendingCycle) {
        if selected.contains(cycle.startMonth) { selected.remove(cycle.startMonth) } else { selected.insert(cycle.startMonth) }
        if !amountEdited {
            let total = selectedCycles.reduce(0) { $0 + $1.balance }
            amount = total > 0 ? String(total) : ""
        }
    }

    private func save() async {
        viewModel.errorMessage = nil
        guard let value = Int(amount.trimmingCharacters(in: .whitespaces)), value > 0 else {
            viewModel.errorMessage = "Enter a whole-rupee amount above zero."
            return
        }
        isSaving = true
        let details = PaymentSplitter.split(amount: value, across: selectedCycles).map { part in
            NewPayment(amount: part.amount, paidOn: paidOn.timeIntervalSince1970, mode: mode, note: note, billNumber: billNumber, forMonth: part.month)
        }
        let saved = await viewModel.addPayments(memberId: memberId, details)
        isSaving = false
        if saved { onClose() }
    }
}
