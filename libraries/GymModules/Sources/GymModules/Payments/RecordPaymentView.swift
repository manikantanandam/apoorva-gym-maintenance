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
                        if !splitLines.isEmpty {
                            VStack(alignment: .leading, spacing: ManiSpacing.xs) {
                                Text("Split across cycles").font(.caption).foregroundStyle(theme.base.textSecondary)
                                ForEach(splitLines.indices, id: \.self) { index in
                                    HStack {
                                        Text(splitLines[index].label)
                                        Spacer()
                                        Text(splitLines[index].amount).fontWeight(.semibold)
                                    }
                                    .font(.footnote)
                                }
                            }
                        }
                        VStack(alignment: .leading, spacing: ManiSpacing.xs) {
                            Text("Paid by").font(.caption).foregroundStyle(theme.base.textSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: ManiSpacing.sm) {
                                    ForEach(PaymentMode.allCases, id: \.self) { option in
                                        ManiChip(option.title, isSelected: mode == option) { mode = option }
                                    }
                                }
                            }
                        }
                        Divider()
                        DatePicker("Paid on", selection: $paidOn, displayedComponents: .date)
                            .font(.subheadline)
                            .foregroundStyle(theme.base.text)
                        Divider()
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
        ForEach(pending) { cycle in monthRow(cycle) }
        if !selectedCycles.isEmpty {
            HStack {
                Text("\(selectedCycles.count) \(selectedCycles.count == 1 ? "cycle" : "cycles") selected")
                    .font(.footnote).foregroundStyle(theme.base.textSecondary)
                Spacer()
                Text("Due \(viewModel.formatted(selectedCycles.reduce(0) { $0 + $1.balance }))")
                    .font(.footnote.weight(.semibold)).foregroundStyle(theme.base.text)
            }
        }
    }

    private func monthRow(_ cycle: PendingCycle) -> some View {
        let isOn = selected.contains(cycle.startMonth)
        return Button { toggle(cycle) } label: {
            HStack(alignment: .center, spacing: ManiSpacing.md) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isOn ? theme.accent.accent : theme.base.textSecondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(DueReminder.fullLabel(cycle)).font(.subheadline).fontWeight(.semibold)
                    if let detail = cycleDetail(cycle) {
                        Text(detail).font(.caption).foregroundStyle(theme.base.textSecondary)
                    }
                }
                Spacer(minLength: ManiSpacing.sm)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(viewModel.formatted(cycle.balance)).font(.title3.weight(.bold))
                    if cycle.paid > 0 {
                        ManiStatusBadge("Part paid · of \(viewModel.formatted(cycle.charged))", kind: .warning)
                    }
                }
            }
            .foregroundStyle(theme.base.text)
            .padding(ManiSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.base.background.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isOn ? theme.accent.accent : Color.clear, lineWidth: 1.5))
            #if !os(Android)
            .contentShape(Rectangle())
            #endif
        }
        .buttonStyle(.plain)
    }

    /// "Quarterly · Quarterly 2026" repeats itself, so the billing cycle is dropped when the plan name already says it.
    private func cycleDetail(_ cycle: PendingCycle) -> String? {
        var parts: [String] = []
        if let name = cycle.planName, !name.isEmpty { parts.append(name) }
        if let title = cycle.billingCycle?.title, !parts.contains(where: { $0.localizedCaseInsensitiveContains(title) }) {
            parts.insert(title, at: 0)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// How the amount will be shared when more than one month is ticked, one line per cycle.
    private var splitLines: [(label: String, amount: String)] {
        guard selectedCycles.count > 1, let value = Int(amount.trimmingCharacters(in: .whitespaces)), value > 0 else { return [] }
        let parts = PaymentSplitter.split(amount: value, across: selectedCycles)
        return parts.compactMap { part in
            guard let month = part.month, let cycle = selectedCycles.first(where: { $0.startMonth == month }) else { return nil }
            return (DueReminder.fullLabel(cycle), viewModel.formatted(part.amount))
        }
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
