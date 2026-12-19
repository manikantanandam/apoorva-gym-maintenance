import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// One member's details, with edit, deactivate or activate, and soft delete.
struct MemberDetailView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    let memberId: String
    let onClose: () -> Void

    @State var showingEdit = false
    @State var showDeleteConfirm = false
    @State var history: [MemberPlanHistory] = []
    @State var dues: MemberDues?
    @State var payments: [Payment] = []
    @State var showingPayment = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: viewModel.member(id: memberId)?.name ?? "Member", leading: {
                Button("Close", action: onClose)
            })
            if let member = viewModel.member(id: memberId) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        row("Status", member.status == .active ? "Active" : "Inactive")
                        row("Phone", member.phone.isEmpty ? "-" : member.phone)
                        row("Joined", Self.dateText(member.joinedOn))
                        row("Plan", planTitle(member))
                        duesSection(member)
                        MonthlyHistoryView(viewModel: viewModel.payments, member: member, refreshKey: payments.count)
                        row("Billing cycle", member.billingCycle.title)
                        row("Cardio", viewModel.formatted(member.fee.cardio))
                        row("Strength", viewModel.formatted(member.fee.strength))
                        row("Personal training", viewModel.formatted(member.fee.personal))
                        row("Total per cycle", viewModel.formatted(member.fee.total))
                        if !history.isEmpty {
                            Text("Plan history").font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
                            ForEach(history.reversed()) { entry in
                                row(Self.monthText(entry.month), "\(entry.title) · \(viewModel.formatted(entry.fee.total)) \(entry.billingCycle.title.lowercased())")
                            }
                        }
                        if let notes = member.notes { row("Notes", notes) }
                        if let message = viewModel.errorMessage {
                            Text(message).foregroundStyle(theme.base.error)
                        }
                        ManiButton("Edit") { showingEdit = true }
                        Button(member.status == .active ? "Deactivate" : "Activate") {
                            Task { await viewModel.setStatus(id: member.id, member.status == .active ? .inactive : .active) }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        Button("Delete member", role: .destructive) { showDeleteConfirm = true }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .padding(16)
                }
                .task(id: member.updatedAt) {
                    history = await viewModel.planHistory(memberId: member.id)
                    await reloadDues()
                }
                .sheet(isPresented: $showingPayment, onDismiss: { Task { await reloadDues() } }) {
                    RecordPaymentView(
                        viewModel: viewModel.payments,
                        memberId: member.id,
                        suggestedAmount: max(dues?.balance ?? 0, 0),
                        onClose: { showingPayment = false }
                    )
                }
                .sheet(isPresented: $showingEdit) {
                    AddMemberView(viewModel: viewModel, isPresented: $showingEdit, editing: member)
                }
                .confirmationDialog("Delete \(member.name)?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        Task {
                            await viewModel.deleteMember(id: member.id)
                            onClose()
                        }
                    }
                } message: {
                    Text("They will be removed from the list. This can't be undone from the app.")
                }
            } else {
                Spacer()
            }
        }
        .background(theme.base.background)
    }

    @ViewBuilder
    private func duesSection(_ member: Member) -> some View {
        if let dues {
            VStack(alignment: .leading, spacing: 8) {
                Text("Dues").font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
                row("Balance", "\(viewModel.formatted(max(dues.balance, 0))) · \(dues.status.title)")
                row("Charged so far", viewModel.formatted(dues.charged))
                row("Paid", viewModel.formatted(dues.paid))
                ManiButton("Record payment") { showingPayment = true }
                ForEach(payments) { payment in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(viewModel.formatted(payment.amount)) · \(payment.mode.title)")
                                .foregroundStyle(theme.base.text)
                            Text(Self.dateText(payment.paidOn))
                                .font(.footnote)
                                .foregroundStyle(theme.base.textSecondary)
                        }
                        Spacer()
                        Button("Delete", role: .destructive) {
                            Task {
                                await viewModel.payments.deletePayment(id: payment.id)
                                await reloadDues()
                            }
                        }
                        .font(.footnote)
                    }
                }
            }
        }
    }

    private func reloadDues() async {
        dues = await viewModel.payments.dues(memberId: memberId)
        payments = await viewModel.payments.payments(memberId: memberId)
    }

    /// The current plan's name; "Custom" when the fees were typed by hand.
    private func planTitle(_ member: Member) -> String {
        guard let planId = member.planId else { return "Custom" }
        return viewModel.plans.plans.first { $0.id == planId }?.name ?? "Custom"
    }

    /// "2026-12" -> "Dec 2026".
    private static func monthText(_ key: String) -> String {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM"
        parser.timeZone = TimeZone(identifier: "UTC")
        guard let date = parser.date(from: key) else { return key }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: date)
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(theme.base.textSecondary)
            Text(value)
                .foregroundStyle(theme.base.text)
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
