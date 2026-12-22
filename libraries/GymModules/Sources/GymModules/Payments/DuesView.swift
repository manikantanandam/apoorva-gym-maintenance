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
    /// Each owing member's most recent payment, by member id. Absent when they have never paid.
    @State var lastPayment: [String: Payment] = [:]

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
        let cycles = pending[row.member.id] ?? []
        return Button(action: { selectedId = row.member.id }) {
            ManiCard {
                VStack(alignment: .leading, spacing: ManiSpacing.md) {
                    HStack(spacing: ManiSpacing.md) {
                        ManiAvatar(initials: row.member.initials)
                        VStack(alignment: .leading, spacing: ManiSpacing.xs) {
                            Text(row.member.name)
                                .font(theme.typography.body)
                                .foregroundStyle(theme.base.text)
                            HStack(spacing: ManiSpacing.xs) {
                                ManiStatusBadge(dues.status == .partial ? "Partial" : "Unpaid",
                                                kind: dues.status == .partial ? .warning : .error, size: .compact)
                                if cycles.count > 1 {
                                    ManiStatusBadge("\(cycles.count) cycles", kind: .neutral, size: .compact)
                                }
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(viewModel.formatted(dues.balance))
                                .font(theme.typography.kpiValue)
                                .foregroundStyle(tint)
                            Text("of \(viewModel.formatted(dues.charged)) charged")
                                .font(.caption2)
                                .foregroundStyle(theme.base.textSecondary)
                        }
                    }
                    cycleRows(cycles)
                    // The bar only says something once a part has been paid.
                    if dues.paid > 0 {
                    VStack(alignment: .leading, spacing: ManiSpacing.xs) {
                        progressBar(progress, tint: tint)
                        HStack {
                            Text("\(viewModel.formatted(dues.paid)) paid of \(viewModel.formatted(dues.charged))")
                                .font(theme.typography.secondary)
                                .foregroundStyle(theme.base.textSecondary)
                            Spacer()
                            Text("\(Int(progress * 100))%")
                                #if os(Android)
                                .font(theme.typography.secondary)
                                #else
                                .font(theme.typography.secondary.monospacedDigit())
                                #endif
                                .foregroundStyle(tint)
                        }
                    }
                    }
                    if let first = cycles.first, let start = Self.cycleStart(first, joinedOn: row.member.joinedOn) {
                        cycleFooter(member: row.member, start: start, next: row.nextCycleStart, last: lastPayment[row.member.id])
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// One line per unpaid cycle on a soft panel: a number, its first and last day with how long it is, and what is
    /// still owed on it.
    @ViewBuilder
    private func cycleRows(_ cycles: [PendingCycle]) -> some View {
        if !cycles.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(cycles.enumerated()), id: \.element.id) { index, cycle in
                    HStack(spacing: ManiSpacing.sm) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(theme.base.textSecondary)
                            .frame(width: 22, height: 22)
                            .background(theme.base.border.opacity(0.6), in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(DueReminder.fullLabel(cycle))
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(theme.base.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Text(cycle.months == 1 ? "1 month" : "\(cycle.months) months")
                                .font(.caption2)
                                .foregroundStyle(theme.base.textSecondary)
                        }
                        Spacer(minLength: ManiSpacing.sm)
                        Text(viewModel.formatted(cycle.balance))
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(theme.base.text)
                    }
                    .padding(.vertical, ManiSpacing.sm)
                    if index < cycles.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, ManiSpacing.md)
            .background(theme.base.background.opacity(0.5), in: RoundedRectangle(cornerRadius: theme.radii.chip))
        }
    }

    /// A slim paid-so-far bar. Drawn by hand so it looks the same on iOS and Android.
    private func progressBar(_ progress: Double, tint: Color) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.base.border)
                Capsule().fill(tint).frame(width: max(proxy.size.width * progress, progress > 0 ? 6 : 0))
            }
        }
        .frame(height: 6)
    }

    /// Three columns: how the member is billed, when the next bill falls, and how long the oldest unpaid cycle has been
    /// waiting (tinted by how late it is). The last payment sits under them.
    private func cycleFooter(member: Member, start: Date, next: Double?, last: Payment?) -> some View {
        let days = max(Self.calendar.dateComponents([.day], from: start, to: Date()).day ?? 0, 0)
        let late: Color = days > 30 ? theme.base.error : (days > 7 ? theme.base.warning : theme.base.textSecondary)
        // The billing day is the day the cycles start on, which a custom period can move away from the joining day.
        let billingDay = next.map { Self.calendar.component(.day, from: Date(timeIntervalSince1970: $0)) }
            ?? Self.calendar.component(.day, from: start)
        let daysText = days == 0 ? "Today" : (days == 1 ? "1 day" : "\(days) days")
        return VStack(alignment: .leading, spacing: ManiSpacing.md) {
            HStack(alignment: .top) {
                footerCell("Billing", "\(member.billingCycle.title) · \(Self.ordinal(billingDay))", color: theme.base.text)
                footerCell("Next bill", next.map { Self.dateText(Date(timeIntervalSince1970: $0)) } ?? "-", color: theme.base.text)
                footerCell("Overdue", daysText, color: late)
            }
            Divider()
            HStack(spacing: ManiSpacing.sm) {
                IconView(.receipt, size: 14, color: theme.base.textSecondary)
                Text(last.map { "Last paid \(Self.dateText(Date(timeIntervalSince1970: $0.paidOn)))" } ?? "No payments yet")
                    .font(theme.typography.secondary)
                    .foregroundStyle(theme.base.textSecondary)
                Spacer()
                if let bill = last?.billNumber {
                    Text("Bill \(bill)")
                        .font(theme.typography.secondary)
                        .foregroundStyle(theme.accent.accent)
                        .padding(.horizontal, ManiSpacing.sm)
                        .padding(.vertical, ManiSpacing.xs)
                        .background(theme.accent.accent.opacity(0.12), in: Capsule())
                }
            }
        }
        .padding(ManiSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.base.background, in: RoundedRectangle(cornerRadius: theme.radii.chip))
    }

    private func footerCell(_ title: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(theme.base.textSecondary)
            Text(value).font(.footnote.weight(.semibold)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func ordinal(_ day: Int) -> String {
        let suffix = (11...13).contains(day % 100) ? "th" : (day % 10 == 1 ? "st" : (day % 10 == 2 ? "nd" : (day % 10 == 3 ? "rd" : "th")))
        return "\(day)\(suffix)"
    }

    private func loadPending() async {
        var result: [String: [PendingCycle]] = [:]
        var last: [String: Payment] = [:]
        for row in viewModel.owingRows {
            result[row.member.id] = await viewModel.pendingMonths(memberId: row.member.id)
            let payments = await viewModel.payments(memberId: row.member.id)
            last[row.member.id] = payments.filter { !$0.isDeleted }.max { $0.paidOn < $1.paidOn }
        }
        pending = result
        lastPayment = last
    }

    /// Cycles run on the member's joining day of the month, in UTC like the stored month keys.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return calendar
    }()

    /// The cycle's first day: its start month with the day-of-month the member joined on, kept inside short months.
    private static func cycleStart(_ cycle: PendingCycle, joinedOn: Double) -> Date? {
        if let start = cycle.startDate { return Date(timeIntervalSince1970: start) }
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
