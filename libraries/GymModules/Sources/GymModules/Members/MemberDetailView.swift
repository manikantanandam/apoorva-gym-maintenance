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
    @State var setPlanRequest: SetPlanRequest?
    @State var dues: MemberDues?
    @State var pending: [PendingCycle] = []
    @State var showingPayment = false
    @State var showingPaymentHistory = false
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
                        PlanTimelineSection(
                            rows: timeline, currency: viewModel.currency, formatted: viewModel.formatted,
                            errorMessage: viewModel.payments.errorMessage,
                            onSetPlan: { setPlanRequest = SetPlanRequest(row: $0, allUnpaid: false) },
                            onAddOffer: { discountSheet = DiscountSheet(discount: nil, card: PlanDiscountCard(group: $0, isCurrent: $1)) },
                            onEditOffer: { offer in
                                let groups = PlanTimelineGroup.displayed(timeline)
                                if let group = groups.first(where: { $0.offers.contains { $0.id == offer.id } }) {
                                    discountSheet = DiscountSheet(discount: offer, card: PlanDiscountCard(group: group, isCurrent: group.id == groups.last?.id))
                                }
                            },
                            onRemoveOffer: { offer in
                                Task {
                                    viewModel.payments.errorMessage = nil
                                    if await viewModel.payments.removeDiscount(id: offer.id) { await reloadDues() }
                                }
                            }
                        )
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
                    DiscountFormView(viewModel: viewModel.payments, member: member, card: sheet.card, editing: sheet.discount,
                                     onClose: { discountSheet = nil })
                }
                .sheet(item: $setPlanRequest, onDismiss: { Task { await reloadDues() } }) { request in
                    SetPlanSheet(viewModel: viewModel, memberId: member.id, rows: timeline, request: request, onClose: { setPlanRequest = nil })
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
            VStack(alignment: .leading, spacing: ManiSpacing.md) {
                HStack(spacing: ManiSpacing.md) {
                    ManiAvatar(initials: member.initials, size: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(member.name).font(.title3.weight(.semibold)).foregroundStyle(theme.base.text)
                        if !member.phone.isEmpty {
                            Text(member.phone).font(.subheadline).foregroundStyle(theme.base.textSecondary)
                        }
                        HStack(spacing: ManiSpacing.sm) {
                            ManiStatusBadge(member.status == .active ? "Active" : "Inactive", kind: member.status == .active ? .success : .neutral)
                            ManiStatusBadge(currentPlanTitle(member), kind: currentRow.map { $0.isPaused || !$0.hasPlan } ?? false ? .warning : .neutral)
                        }
                    }
                    Spacer()
                }
                Divider()
                HStack(alignment: .top) {
                    feeCell("Cardio", billedFee(member).cardio)
                    feeCell("Strength", billedFee(member).strength)
                    feeCell("Personal", billedFee(member).personal)
                }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Total per cycle").font(.footnote).foregroundStyle(theme.base.textSecondary)
                        Text(currentPlanLine(member)).font(.caption).foregroundStyle(theme.base.textSecondary)
                    }
                    Spacer()
                    Text(viewModel.formatted(billedFee(member).total)).font(.title2.weight(.bold)).foregroundStyle(theme.base.text)
                }
                Divider()
                HStack(alignment: .top) {
                    metaCell("Joined", Self.dateText(member.joinedOn))
                    if let billing = billingInfo {
                        metaCell("Billing day", billing.day)
                        metaCell("Next bill", billing.next)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// A small caption over a value, one of three equal columns.
    private func metaCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(theme.base.textSecondary)
            Text(value).font(.footnote.weight(.semibold)).foregroundStyle(theme.base.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func feeCell(_ title: String, _ amount: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(theme.base.textSecondary)
            Text(viewModel.formatted(amount)).font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
    }

    /// The latest cycle that has begun. The member's own plan fields keep the last plan after a pause, so the header
    /// reads the timeline instead.
    private var currentRow: PlanTimelineRow? { timeline.last { !$0.isUpcoming } }

    private func currentPlanTitle(_ member: Member) -> String {
        guard let row = currentRow else { return planTitle(member) }
        if row.isPaused { return "No plan" }
        return row.hasPlan ? planTitle(member) : "No plan"
    }

    /// The day cycles start on now ("1st"), which a custom period can move away from the joining day, and when the next
    /// cycle starts.
    private var billingInfo: (day: String, next: String)? {
        guard let next = timeline.last(where: { $0.isUpcoming }) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let day = calendar.component(.day, from: Date(timeIntervalSince1970: next.startDate))
        let suffix = (day % 100 >= 11 && day % 100 <= 13) ? "th" : (day % 10 == 1 ? "st" : (day % 10 == 2 ? "nd" : (day % 10 == 3 ? "rd" : "th")))
        return ("\(day)\(suffix)", Self.dateText(next.startDate))
    }

    private func currentPlanLine(_ member: Member) -> String {
        guard let row = currentRow, row.isPaused || !row.hasPlan else { return member.billingCycle.title }
        return row.isPaused ? "No plan" : "No plan set"
    }

    /// What the member is billed per cycle now: nothing while paused or without a plan.
    private func billedFee(_ member: Member) -> MemberFee {
        guard let row = currentRow, row.isPaused || !row.hasPlan else { return member.fee }
        return MemberFee()
    }

    /// The current plan's name; "Custom" when the fees were typed by hand.
    private func planTitle(_ member: Member) -> String {
        guard let planId = member.planId else { return "Custom" }
        return viewModel.plans.plans.first { $0.id == planId }?.name ?? "Custom"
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
    /// The plan card the discount is for.
    let card: PlanDiscountCard
    var id: String { discount?.id ?? "new \(card.rows.first?.startMonth ?? "")" }
}
