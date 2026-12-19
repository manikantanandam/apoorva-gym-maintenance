import SwiftUI
import GymModels
import ManiSwiftUIComponents

public struct MembersView: View {
    @Environment(\.maniTheme) var theme
    @State var viewModel: MembersViewModel
    @State var showingAdd = false
    @State var selectedId: String?
    @State var showingPlans = false

    public init(viewModel: MembersViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Members", leading: {
                Button("Plans") { showingPlans = true }
            }, trailing: {
                Button { showingAdd = true } label: {
                    Image(systemName: "plus")
                }
            })
            ManiSearchField(text: $viewModel.searchText, placeholder: "Search name or phone")
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            content
        }
        .background(theme.base.background)
        .task {
            await viewModel.plans.load()
            await viewModel.load()
        }
        .sheet(isPresented: $showingPlans) {
            PlansView(viewModel: viewModel.plans, onClose: { showingPlans = false })
        }
        .sheet(isPresented: $showingAdd) {
            AddMemberView(viewModel: viewModel, isPresented: $showingAdd)
        }
        .sheet(isPresented: Binding(get: { selectedId != nil }, set: { if !$0 { selectedId = nil } })) {
            if let id = selectedId {
                MemberDetailView(viewModel: viewModel, memberId: id, onClose: { selectedId = nil })
            }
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
                            subtitle: member.phone.isEmpty ? nil : member.phone,
                            status: member.status == .inactive ? ("Inactive", .neutral) : nil,
                            action: { selectedId = member.id }
                        )
                    }
                }
            }
        }
    }
}
