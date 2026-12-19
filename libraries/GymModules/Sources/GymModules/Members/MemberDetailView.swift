import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// One member's details, with edit, deactivate or activate, and soft delete.
struct MemberDetailView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    let memberId: String
    let onClose: () -> Void

    @State var showingEdit = false
    @State var showDeleteConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: viewModel.member(id: memberId)?.name ?? "Member", leading: {
                Button("Close", action: onClose)
            })
            if let member = viewModel.member(id: memberId) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        row("Status", member.status == .active ? "Active" : "Inactive")
                        row("Phone", member.phone.isEmpty ? "-" : member.phone)
                        row("Joined", Self.dateText(member.joinedOn))
                        row("Billing cycle", member.billingCycle.title)
                        row("Cardio", viewModel.formatted(member.fee.cardio))
                        row("Strength", viewModel.formatted(member.fee.strength))
                        row("Personal training", viewModel.formatted(member.fee.personal))
                        row("Total per cycle", viewModel.formatted(member.fee.total))
                        if let notes = member.notes { row("Notes", notes) }
                        if let message = viewModel.errorMessage {
                            Text(message).foregroundStyle(theme.base.error)
                        }
                        ManiButton("Edit") { showingEdit = true }
                        Button(member.status == .active ? "Deactivate" : "Activate") {
                            Task { await viewModel.setStatus(id: member.id, member.status == .active ? .inactive : .active) }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        Button("Delete member", role: .destructive) { showDeleteConfirm = true }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .padding(16)
                }
                .sheet(isPresented: $showingEdit) {
                    AddMemberView(viewModel: viewModel, isPresented: $showingEdit, editing: member)
                }
                .confirmationDialog("Delete \(member.name)?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        Task {
                            await viewModel.deleteMember(id: member.id)
                            onClose()
                        }
                    }
                } message: {
                    Text("They will be removed from the list. This can't be undone from the app.")
                }
            } else {
                Spacer()
            }
        }
        .background(theme.base.background)
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(theme.base.textSecondary)
            Text(value)
                .foregroundStyle(theme.base.text)
        }
    }

    /// Stored in UTC; shown in the device's time zone.
    private static func dateText(_ epoch: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: Date(timeIntervalSince1970: epoch))
    }
}
