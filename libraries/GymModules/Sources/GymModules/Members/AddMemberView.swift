import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

struct AddMemberView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    @Binding var isPresented: Bool
    /// Set when editing an existing member; nil when adding.
    let editing: Member?

    @State var name: String
    @State var phone: String
    @State var notes: String
    @State var joinedOn: Date
    @State var isSaving = false

    init(viewModel: MembersViewModel, isPresented: Binding<Bool>, editing: Member? = nil) {
        self.viewModel = viewModel
        _isPresented = isPresented
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _phone = State(initialValue: editing?.phone ?? "")
        _notes = State(initialValue: editing?.notes ?? "")
        _joinedOn = State(initialValue: editing.map { Date(timeIntervalSince1970: $0.joinedOn) } ?? Date())
    }

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: editing == nil ? "Add member" : "Edit member", leading: {
                Button("Cancel") { isPresented = false }
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    GymSection("Details") {
                        ManiInputField(label: "Name", text: $name, placeholder: "Full name", submitKind: .next)
                        ManiInputField(label: "Phone", text: $phone, placeholder: "10-digit number", keyboard: .phone, submitKind: .next)
                        DatePicker("Joining date", selection: $joinedOn, displayedComponents: .date)
                            .foregroundStyle(theme.base.text)
                        ManiInputField(label: "Notes", text: $notes, placeholder: "Optional")
                    }
                    // Plans and fees are not set here. A new member starts with "No plan set"; the plan is chosen on the
                    // member's plan timeline, which also covers every later change.
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !isSaving) {
                        Task { await save() }
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
    }

    private func save() async {
        viewModel.errorMessage = nil
        isSaving = true
        let details = NewMember(
            name: name,
            phone: phone,
            notes: notes,
            joinedOn: joinedOn.timeIntervalSince1970,
            // Editing keeps the member's plan and fees; a new member has none until one is set on the timeline.
            billingCycle: editing?.billingCycle ?? .monthly,
            fee: editing?.fee ?? MemberFee(),
            planId: editing?.planId
        )
        let saved: Bool
        if let editing {
            saved = await viewModel.updateMember(id: editing.id, details)
        } else {
            saved = await viewModel.addMember(details)
        }
        isSaving = false
        if saved { isPresented = false }
    }
}
