import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// Money collected per month for a chosen year, how it was paid, and what members still owe.
public struct ReportsView: View {
    @Environment(\.maniTheme) var theme
    @State var viewModel: ReportsViewModel

    private static let names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    public init(viewModel: ReportsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Reports", trailing: {
                Picker("Year", selection: $viewModel.year) {
                    ForEach(viewModel.years, id: \.self) { value in
                        Text(String(value)).tag(value)
                    }
                }
            })
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    summary
                    collectionSection
                    modeSection
                    membersSection
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                }
                .padding(16)
            }
        }
        .background(theme.base.background)
        .task { await viewModel.load() }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            stat("Collected in \(String(viewModel.year))", viewModel.formatted(viewModel.collectedInYear))
            stat("Outstanding now", viewModel.formatted(viewModel.outstanding))
        }
    }

    private var collectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Collected per month")
            ForEach(viewModel.months) { month in
                HStack(spacing: 8) {
                    Text(Self.shortName(month.month))
                        .font(.footnote)
                        .foregroundStyle(theme.base.textSecondary)
                        .frame(width: 32, alignment: .leading)
                    bar(fraction: fraction(month.amount))
                    Text(month.amount == 0 ? "-" : viewModel.formatted(month.amount))
                        .font(.footnote)
                        .foregroundStyle(theme.base.text)
                        .frame(width: 80, alignment: .trailing)
                }
            }
        }
    }

    @ViewBuilder
    private var modeSection: some View {
        if !viewModel.modes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                heading("How it was paid")
                ForEach(viewModel.modes, id: \.mode) { item in
                    HStack {
                        Text(item.mode.title).foregroundStyle(theme.base.text)
                        Spacer()
                        Text(viewModel.formatted(item.amount)).foregroundStyle(theme.base.text)
                    }
                }
            }
        }
    }

    private var membersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Members today")
            countRow("Paid up", viewModel.memberCount(.paid))
            countRow("Partly paid", viewModel.memberCount(.partial))
            countRow("Unpaid", viewModel.memberCount(.unpaid))
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote).foregroundStyle(theme.base.textSecondary)
            Text(value).font(.title2.weight(.semibold)).foregroundStyle(theme.base.text)
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(theme.base.text)
    }

    private func countRow(_ title: String, _ count: Int) -> some View {
        HStack {
            Text(title).foregroundStyle(theme.base.text)
            Spacer()
            Text(String(count)).foregroundStyle(theme.base.text)
        }
    }

    /// A bar as wide as `fraction` of the available width. Zero shows an empty track only.
    private func bar(fraction: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(theme.base.textSecondary.opacity(0.15))
                Rectangle().fill(theme.base.text.opacity(0.8)).frame(width: proxy.size.width * fraction)
            }
        }
        .frame(height: 10)
    }

    private func fraction(_ amount: Int) -> Double {
        guard viewModel.largestMonth > 0 else { return 0 }
        return Double(amount) / Double(viewModel.largestMonth)
    }

    /// "2026-03" -> "Mar".
    private static func shortName(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let number = Int(parts[1]), number >= 1, number <= 12 else { return key }
        return names[number - 1]
    }
}
