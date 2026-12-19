import SwiftUI
import GymModels
import ManiSwiftUIComponents

public struct MembersView: View {
    @Environment(\.maniTheme) var theme
    @State var viewModel: MembersViewModel
    @State var showingAdd = false
    private let onSignOut: () -> Void

    public init(viewModel: MembersViewModel, onSignOut: @escaping () -> Void = {}) {
        _viewModel = State(initialValue: viewModel)
        self.onSignOut = onSignOut
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Members", trailing: {
                HStack(spacing: 16) {
                    Button { onSignOut() } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                    Button { showingAdd = true } label: {
                        Image(systemName: "plus")
                    }
                }
            })
            ManiSearchField(text: $viewModel.searchText, placeholder: "Search name or phone")
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            content
        }
        .background(theme.base.background)
        .task { await viewModel.load() }
        .sheet(isPresented: $showingAdd) {
            AddMemberView(viewModel: viewModel, isPresented: $showingAdd)
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.filteredMembers.isEmpty {
            Spacer()
            Text(viewModel.members.isEmpty ? "No members yet. Tap + to add one." : "No matching members.")
                .foregroundStyle(theme.base.textSecondary)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(viewModel.filteredMembers) { member in
                        ManiListRow(
                            avatar: ManiAvatar(initials: member.initials),
                            title: member.name,
                            subtitle: member.phone.isEmpty ? nil : member.phone
                        )
                    }
                }
            }
        }
    }
}
