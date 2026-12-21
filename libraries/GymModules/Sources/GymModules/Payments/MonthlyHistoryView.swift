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
    /// Called when a month with a bill is tapped, to edit that bill.
    var onSelect: ((MonthDue) -> Void)?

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
                Text("Year").foregroundStyle(theme.base.textSecondary)
                Spacer()
                Picker("Year", selection: $year) {
                    ForEach(years, id: \.self) { value in
                        Text(String(value)).tag(value)
                    }
                }
            }
            if onSelect != nil {
                Text("Tap a month to correct its bill.").font(.footnote).foregroundStyle(theme.base.textSecondary)
            }
            ForEach(months) { month in
                Button { if month.status != nil { onSelect?(month) } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.title(month.month)).foregroundStyle(theme.base.text)
                        if let detail = detail(month) {
                            Text(detail).font(.footnote).foregroundStyle(theme.base.textSecondary)
                        }
                    }
                    Spacer()
                    if let status = month.status {
                        ManiStatusBadge(status.title, kind: status == .paid ? .success : (status == .partial ? .warning : .error), size: .compact)
                    } else {
                        Text("-").foregroundStyle(theme.base.textSecondary)
                    }
                }
                }
            }
        }
        .task(id: "\(year)-\(refreshKey)") {
            months = await viewModel.monthlyDues(memberId: member.id, year: year)
        }
    }

    /// "₹400 of ₹1000" for a partly paid cycle; names the cycle's first month inside a multi-month cycle.
    private func detail(_ month: MonthDue) -> String? {
        guard let status = month.status else { return nil }
        var parts: [String] = []
        if status == .partial { parts.append("\(viewModel.formatted(month.paid)) of \(viewModel.formatted(month.charged))") }
        if status == .unpaid { parts.append(viewModel.formatted(month.charged)) }
        if month.isAdjusted { parts.append("Adjusted") }
        if month.discount > 0 { parts.append("\(viewModel.formatted(month.discount)) discount") }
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
