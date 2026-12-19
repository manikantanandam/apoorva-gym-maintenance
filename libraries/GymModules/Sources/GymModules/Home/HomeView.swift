import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// The Home tab: how the gym stands today. Money first, then members, dues, plans and the latest payments.
public struct HomeView: View {
    @Environment(\.maniTheme) var theme
    @State var members: MembersViewModel

    private static let monthNames = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    public init(members: MembersViewModel) {
        _members = State(initialValue: members)
    }

    private var snapshot: GymSnapshot {
        GymSnapshot.make(
            members: members.members,
            plans: members.plans.plans,
            payments: members.reports.payments,
            dues: members.reports.dueRows.map { $0.dues },
            now: Date().timeIntervalSince1970
        )
    }

    public var body: some View {
        let snapshot = snapshot
        VStack(spacing: 0) {
            ManiAppBar(title: members.gymName.isEmpty ? "Home" : members.gymName)
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    hero(snapshot)
                    tiles(snapshot)
                    paidUpMeter(snapshot)
                    plansSection(snapshot)
                    recentSection(snapshot)
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            await members.load()
            await members.plans.load()
            await members.reports.load()
        }
    }

    private func hero(_ s: GymSnapshot) -> some View {
        ManiCard {
            VStack(spacing: ManiSpacing.sm) {
                ManiHeroAmount(members.reports.formatted(s.collectedThisMonth), caption: "Collected in \(currentMonthName)", icon: .wallet)
                if s.collectedLastMonth > 0 || s.collectedThisMonth > 0 {
                    ManiStatusBadge(comparison(s), kind: s.collectedThisMonth >= s.collectedLastMonth ? .success : .neutral)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func tiles(_ s: GymSnapshot) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: ManiSpacing.md), GridItem(.flexible(), spacing: ManiSpacing.md)], spacing: ManiSpacing.md) {
            ManiKPITile(title: "Outstanding", value: members.reports.formatted(s.outstanding), isHighlighted: s.outstanding > 0)
            ManiKPITile(title: "Active members", value: String(s.activeMembers))
            ManiKPITile(title: "Owing dues", value: String(s.partlyPaid + s.unpaid))
            ManiKPITile(title: "Joined this month", value: String(s.joinedThisMonth))
        }
    }

    @ViewBuilder
    private func paidUpMeter(_ s: GymSnapshot) -> some View {
        let total = s.paidUp + s.partlyPaid + s.unpaid
        if total > 0 {
            ManiCard {
                ManiProgressMeter(label: "\(s.paidUp) of \(total) members paid up", value: Double(s.paidUp), total: Double(total), warnAt: 0.5)
            }
        }
    }

    @ViewBuilder
    private func plansSection(_ s: GymSnapshot) -> some View {
        if !s.planCounts.isEmpty {
            GymSection("Active members by plan") {
                ForEach(s.planCounts, id: \.name) { item in
                    ManiBreakdownRow(label: item.name, value: String(item.count))
                }
            }
        }
    }

    private func recentSection(_ s: GymSnapshot) -> some View {
        VStack(alignment: .leading, spacing: ManiSpacing.sm) {
            GymHeading("Recent payments")
            if s.recentPayments.isEmpty {
                ManiCard {
                    ManiEmptyState(icon: .wallet, title: "No payments yet", message: "Payments you record show up here.")
                }
            } else {
                ManiCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(s.recentPayments) { payment in
                            ManiListRow(
                                avatar: ManiAvatar(initials: memberInitials(payment.memberId)),
                                title: memberName(payment.memberId),
                                subtitle: "\(payment.mode.title) · \(Self.dateText(payment.paidOn))",
                                value: members.reports.formatted(payment.amount)
                            )
                        }
                    }
                }
            }
        }
    }

    private var currentMonthName: String {
        let key = MemberPlanHistory.monthKey(for: Date().timeIntervalSince1970)
        guard let number = Int(key.suffix(2)), number >= 1, number <= 12 else { return "this month" }
        return Self.monthNames[number - 1]
    }

    /// "Up ₹500 on last month" or "₹500 below last month".
    private func comparison(_ s: GymSnapshot) -> String {
        let difference = s.collectedThisMonth - s.collectedLastMonth
        if difference == 0 { return "Same as last month" }
        let amount = members.reports.formatted(abs(difference))
        return difference > 0 ? "Up \(amount) on last month" : "\(amount) below last month"
    }

    private func memberName(_ id: String) -> String { members.member(id: id)?.name ?? "Member" }

    private func memberInitials(_ id: String) -> String { members.member(id: id)?.initials ?? "?" }

    /// Stored in UTC; shown in the device's time zone.
    private static func dateText(_ epoch: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: Date(timeIntervalSince1970: epoch))
    }
}
