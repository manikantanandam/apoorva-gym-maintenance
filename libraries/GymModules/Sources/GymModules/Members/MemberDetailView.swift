import SwiftUI
import GymModels
import GymServices
import ManiSwiftUIComponents

/// One member: who they are, what they owe, their plan, and the actions that go with it.
struct MemberDetailView: View {
    @Environment(\.maniTheme) var theme
    @Environment(\.openURL) var openURL
    let viewModel: MembersViewModel
    let memberId: String
    let onClose: () -> Void

    @State var showingEdit = false
    @State var showDeleteConfirm = false
    @State var timeline: [PlanTimelineRow] = []
    @State var timelineRow: PlanTimelineRow?
    @State var setPlanRow: PlanTimelineRow?
    @State var dues: MemberDues?
    @State var pending: [PendingCycle] = []
    @State var showingPayment = false
    @State var showingPaymentHistory = false
    @State var discounts: [MemberDiscount] = []
    @State var discountSheet: DiscountSheet?

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Member", leading: {
                Button("Close", action: onClose)
            }, trailing: {
                Button("Edit") { showingEdit = true }
            })
            if let member = viewModel.member(id: memberId) {
                ScrollView {
                    VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                        header(member)
                        duesTiles
                        actions(member)
                        discountsSection
                        planSection(member)
                        PlanTimelineSection(rows: timeline, formatted: viewModel.formatted, onSelect: { timelineRow = $0 })
                        if let notes = member.notes {
                            GymSection("Notes") { Text(notes).foregroundStyle(theme.base.text) }
                        }
                        if let message = viewModel.errorMessage {
                            Text(message).foregroundStyle(theme.base.error)
                        }
                        footer(member)
                    }
                    .padding(ManiSpacing.lg)
                }
                .task(id: member.updatedAt) {
                    await reloadDues()
                }
                .sheet(isPresented: $showingPayment, onDismiss: { Task { await reloadDues() } }) {
                    RecordPaymentView(viewModel: viewModel.payments, memberId: member.id, onClose: { showingPayment = false })
                }
                .sheet(isPresented: $showingPaymentHistory, onDismiss: { Task { await reloadDues() } }) {
                    PaymentHistoryView(viewModel: viewModel.payments, member: member, onClose: { showingPaymentHistory = false })
                }
                .sheet(item: $discountSheet, onDismiss: { Task { await reloadDues() } }) { sheet in
                    DiscountFormView(viewModel: viewModel.payments, member: member, planTitle: planTitle(member), editing: sheet.discount, initialStartMonth: sheet.startMonth,
                                     onClose: { discountSheet = nil })
                }
                .confirmationDialog(timelineRow.map { PlanTimelineSection.label($0) } ?? "", isPresented: Binding(get: { timelineRow != nil }, set: { if !$0 { timelineRow = nil } }), titleVisibility: .visible) {
                    if let row = timelineRow, !row.isLocked {
                        Button("Set plan from here") { setPlanRow = row }
                        Button("Add offer") { discountSheet = DiscountSheet(discount: nil, startMonth: row.startMonth) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    if timelineRow?.isLocked == true {
                        Text("This cycle has a payment, so its plan and offers are locked.")
                    }
                }
                .sheet(item: $setPlanRow, onDismiss: { Task { await reloadDues() } }) { row in
                    SetPlanSheet(viewModel: viewModel, memberId: member.id, row: row, onClose: { setPlanRow = nil })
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
        .background(theme.base.background.ignoresSafeArea())
    }

    private func header(_ member: Member) -> some View {
        ManiCard {
            VStack(spacing: ManiSpacing.sm) {
                ManiAvatar(initials: member.initials, size: 72)
                Text(member.name).font(.title2.weight(.semibold)).foregroundStyle(theme.base.text)
                if !member.phone.isEmpty {
                    Text(member.phone).font(.subheadline).foregroundStyle(theme.base.textSecondary)
                }
                HStack(spacing: ManiSpacing.sm) {
                    ManiStatusBadge(member.status == .active ? "Active" : "Inactive", kind: member.status == .active ? .success : .neutral)
                    ManiStatusBadge(planTitle(member), kind: .neutral)
                }
                Text("Joined \(Self.dateText(member.joinedOn))").font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var duesTiles: some View {
        if let dues {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: ManiSpacing.md), GridItem(.flexible(), spacing: ManiSpacing.md), GridItem(.flexible(), spacing: ManiSpacing.md)], spacing: ManiSpacing.md) {
                ManiKPITile(title: "Balance", value: viewModel.formatted(max(dues.balance, 0)), isHighlighted: dues.balance > 0)
                ManiKPITile(title: "Paid", value: viewModel.formatted(dues.paid))
                ManiKPITile(title: "Charged", value: viewModel.formatted(dues.charged))
            }
        }
    }

    private func actions(_ member: Member) -> some View {
        VStack(spacing: ManiSpacing.sm) {
            ManiButton("Record payment") { showingPayment = true }
            HStack(spacing: ManiSpacing.sm) {
                actionChip("Payment history") { showingPaymentHistory = true }
                if !pending.isEmpty, let link = reminderLink(member, sms: false) {
                    actionChip("WhatsApp reminder") { viewModel.analytics.log(.reminderSent(channel: "whatsapp")); openURL(link) }
                }
                if !pending.isEmpty, let link = reminderLink(member, sms: true) {
                    actionChip("SMS") { viewModel.analytics.log(.reminderSent(channel: "sms")); openURL(link) }
                }
            }
        }
    }

    private func actionChip(_ title: String, action: @escaping () -> Void) -> some View {
        ManiChip(title, action: action)
    }

    @ViewBuilder
    /// Discount runs, newest first. A running one can be ended; an ended one can be resumed as a new run.
    private var discountsSection: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            GymHeading("Discounts")
            ManiCard {
                VStack(alignment: .leading, spacing: ManiSpacing.md) {
                    if discounts.isEmpty {
                        Text("No discounts. Add one for a run of months.").foregroundStyle(theme.base.textSecondary)
                    }
                    ForEach(discounts.reversed()) { discount in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(discount.label(currency: viewModel.currency)).foregroundStyle(theme.base.text)
                                Text(range(discount)).font(.footnote).foregroundStyle(theme.base.textSecondary)
                                if let split = discount.split {
                                    Text("Cardio \(viewModel.formatted(split.cardio)) · Strength \(viewModel.formatted(split.strength)) · PT \(viewModel.formatted(split.personal))")
                                        .font(.footnote).foregroundStyle(theme.base.textSecondary)
                                }
                                if let note = discount.note {
                                    Text(note).font(.footnote).foregroundStyle(theme.base.textSecondary)
                                }
                            }
                            Spacer()
                            HStack(spacing: ManiSpacing.sm) {
                                ManiChip("Edit") {
                                    discountSheet = DiscountSheet(discount: discount)
                                }
                                ManiChip("Remove") {
                                    Task {
                                        viewModel.payments.errorMessage = nil
                                        if await viewModel.payments.removeDiscount(id: discount.id) { await reloadDues() }
                                    }
                                }
                            }
                        }
                    }
                    if let message = viewModel.payments.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(theme.base.error)
                    }
                    ManiChip("Add discount") {
                        discountSheet = DiscountSheet(discount: nil)
                    }
                }
            }
        }
    }

    /// "Jan 2026 - Mar 2026", or "Jan 2026 onwards" while it is still running.
    private func range(_ discount: MemberDiscount) -> String {
        guard let to = discount.toMonth else { return "\(Self.monthText(discount.fromMonth)) onwards" }
        return "\(Self.monthText(discount.fromMonth)) - \(Self.monthText(to))"
    }

    private func planSection(_ member: Member) -> some View {
        VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            GymHeading("Plan")
            ManiKeyValueSummary(rows: [
                ManiKeyValue("Plan", planTitle(member)),
                ManiKeyValue("Billing cycle", member.billingCycle.title),
                ManiKeyValue("Cardio", viewModel.formatted(member.fee.cardio)),
                ManiKeyValue("Strength", viewModel.formatted(member.fee.strength)),
                ManiKeyValue("Personal training", viewModel.formatted(member.fee.personal)),
                ManiKeyValue("Total per cycle", viewModel.formatted(member.fee.total))
            ])
        }
    }

    private func footer(_ member: Member) -> some View {
        VStack(spacing: ManiSpacing.xs) {
            Button(member.status == .active ? "Deactivate member" : "Activate member") {
                Task { await viewModel.setStatus(id: member.id, member.status == .active ? .inactive : .active) }
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, ManiSpacing.sm)
            Button("Delete member", role: .destructive) { showDeleteConfirm = true }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, ManiSpacing.sm)
        }
    }

    /// A WhatsApp or SMS link with the reminder text, or nil when the member has no usable phone number.
    private func reminderLink(_ member: Member, sms: Bool) -> URL? {
        let text = DueReminder.message(memberName: member.name, pending: pending, currency: viewModel.currency, gymName: viewModel.gymName)
        return sms
            ? DueReminder.smsURL(phone: member.phone, currency: viewModel.currency, message: text)
            : DueReminder.whatsAppURL(phone: member.phone, currency: viewModel.currency, message: text)
    }

    private func reloadDues() async {
        dues = await viewModel.payments.dues(memberId: memberId)
        pending = await viewModel.payments.pendingMonths(memberId: memberId)
        timeline = await viewModel.payments.planTimeline(memberId: memberId)
        discounts = await viewModel.payments.discounts(memberId: memberId)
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

    /// Stored in UTC; shown in the device's time zone.
    private static func dateText(_ epoch: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: Date(timeIntervalSince1970: epoch))
    }
}

/// What the discount form is opened for. Carrying the discount in the item means the form is built with it, never with a stale value.
struct DiscountSheet: Identifiable {
    let discount: MemberDiscount?
    /// For a new discount opened from a timeline row: the cycle to start from.
    var startMonth: String?
    var id: String { discount?.id ?? "new \(startMonth ?? "")" }
}
