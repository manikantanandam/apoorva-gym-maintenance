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
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    hero
                    tiles
                    ManiBarChartCard(
                        title: "Collected per month",
                        caption: String(viewModel.year),
                        bars: viewModel.months.map { ManiChartDatum(Self.shortName($0.month), Double($0.amount)) }
                    )
                    categorySection
                    modeSection
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task(id: viewModel.year) {
            await viewModel.load()
            await viewModel.loadCategories()
        }
    }

    private var hero: some View {
        ManiCard {
            ManiHeroAmount(viewModel.formatted(viewModel.collectedInYear), caption: "Collected in \(String(viewModel.year))", icon: .chart)
                .frame(maxWidth: .infinity)
        }
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: ManiSpacing.md), GridItem(.flexible(), spacing: ManiSpacing.md)], spacing: ManiSpacing.md) {
            ManiKPITile(title: "Outstanding now", value: viewModel.formatted(viewModel.outstanding), isHighlighted: viewModel.outstanding > 0)
            ManiKPITile(title: "Paid up", value: String(viewModel.memberCount(.paid)))
            ManiKPITile(title: "Partly paid", value: String(viewModel.memberCount(.partial)))
            ManiKPITile(title: "Unpaid", value: String(viewModel.memberCount(.unpaid)))
        }
    }

    /// Cardio, strength and personal training side by side, then the chosen one month by month.
    @ViewBuilder
    private var categorySection: some View {
        if let report = viewModel.categoryReport {
            VStack(alignment: .leading, spacing: ManiSpacing.sm) {
                GymHeading("By service · \(String(viewModel.year))")
                ManiCard {
                    VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                        ForEach(FeeCategory.allCases, id: \.self) { category in
                            let figures = report.figures(category)
                            VStack(alignment: .leading, spacing: ManiSpacing.xs) {
                                ManiProgressMeter(
                                    label: "\(category.title) · \(viewModel.formatted(figures.paid)) of \(viewModel.formatted(figures.charged))",
                                    value: Double(figures.paid), total: Double(max(figures.charged, 1)), warnAt: 0.5
                                )
                                Text("\(viewModel.formatted(max(figures.balance, 0))) pending · \(report.memberCounts[category] ?? 0) members")
                                    .font(.footnote)
                                    .foregroundStyle(theme.base.textSecondary)
                            }
                        }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: ManiSpacing.sm) {
                        ForEach(FeeCategory.allCases, id: \.self) { option in
                            ManiChip(option.title, isSelected: viewModel.category == option) { viewModel.category = option }
                        }
                    }
                }
                ManiBarChartCard(
                    title: "\(viewModel.category.title) collected per month",
                    caption: String(viewModel.year),
                    bars: report.months(viewModel.category).map { ManiChartDatum(Self.shortName($0.month), Double($0.figures.paid)) }
                )
            }
        }
    }

    @ViewBuilder
    private var modeSection: some View {
        if !viewModel.modes.isEmpty {
            GymSection("How it was paid") {
                ForEach(viewModel.modes, id: \.mode) { item in
                    ManiBreakdownRow(label: item.mode.title, value: viewModel.formatted(item.amount))
                }
            }
        }
    }

    /// "2026-03" -> "Mar".
    private static func shortName(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 2, let number = Int(parts[1]), number >= 1, number <= 12 else { return key }
        return names[number - 1]
    }
}
