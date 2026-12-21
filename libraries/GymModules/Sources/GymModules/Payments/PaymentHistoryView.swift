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
    @State var editingMonth: String?
    /// Bumped after a bill is edited, so the monthly history reloads.
    @State var editVersion = 0

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Payments", leading: {
                Button("Close", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    memberHeader
                    if let dues {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: ManiSpacing.md), GridItem(.flexible(), spacing: ManiSpacing.md), GridItem(.flexible(), spacing: ManiSpacing.md)], spacing: ManiSpacing.md) {
                            ManiKPITile(title: "Balance", value: viewModel.formatted(max(dues.balance, 0)), isHighlighted: dues.balance > 0)
                            ManiKPITile(title: "Paid", value: viewModel.formatted(dues.paid))
                            ManiKPITile(title: "Charged", value: viewModel.formatted(dues.charged))
                        }
                    }
                    ManiButton("Record payment") { showingPayment = true }
                    GymSection("Monthly history") {
                        MonthlyHistoryView(viewModel: viewModel, member: member, refreshKey: payments.count + editVersion, onSelect: { editingMonth = $0.month })
                    }
                    paymentsList
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task { await reload() }
        .sheet(isPresented: editBillSheet, onDismiss: { editVersion += 1; Task { await reload() } }) {
            if let month = editingMonth {
                EditBillView(viewModel: viewModel, member: member, month: month, onClose: { editingMonth = nil })
            }
        }
        .sheet(isPresented: $showingPayment, onDismiss: { Task { await reload() } }) {
            RecordPaymentView(
                viewModel: viewModel,
                memberId: member.id,
                onClose: { showingPayment = false }
            )
        }
    }

    private var editBillSheet: Binding<Bool> {
        Binding(get: { editingMonth != nil }, set: { if !$0 { editingMonth = nil } })
    }

    private var memberHeader: some View {
        HStack(spacing: ManiSpacing.md) {
            ManiAvatar(initials: member.initials, size: 48)
            Text(member.name).font(.title3.weight(.semibold)).foregroundStyle(theme.base.text)
            Spacer()
            if let dues {
                ManiStatusBadge(dues.status.title, kind: dues.status == .paid ? .success : (dues.status == .partial ? .warning : .error))
            }
        }
    }

    @ViewBuilder
    private var paymentsList: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            GymHeading("Payments")
            if payments.isEmpty {
                ManiCard {
                    ManiEmptyState(icon: .wallet, title: "No payments yet", message: "Recorded payments appear here.")
                }
            } else {
                ManiCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(payments) { payment in
                            HStack {
                                ManiListRow(
                                    title: viewModel.formatted(payment.amount),
                                    subtitle: [dateLine(payment), payment.billNumber.map { "Bill \($0)" }, payment.note].compactMap { $0 }.joined(separator: " · "),
                                    value: payment.mode.title
                                )
                                Button {
                                    Task {
                                        await viewModel.deletePayment(id: payment.id)
                                        await reload()
                                    }
                                } label: {
                                    Text("Delete").font(.footnote).foregroundStyle(theme.base.error)
                                }
                                .padding(.trailing, ManiSpacing.lg)
                            }
                        }
                    }
                }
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

    /// Stored in UTC; shown in the device's time zone.
    private static func dateText(_ epoch: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: Date(timeIntervalSince1970: epoch))
    }
}
