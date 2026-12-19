import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// One member's payments and their month-by-month paid status, with a year filter.
struct PaymentHistoryView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let member: Member
    let onClose: () -> Void

    @State var dues: MemberDues?
    @State var payments: [Payment] = []
    @State var pending: [PendingCycle] = []
    @State var showingPayment = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "\(member.name) · Payments", leading: {
                Button("Close", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let dues {
                        summaryRow("Balance", "\(viewModel.formatted(max(dues.balance, 0))) · \(dues.status.title)")
                        summaryRow("Charged so far", viewModel.formatted(dues.charged))
                        summaryRow("Paid", viewModel.formatted(dues.paid))
                    }
                    ManiButton("Record payment") { showingPayment = true }
                    MonthlyHistoryView(viewModel: viewModel, member: member, refreshKey: payments.count)
                    paymentsList
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                }
                .padding(16)
            }
        }
        .background(theme.base.background)
        .task { await reload() }
        .sheet(isPresented: $showingPayment, onDismiss: { Task { await reload() } }) {
            RecordPaymentView(
                viewModel: viewModel,
                memberId: member.id,
                onClose: { showingPayment = false }
            )
        }
    }

    @ViewBuilder
    private var paymentsList: some View {
        Text("Payments").font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
        if payments.isEmpty {
            Text("No payments yet.").foregroundStyle(theme.base.textSecondary)
        }
        ForEach(payments) { payment in
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(viewModel.formatted(payment.amount)) · \(payment.mode.title)")
                        .foregroundStyle(theme.base.text)
                    Text(dateLine(payment))
                        .font(.footnote)
                        .foregroundStyle(theme.base.textSecondary)
                    if let note = payment.note {
                        Text(note).font(.footnote).foregroundStyle(theme.base.textSecondary)
                    }
                }
                Spacer()
                Button("Delete", role: .destructive) {
                    Task {
                        await viewModel.deletePayment(id: payment.id)
                        await reload()
                    }
                }
                .font(.footnote)
            }
        }
    }

    /// "19 Dec 2026 · for Dec 2026", or just the date for a payment not tied to a month.
    private func dateLine(_ payment: Payment) -> String {
        guard let month = payment.forMonth else { return Self.dateText(payment.paidOn) }
        let label = DueReminder.label(PendingCycle(startMonth: month, months: 1, charged: 0, paid: 0))
        return "\(Self.dateText(payment.paidOn)) · for \(label)"
    }

    private func reload() async {
        dues = await viewModel.dues(memberId: member.id)
        payments = await viewModel.payments(memberId: member.id)
        pending = await viewModel.pendingMonths(memberId: member.id)
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote).foregroundStyle(theme.base.textSecondary)
            Text(value).foregroundStyle(theme.base.text)
        }
    }

    /// Stored in UTC; shown in the device's time zone.
    private static func dateText(_ epoch: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: Date(timeIntervalSince1970: epoch))
    }
}
