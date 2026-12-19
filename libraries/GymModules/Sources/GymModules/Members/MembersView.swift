import SwiftUI
import GymModels
import ManiSwiftUIComponents

public struct MembersView: View {
    @Environment(\.maniTheme) var theme
    @State var viewModel: MembersViewModel
    @State var showingAdd = false
    @State var showingPlans = false
    @State var selectedId: String?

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
                .padding(.horizontal, ManiSpacing.lg)
                .padding(.bottom, ManiSpacing.sm)
            filters
            content
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            await viewModel.plans.load()
            await viewModel.load()
            await viewModel.reports.load()
        }
        .sheet(isPresented: $showingPlans) {
            PlansView(viewModel: viewModel.plans, onClose: { showingPlans = false })
        }
        .sheet(isPresented: $showingAdd) {
            AddMemberView(viewModel: viewModel, isPresented: $showingAdd)
        }
        .sheet(isPresented: Binding(get: { selectedId != nil }, set: { if !$0 { selectedId = nil } })) {
            if let id = selectedId {
                MemberDetailView(viewModel: viewModel, memberId: id, onClose: {
                    selectedId = nil
                    Task { await viewModel.reports.load() }
                })
            }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: ManiSpacing.sm) {
                ForEach(MembersViewModel.Filter.allCases, id: \.self) { option in
                    ManiChip(option.title, isSelected: viewModel.filter == option) { viewModel.filter = option }
                }
            }
            .padding(.horizontal, ManiSpacing.lg)
        }
        .padding(.bottom, ManiSpacing.sm)
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.filteredMembers.isEmpty {
            Spacer()
            if viewModel.members.isEmpty {
                ManiEmptyState(icon: .people, title: "No members yet", message: "Add your first member to start tracking fees.",
                               actionTitle: "Add member", action: { showingAdd = true })
            } else {
                ManiEmptyState(icon: .people, title: "No matching members")
            }
            Spacer()
        } else {
            ScrollView {
                ManiCard(padding: 0) {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.filteredMembers) { member in
                            ManiListRow(
                                avatar: ManiAvatar(initials: member.initials),
                                title: member.name,
                                subtitle: subtitle(member),
                                status: badge(member),
                                action: { selectedId = member.id }
                            )
                        }
                    }
                }
                .padding(.horizontal, ManiSpacing.lg)
                .padding(.bottom, ManiSpacing.lg)
            }
        }
    }

    /// The plan name, or the phone number for a member on custom fees.
    private func subtitle(_ member: Member) -> String? {
        if let planId = member.planId, let plan = viewModel.plans.plans.first(where: { $0.id == planId }) { return plan.name }
        return member.phone.isEmpty ? nil : member.phone
    }

    /// "₹1500 due" for a member who owes, "Inactive" for one who left, nothing otherwise.
    private func badge(_ member: Member) -> (text: String, kind: ManiStatusKind)? {
        let due = viewModel.dueBalance(member.id)
        if due > 0 { return ("\(viewModel.formatted(due)) due", .error) }
        if member.status == .inactive { return ("Inactive", .neutral) }
        return nil
    }
}
