import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// One row per billing cycle: the plan it is on, what the offers took off, what it charges and whether it is paid.
/// Tapping a row opens its actions (set the plan from here, add an offer).
struct PlanTimelineSection: View {
    @Environment(\.maniTheme) var theme
    let rows: [PlanTimelineRow]
    let formatted: (Int) -> String
    let onSelect: (PlanTimelineRow) -> Void

    var body: some View {
        if !rows.isEmpty {
            GymSection("Plan timeline") {
                ForEach(rows) { row in
                    Button { onSelect(row) } label: { rowView(row) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private func rowView(_ row: PlanTimelineRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(Self.label(row)).fontWeight(.semibold).foregroundStyle(theme.base.text)
                Spacer()
                Text(formatted(row.charged)).fontWeight(.semibold).foregroundStyle(theme.base.text)
            }
            if row.hasPlan {
                Text("\(row.planName ?? "Custom") · \(row.billingCycle.title) · \(formatted(row.gross)) per cycle")
                    .font(.footnote).foregroundStyle(theme.base.textSecondary)
            } else {
                Text("No plan set · tap to set one").font(.footnote).foregroundStyle(theme.base.error)
            }
            if row.discount > 0 {
                Text("Offer −\(formatted(row.discount))").font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
            Text(statusText(row)).font(.footnote).foregroundStyle(theme.base.textSecondary)
            if let note = row.note {
                Text(note).font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private func statusText(_ row: PlanTimelineRow) -> String {
        if row.isUpcoming { return "Next cycle" }
        switch row.status {
        case .paid: return "Paid"
        case .partial: return "Partly paid · \(formatted(row.balance)) due"
        case .unpaid: return "Unpaid"
        }
    }

    /// "Jul 2026" for a one-month cycle, "Aug to Oct 2026" for a longer one.
    static func label(_ row: PlanTimelineRow) -> String {
        guard row.months > 1 else { return monthText(row.startMonth) }
        return monthText(row.startMonth) + " to " + monthText(row.lastMonth)
    }

    static func monthText(_ key: String) -> String {
        let parser = DateFormatter()
        parser.dateFormat = "yyyy-MM"
        parser.timeZone = TimeZone(identifier: "UTC")
        guard let date = parser.date(from: key) else { return key }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter.string(from: date)
    }
}

/// Picks one of the gym's plans for a timeline row. The plan runs from that cycle until the member's next plan entry.
struct SetPlanSheet: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    let memberId: String
    let row: PlanTimelineRow
    let onClose: () -> Void

    @State var selectedPlanId = ""
    @State var reason = ""
    @State var isSaving = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Set plan", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    GymSection("From \(PlanTimelineSection.label(row))") {
                        if viewModel.plans.activePlans.isEmpty {
                            Text("The gym has no plans yet. Add one in Gym details.").foregroundStyle(theme.base.textSecondary)
                        }
                        ForEach(viewModel.plans.activePlans) { plan in
                            Button { selectedPlanId = plan.id } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(plan.name).foregroundStyle(theme.base.text)
                                        Text("\(plan.billingCycle.title) · \(viewModel.formatted(plan.fee.total))")
                                            .font(.footnote).foregroundStyle(theme.base.textSecondary)
                                    }
                                    Spacer()
                                    if selectedPlanId == plan.id { Image(systemName: "checkmark").foregroundStyle(theme.base.text) }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        ManiInputField(label: "Reason", text: $reason, placeholder: "Optional")
                        Text("The plan applies from this cycle until the member's next plan change. Offers stay as they are. A plan can't run over a bill that already has payments.")
                            .font(.footnote).foregroundStyle(theme.base.textSecondary)
                    }
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !selectedPlanId.isEmpty && !isSaving) {
                        Task {
                            isSaving = true
                            let saved = await viewModel.setPlan(memberId: memberId, planId: selectedPlanId, fromMonth: row.startMonth, reason: reason)
                            isSaving = false
                            if saved { onClose() }
                        }
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task { viewModel.errorMessage = nil }
    }
}
