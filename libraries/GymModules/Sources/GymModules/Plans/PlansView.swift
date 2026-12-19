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
            })
            if viewModel.plans.isEmpty {
                Spacer()
                Text("No plans yet. Tap + to add one.").foregroundStyle(theme.base.textSecondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.plans) { plan in
                            ManiListRow(
                                avatar: ManiAvatar(initials: String(plan.name.prefix(2)).uppercased()),
                                title: plan.name,
                                subtitle: "\(viewModel.formatted(plan.price)) · \(plan.billingCycle.title)",
                                status: plan.isActive ? nil : ("Inactive", .neutral),
                                action: { editing = plan }
                            )
                        }
                    }
                }
            }
        }
        .background(theme.base.background)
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
