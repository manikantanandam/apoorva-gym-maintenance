import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// Members who owe money, largest balance first. Tap one to see their payments and record a new one.
public struct DuesView: View {
    @Environment(\.maniTheme) var theme
    @State var viewModel: PaymentsViewModel
    let membersViewModel: MembersViewModel
    @State var selectedId: String?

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
                    content
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            await membersViewModel.load()
            await viewModel.load()
        }
        .sheet(isPresented: Binding(get: { selectedId != nil }, set: { if !$0 { selectedId = nil } })) {
            if let id = selectedId {
                MemberDetailView(viewModel: membersViewModel, memberId: id, onClose: {
                    selectedId = nil
                    Task { await viewModel.load() }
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
            ManiCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(viewModel.owingRows) { row in
                        ManiListRow(
                            avatar: ManiAvatar(initials: row.member.initials),
                            title: row.member.name,
                            subtitle: "Paid \(viewModel.formatted(row.dues.paid)) of \(viewModel.formatted(row.dues.charged))",
                            value: viewModel.formatted(row.dues.balance),
                            status: row.dues.status == .partial ? ("Partial", .warning) : ("Unpaid", .error),
                            action: { selectedId = row.member.id }
                        )
                    }
                }
            }
        }
    }
}
