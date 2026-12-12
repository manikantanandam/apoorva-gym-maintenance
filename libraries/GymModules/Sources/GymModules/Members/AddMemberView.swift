import SwiftUI
import ManiSwiftUIComponents

struct AddMemberView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: MembersViewModel
    @Binding var isPresented: Bool

    @State var name = ""
    @State var phone = ""
    @State var notes = ""
    @State var isSaving = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Add member", leading: {
                Button("Cancel") { isPresented = false }
            })
            ScrollView {
                VStack(spacing: 16) {
                    ManiInputField(label: "Name", text: $name, placeholder: "Full name", submitKind: .next)
                    ManiInputField(label: "Phone", text: $phone, placeholder: "10-digit number", keyboard: .phone, submitKind: .next)
                    ManiInputField(label: "Notes", text: $notes, placeholder: "Optional")
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !isSaving) {
                        Task { await save() }
                    }
                }
                .padding(16)
            }
        }
        .background(theme.base.background)
    }

    private func save() async {
        isSaving = true
        viewModel.errorMessage = nil
        let saved = await viewModel.addMember(name: name, phone: phone, notes: notes)
        isSaving = false
        if saved { isPresented = false }
    }
}
