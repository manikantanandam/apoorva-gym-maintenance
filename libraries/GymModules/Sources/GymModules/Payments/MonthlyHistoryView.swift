import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// A member's 12 months for one year, each marked paid, partial or unpaid. The year filter lists every year from joining to now.
struct MonthlyHistoryView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let member: Member
    /// Changes whenever payments change, so the list reloads.
    let refreshKey: Int

    @State var year = Calendar.current.component(.year, from: Date())
    @State var months: [MonthDue] = []

    private static let names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// From the joining year to this year, newest first.
    private var years: [Int] {
        let current = Calendar.current.component(.year, from: Date())
        let joined = min(Self.year(of: member.joinedOn), current)
        return Array(joined...current).reversed()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Monthly history").font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
                Spacer()
                Picker("Year", selection: $year) {
                    ForEach(years, id: \.self) { value in
                        Text(String(value)).tag(value)
                    }
                }
            }
            ForEach(months) { month in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.title(month.month)).foregroundStyle(theme.base.text)
                        if let detail = detail(month) {
                            Text(detail).font(.footnote).foregroundStyle(theme.base.textSecondary)
                        }
                    }
                    Spacer()
                    Text(statusText(month))
                        .fontWeight(.semibold)
                        .foregroundStyle(color(month))
                }
            }
        }
        .task(id: "\(year)-\(refreshKey)") {
            months = await viewModel.monthlyDues(memberId: member.id, year: year)
        }
    }

    private func statusText(_ month: MonthDue) -> String {
        guard let status = month.status else { return "-" }
        return status.title
    }

    private func color(_ month: MonthDue) -> Color {
        switch month.status {
        case .paid: return theme.base.text
        case .partial, .unpaid: return theme.base.error
        case nil: return theme.base.textSecondary
        }
    }

    /// "₹400 of ₹1000" for a partly paid cycle; names the cycle's first month inside a multi-month cycle.
    private func detail(_ month: MonthDue) -> String? {
        guard let status = month.status else { return nil }
        var parts: [String] = []
        if status == .partial { parts.append("\(viewModel.formatted(month.paid)) of \(viewModel.formatted(month.charged))") }
        if status == .unpaid { parts.append(viewModel.formatted(month.charged)) }
        if let start = month.cycleStart, start != month.month { parts.append("cycle from \(Self.title(start))") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// "2026-03" -> "Mar 2026".
    private static func title(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let number = Int(parts[1]), number >= 1, number <= 12 else { return key }
        return "\(names[number - 1]) \(parts[0])"
    }

    private static func year(of epoch: Double) -> Int {
        Int(MemberPlanHistory.monthKey(for: epoch).prefix(4)) ?? Calendar.current.component(.year, from: Date())
    }
}
