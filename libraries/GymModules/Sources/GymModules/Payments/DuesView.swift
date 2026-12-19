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
            if !viewModel.owingRows.isEmpty {
                HStack {
                    Text("Outstanding").foregroundStyle(theme.base.textSecondary)
                    Spacer()
                    Text(viewModel.formatted(viewModel.totalOutstanding)).fontWeight(.semibold).foregroundStyle(theme.base.text)
                }
                .padding(16)
            }
            content
        }
        .background(theme.base.background)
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

    @ViewBuilder
    private var content: some View {
        if viewModel.owingRows.isEmpty {
            Spacer()
            Text(viewModel.rows.isEmpty ? "No members yet." : "No dues. Everyone is paid up.")
                .foregroundStyle(theme.base.textSecondary)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(viewModel.owingRows) { row in
                        ManiListRow(
                            avatar: ManiAvatar(initials: row.member.initials),
                            title: row.member.name,
                            subtitle: "\(viewModel.formatted(row.dues.balance)) due · paid \(viewModel.formatted(row.dues.paid)) of \(viewModel.formatted(row.dues.charged))",
                            status: row.dues.status == .partial ? ("Partial", .neutral) : ("Unpaid", .neutral),
                            action: { selectedId = row.member.id }
                        )
                    }
                }
            }
        }
    }
}
