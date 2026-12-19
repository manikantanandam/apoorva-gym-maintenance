import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// The Home tab: how the gym stands today. Members, this month's money, dues, plans and the latest payments.
public struct HomeView: View {
    @Environment(\.maniTheme) var theme
    @State var members: MembersViewModel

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
                VStack(alignment: .leading, spacing: 24) {
                    membersSection(snapshot)
                    moneySection(snapshot)
                    duesSection(snapshot)
                    plansSection(snapshot)
                    recentSection(snapshot)
                }
                .padding(16)
            }
        }
        .background(theme.base.background)
        .task {
            await members.load()
            await members.plans.load()
            await members.reports.load()
        }
    }

    private func membersSection(_ s: GymSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Members")
            line("Total", String(s.totalMembers))
            line("Active", String(s.activeMembers))
            line("Inactive", String(s.inactiveMembers))
            line("Joined this month", String(s.joinedThisMonth))
        }
    }

    private func moneySection(_ s: GymSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Money")
            line("Collected this month", members.reports.formatted(s.collectedThisMonth))
            line("Collected last month", members.reports.formatted(s.collectedLastMonth))
            line("Outstanding", members.reports.formatted(s.outstanding))
        }
    }

    private func duesSection(_ s: GymSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Dues")
            line("Paid up", String(s.paidUp))
            line("Partly paid", String(s.partlyPaid))
            line("Unpaid", String(s.unpaid))
        }
    }

    @ViewBuilder
    private func plansSection(_ s: GymSnapshot) -> some View {
        if !s.planCounts.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                heading("Active members by plan")
                ForEach(s.planCounts, id: \.name) { item in
                    line(item.name, String(item.count))
                }
            }
        }
    }

    @ViewBuilder
    private func recentSection(_ s: GymSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Recent payments")
            if s.recentPayments.isEmpty {
                Text("No payments yet.").foregroundStyle(theme.base.textSecondary)
            }
            ForEach(s.recentPayments) { payment in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(memberName(payment.memberId)).foregroundStyle(theme.base.text)
                        Spacer()
                        Text(members.reports.formatted(payment.amount)).foregroundStyle(theme.base.text)
                    }
                    Text("\(payment.mode.title) · \(Self.dateText(payment.paidOn))")
                        .font(.footnote)
                        .foregroundStyle(theme.base.textSecondary)
                }
            }
        }
    }

    private func memberName(_ id: String) -> String {
        members.member(id: id)?.name ?? "Member"
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(theme.base.textSecondary)
            Spacer()
            Text(value).fontWeight(.semibold).foregroundStyle(theme.base.text)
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
