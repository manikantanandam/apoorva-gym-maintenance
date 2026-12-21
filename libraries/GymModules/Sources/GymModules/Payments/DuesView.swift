import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// Members who owe money, largest balance first. Tap one to see their payments and record a new one.
enum DuesSort: CaseIterable {
    case balance
    case overdue
    case name

    var title: String {
        switch self {
        case .balance: "Highest due"
        case .overdue: "Most overdue"
        case .name: "Name"
        }
    }
}

public struct DuesView: View {
    @Environment(\.maniTheme) var theme
    @State var viewModel: PaymentsViewModel
    let membersViewModel: MembersViewModel
    @State var selectedId: String?
    @State var sort: DuesSort = .balance
    /// Each owing member's unpaid cycles, oldest first, by member id.
    @State var pending: [String: [PendingCycle]] = [:]

    public init(viewModel: PaymentsViewModel, membersViewModel: MembersViewModel) {
        _viewModel = State(initialValue: viewModel)
        self.membersViewModel = membersViewModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Dues")
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    hero
                    sortBar
                    content
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            await membersViewModel.load()
            await viewModel.load()
            await loadPending()
        }
        .sheet(isPresented: Binding(get: { selectedId != nil }, set: { if !$0 { selectedId = nil } })) {
            if let id = selectedId {
                MemberDetailView(viewModel: membersViewModel, memberId: id, onClose: {
                    selectedId = nil
                    Task {
                        await viewModel.load()
                        await loadPending()
                    }
                })
            }
        }
    }

    private var hero: some View {
        ManiCard {
            VStack(spacing: ManiSpacing.sm) {
                ManiHeroAmount(viewModel.formatted(viewModel.totalOutstanding), caption: "Outstanding", icon: .cashIn)
                ManiStatusBadge(
                    viewModel.owingRows.isEmpty ? "All paid up" : "\(viewModel.owingRows.count) \(viewModel.owingRows.count == 1 ? "member owes" : "members owe")",
                    kind: viewModel.owingRows.isEmpty ? .success : .error
                )
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.owingRows.isEmpty {
            ManiCard {
                ManiEmptyState(
                    icon: .checkCircle,
                    title: viewModel.rows.isEmpty ? "No members yet" : "Everyone is paid up",
                    message: viewModel.rows.isEmpty ? "Add members to start tracking dues." : "Nothing is pending right now."
                )
            }
        } else {
            VStack(spacing: ManiSpacing.md) {
                ForEach(sortedRows) { row in
                    dueCard(row)
                }
            }
        }
    }

    @ViewBuilder
    private var sortBar: some View {
        if viewModel.owingRows.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ManiSpacing.sm) {
                    ForEach(DuesSort.allCases, id: \.self) { option in
                        ManiChip(option.title, isSelected: sort == option) { sort = option }
                    }
                }
            }
        }
    }

    private var sortedRows: [MemberDueRow] {
        let rows = viewModel.owingRows
        switch sort {
        case .balance:
            return rows.sorted { $0.dues.balance > $1.dues.balance }
        case .overdue:
            // Oldest unpaid cycle first; members whose cycles have not loaded yet go last.
            func start(_ row: MemberDueRow) -> Date {
                guard let first = pending[row.member.id]?.first, let date = Self.cycleStart(first, joinedOn: row.member.joinedOn) else { return .distantFuture }
                return date
            }
            return rows.sorted { start($0) < start($1) }
        case .name:
            return rows.sorted { $0.member.name.localizedCaseInsensitiveCompare($1.member.name) == .orderedAscending }
        }
    }

    private func dueCard(_ row: MemberDueRow) -> some View {
        let dues = row.dues
        let progress = dues.charged > 0 ? min(max(Double(dues.paid) / Double(dues.charged), 0), 1) : 0
        let tint = dues.status == .partial ? theme.base.warning : theme.base.error
        return Button(action: { selectedId = row.member.id }) {
            ManiCard {
                VStack(alignment: .leading, spacing: ManiSpacing.md) {
                    HStack(spacing: ManiSpacing.md) {
                        ManiAvatar(initials: row.member.initials)
                        VStack(alignment: .leading, spacing: ManiSpacing.xs) {
                            Text(row.member.name)
                                .font(theme.typography.body)
                                .foregroundStyle(theme.base.text)
                            ManiStatusBadge(dues.status == .partial ? "Partial" : "Unpaid",
                                            kind: dues.status == .partial ? .warning : .error, size: .compact)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: ManiSpacing.xs) {
                            Text(viewModel.formatted(dues.balance))
                                .font(theme.typography.kpiValue)
                                .foregroundStyle(tint)
                            Text("due")
                                .font(theme.typography.secondary)
                                .foregroundStyle(theme.base.textSecondary)
                        }
                    }
                    ProgressView(value: progress)
                        .tint(tint)
                    HStack {
                        Text("Paid \(viewModel.formatted(dues.paid)) of \(viewModel.formatted(dues.charged))")
                            .font(theme.typography.secondary)
                            .foregroundStyle(theme.base.textSecondary)
                        Spacer()
                        Text("\(Int(progress * 100))%")
                            .font(theme.typography.secondary.monospacedDigit())
                            .foregroundStyle(tint)
                    }
                    if let cycles = pending[row.member.id], let first = cycles.first,
                       let start = Self.cycleStart(first, joinedOn: row.member.joinedOn) {
                        cycleFooter(member: row.member, cycles: cycles, start: start)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// How the member is billed, which cycle the dues start from, and how long ago it began.
    private func cycleFooter(member: Member, cycles: [PendingCycle], start: Date) -> some View {
        let days = max(Self.calendar.dateComponents([.day], from: start, to: Date()).day ?? 0, 0)
        let late: Color = days > 30 ? theme.base.error : (days > 7 ? theme.base.warning : theme.base.textSecondary)
        let joinDay = Self.calendar.component(.day, from: Date(timeIntervalSince1970: member.joinedOn))
        let daysText = days == 0 ? "Due today" : (days == 1 ? "1 day" : "\(days) days")
        return VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            HStack(spacing: ManiSpacing.sm) {
                IconView(.calendar, size: 14, color: theme.accent.accent)
                Text("\(member.billingCycle.title) · \(Self.ordinal(joinDay)) of the month")
                    .font(theme.typography.secondary)
                    .foregroundStyle(theme.base.textSecondary)
                Spacer()
                if cycles.count > 1 {
                    ManiStatusBadge("\(cycles.count) cycles", kind: .error, size: .tiny)
                }
            }
            Divider()
            HStack(spacing: ManiSpacing.sm) {
                Text("Pending from \(Self.dateText(start))")
                    .font(theme.typography.secondary)
                    .foregroundStyle(theme.base.text)
                Spacer()
                Text(daysText)
                    .font(theme.typography.secondary)
                    .foregroundStyle(late)
                    .padding(.horizontal, ManiSpacing.sm)
                    .padding(.vertical, ManiSpacing.xs)
                    .background(late.opacity(0.12), in: Capsule())
            }
        }
        .padding(ManiSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.base.background, in: RoundedRectangle(cornerRadius: theme.radii.chip))
    }

    private static func ordinal(_ day: Int) -> String {
        let suffix = (11...13).contains(day % 100) ? "th" : (day % 10 == 1 ? "st" : (day % 10 == 2 ? "nd" : (day % 10 == 3 ? "rd" : "th")))
        return "\(day)\(suffix)"
    }

    private func loadPending() async {
        var result: [String: [PendingCycle]] = [:]
        for row in viewModel.owingRows {
            result[row.member.id] = await viewModel.pendingMonths(memberId: row.member.id)
        }
        pending = result
    }

    /// Cycles run on the member's joining day of the month, in UTC like the stored month keys.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// The cycle's first day: its start month with the day-of-month the member joined on, kept inside short months.
    private static func cycleStart(_ cycle: PendingCycle, joinedOn: Double) -> Date? {
        let parts = cycle.startMonth.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]),
              let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let length = calendar.range(of: .day, in: .month, for: first)?.count else { return nil }
        let joinDay = calendar.component(.day, from: Date(timeIntervalSince1970: joinedOn))
        return calendar.date(from: DateComponents(year: year, month: month, day: min(joinDay, length)))
    }

    private static func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM yy"
        formatter.timeZone = calendar.timeZone
        return formatter.string(from: date)
    }
}
