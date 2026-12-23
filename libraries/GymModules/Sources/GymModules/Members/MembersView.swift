import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

public struct MembersView: View {
    @Environment(\.maniTheme) var theme
    @State var viewModel: MembersViewModel
    @State var showingAdd = false
    @State var selectedId: String?

    public init(viewModel: MembersViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Members", trailing: {
                Button { showingAdd = true } label: {
                    Image(systemName: "plus")
                }
                .accessibilityIdentifier("members.add")
            })
            ManiSearchField(text: $viewModel.searchText, placeholder: "Search name or phone")
                .padding(.horizontal, ManiSpacing.lg)
                .padding(.bottom, ManiSpacing.sm)
            filters
            content
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            await viewModel.plans.load()
            await viewModel.load()
            await viewModel.reports.load()
        }
        .sheet(isPresented: $showingAdd) {
            AddMemberView(viewModel: viewModel, isPresented: $showingAdd)
        }
        .sheet(isPresented: Binding(get: { selectedId != nil }, set: { if !$0 { selectedId = nil } })) {
            if let id = selectedId {
                MemberDetailView(viewModel: viewModel, memberId: id, onClose: {
                    selectedId = nil
                    Task { await viewModel.reports.load() }
                })
            }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: ManiSpacing.sm) {
                ForEach(MembersViewModel.Filter.allCases, id: \.self) { option in
                    ManiChip(option.title, isSelected: viewModel.filter == option) { viewModel.filter = option }
                }
            }
            .padding(.horizontal, ManiSpacing.lg)
        }
        .padding(.bottom, ManiSpacing.sm)
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.filteredMembers.isEmpty {
            Spacer()
            if viewModel.members.isEmpty {
                ManiEmptyState(icon: .people, title: "No members yet", message: "Add your first member to start tracking fees.",
                               actionTitle: "Add member", action: { showingAdd = true })
            } else {
                ManiEmptyState(icon: .people, title: "No matching members")
            }
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: ManiSpacing.md) {
                    ForEach(viewModel.filteredMembers) { member in
                        ManiCard(padding: 0) { memberRow(member) }
                    }
                }
                .padding(.horizontal, ManiSpacing.lg)
                // Room for the floating tab bar, so the last card isn't hidden behind it.
                .padding(.bottom, 100)
            }
        }
    }

    /// One member: avatar, name and phone, the plan and when they joined, what is paid so far, and the amount due.
    private func memberRow(_ member: Member) -> some View {
        let row = viewModel.reports.dueRows.first { $0.member.id == member.id }
        let dues = row?.dues
        return Button { selectedId = member.id } label: {
            VStack(alignment: .leading, spacing: ManiSpacing.sm) {
                HStack(alignment: .top, spacing: ManiSpacing.md) {
                    ManiAvatar(initials: member.initials)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.name).font(.headline).lineLimit(1).foregroundStyle(theme.base.text)
                        if !member.phone.isEmpty {
                            Text(member.phone).font(.footnote).foregroundStyle(theme.base.textSecondary)
                        }
                        Text(planLine(member)).font(.footnote).lineLimit(1)
                            .foregroundStyle(hasPlan(member) ? theme.base.textSecondary : theme.base.warning)
                    }
                    Spacer(minLength: ManiSpacing.sm)
                    if let status = badge(member) {
                        ManiStatusBadge(status.text, kind: status.kind)
                    }
                }
                Divider()
                HStack(alignment: .top) {
                    metaCell("Member for", Self.age(since: member.joinedOn))
                    metaCell("Billing", billingText(row))
                    metaCell("Total paid", viewModel.formatted(dues?.paid ?? 0))
                }
            }
            .padding(ManiSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            #if !os(Android)
            .contentShape(Rectangle())
            #endif
        }
        .buttonStyle(.plain)
    }

    private func metaCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(theme.base.textSecondary)
            Text(value).font(.footnote.weight(.semibold)).foregroundStyle(theme.base.text)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Monthly · 1st": how often the plan bills and the day of the month cycles start on, which a custom period can
    /// move away from the joining day.
    private func billingText(_ row: MemberDueRow?) -> String {
        guard let row, hasPlan(row.member), let start = row.nextCycleStart, let months = row.cycleMonths else { return "Not set" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let day = calendar.component(.day, from: Date(timeIntervalSince1970: start))
        let suffix = (day % 100 >= 11 && day % 100 <= 13) ? "th" : (day % 10 == 1 ? "st" : (day % 10 == 2 ? "nd" : (day % 10 == 3 ? "rd" : "th")))
        let every: String
        switch months {
        case 1: every = "Monthly"
        case 3: every = "Quarterly"
        case 6: every = "Half-yearly"
        case 12: every = "Yearly"
        default: every = "\(months)-monthly"
        }
        return "\(every) · \(day)\(suffix)"
    }

    /// How long the member has been with the gym: days under a month, months under a year, then years and months.
    static func age(since joinedOn: Double) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: joinedOn), to: Date())
        let years = max(parts.year ?? 0, 0), months = max(parts.month ?? 0, 0), days = max(parts.day ?? 0, 0)
        if years > 0 { return months > 0 ? "\(years) yr \(months) mo" : "\(years) yr" }
        if months > 0 { return "\(months) \(months == 1 ? "month" : "months")" }
        return days == 0 ? "Today" : "\(days) \(days == 1 ? "day" : "days")"
    }

    private func hasPlan(_ member: Member) -> Bool { member.planId != nil || member.fee.total > 0 }

    /// "Monthly 2026 · ₹3000", the member's plan and what it charges, or "No plan set".
    private func planLine(_ member: Member) -> String {
        guard hasPlan(member) else { return "No plan set" }
        var parts: [String] = []
        if let planId = member.planId, let plan = viewModel.plans.plans.first(where: { $0.id == planId }) {
            parts.append(plan.name)
        } else {
            parts.append("Custom")
        }
        parts.append(viewModel.formatted(member.fee.total))
        return parts.joined(separator: " · ")
    }

    /// "₹1500 due" for a member who owes, "Inactive" for one who left, "Paid up" when everything charged is paid.
    private func badge(_ member: Member) -> (text: String, kind: ManiStatusKind)? {
        let due = viewModel.dueBalance(member.id)
        if due > 0 { return ("\(viewModel.formatted(due)) due", .error) }
        if member.status == .inactive { return ("Inactive", .neutral) }
        if let dues = viewModel.reports.dueRows.first(where: { $0.member.id == member.id })?.dues, dues.charged > 0 { return ("Paid up", .success) }
        return nil
    }
}
