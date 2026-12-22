import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// The gym's fee plans. Picking one on the Add member form fills the billing cycle and fees.
struct PlansView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PlansViewModel
    let onClose: () -> Void
    @State var showingAdd = false
    @State var editing: MembershipPlan?

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Plans", leading: {
                Button("Close", action: onClose)
            }, trailing: {
                Button { showingAdd = true } label: { Image(systemName: "plus") }
                    .accessibilityIdentifier("plans.add")
            })
            ScrollView {
                if viewModel.plans.isEmpty {
                    ManiCard {
                        ManiEmptyState(
                            icon: .tray,
                            title: "No plans yet",
                            message: "Plans save you typing the same fees for every member.",
                            actionTitle: "Add plan",
                            action: { showingAdd = true }
                        )
                    }
                    .padding(ManiSpacing.lg)
                } else {
                    ManiCard(padding: 0) {
                        LazyVStack(spacing: 0) {
                            ForEach(viewModel.plans) { plan in
                                ManiListRow(
                                    avatar: ManiAvatar(initials: String(plan.name.prefix(2)).uppercased()),
                                    title: plan.name,
                                    subtitle: plan.billingCycle.title,
                                    value: viewModel.formatted(plan.price),
                                    status: plan.isActive ? nil : ("Inactive", .neutral),
                                    action: { editing = plan }
                                )
                            }
                        }
                    }
                    .padding(ManiSpacing.lg)
                }
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task { await viewModel.load() }
        .sheet(isPresented: $showingAdd) {
            AddPlanView(viewModel: viewModel, isPresented: $showingAdd)
        }
        .sheet(isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            if let plan = editing {
                AddPlanView(viewModel: viewModel, isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }), editing: plan)
            }
        }
    }
}
