import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// The active gym's details. The owner can edit them.
public struct GymDetailsView: View {
    @Environment(\.maniTheme) var theme
    @Bindable var viewModel: GymSetupViewModel
    let canEdit: Bool
    let onClose: () -> Void

    @State var isEditing = false
    @State var name = ""
    @State var currency = "INR"
    @State var phone = ""
    @State var address = ""
    @State var isSaving = false

    public init(viewModel: GymSetupViewModel, canEdit: Bool, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.canEdit = canEdit
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: isEditing ? "Edit gym" : "Gym details", leading: {
                if isEditing {
                    Button("Cancel") { isEditing = false }
                } else {
                    Button("Close", action: onClose)
                }
            })
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let gym = viewModel.gym {
                        if isEditing { form } else { details(gym) }
                    } else {
                        Text("Gym details aren't available right now.")
                            .foregroundStyle(theme.base.textSecondary)
                    }
                }
                .padding(16)
            }
        }
        .background(theme.base.background)
    }

    @ViewBuilder
    private func details(_ gym: Gym) -> some View {
        row("Name", gym.name)
        row("Currency", gym.currency)
        row("Phone", gym.phone.isEmpty ? "-" : gym.phone)
        row("Address", gym.address.isEmpty ? "-" : gym.address)
        row("Created", Self.dateText(gym.createdAt))
        if canEdit {
            ManiButton("Edit") {
                name = gym.name
                currency = gym.currency
                phone = gym.phone
                address = gym.address
                viewModel.errorMessage = nil
                isEditing = true
            }
        }
    }

    @ViewBuilder
    private var form: some View {
        ManiInputField(label: "Gym name", text: $name, placeholder: "Gym name", submitKind: .next)
        Picker("Currency", selection: $currency) {
            ForEach(Gym.supportedCurrencies, id: \.self) { code in
                Text(code).tag(code)
            }
        }
        .foregroundStyle(theme.base.text)
        Text("Changing the currency doesn't convert existing amounts.")
            .font(.footnote)
            .foregroundStyle(theme.base.textSecondary)
        ManiInputField(label: "Phone", text: $phone, placeholder: "Optional", keyboard: .phone, submitKind: .next)
        ManiInputField(label: "Address", text: $address, placeholder: "Optional")
        if let message = viewModel.errorMessage {
            Text(message).foregroundStyle(theme.base.error)
        }
        ManiButton("Save", isLoading: isSaving, isEnabled: !isSaving) {
            Task {
                isSaving = true
                let saved = await viewModel.updateGym(name: name, currency: currency, phone: phone, address: address)
                isSaving = false
                if saved { isEditing = false }
            }
        }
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
