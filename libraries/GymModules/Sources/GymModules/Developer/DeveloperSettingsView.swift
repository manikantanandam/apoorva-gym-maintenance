import SwiftUI
import GymServices
import ManiSwiftUIComponents

/// Debug-only tools, opened from the Profile tab. Mirrors Apoorva's Developer screen.
public struct DeveloperSettingsView: View {
    @State var viewModel: DeveloperSettingsViewModel
    @State var showClearConfirm = false
    let onClose: () -> Void

    public init(viewModel: DeveloperSettingsViewModel, onClose: @escaping () -> Void) {
        _viewModel = State(initialValue: viewModel)
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            List {
                Section("Environment") {
                    NavigationLink {
                        EnvironmentSwitchView(viewModel: viewModel)
                    } label: {
                        ManiListRow(title: "Backend", value: viewModel.activeEnvironment.title)
                    }
                }
                Section("Data") {
                    Button("Clear local database", role: .destructive) {
                        showClearConfirm = true
                    }
                }
            }
            .navigationTitle("Developer")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", action: onClose)
                }
            }
            .confirmationDialog("Clear local database?", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("Clear and close app", role: .destructive) { Task { await viewModel.clearLocalDatabase() } }
            }
        }
    }
}

struct EnvironmentSwitchView: View {
    @State var viewModel: DeveloperSettingsViewModel
    @State var showConfirm = false

    init(viewModel: DeveloperSettingsViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            Section {
                ForEach([FirebaseEnvironment.debug, FirebaseEnvironment.production], id: \.rawValue) { environment in
                    ManiListRow(
                        title: environment.title,
                        subtitle: environment.firebaseProjectId,
                        status: environment == viewModel.pendingEnvironment ? ("Selected", .success) : nil,
                        action: FirebaseEnvironment.canSwitch ? { viewModel.pendingEnvironment = environment } : nil
                    )
                }
            } footer: {
                if FirebaseEnvironment.canSwitch {
                    Text("Switching signs you out, clears local data on this device, and closes the app. Reopen it to use the new backend.")
                } else {
                    Text("Android picks the backend from the build type, so it can't be switched here.")
                }
            }
            Section {
                Button("Switch and sign out") { showConfirm = true }
                    .disabled(!viewModel.canSwitchEnvironment)
            }
        }
        .navigationTitle("Environment")
        .confirmationDialog("Switch to \(viewModel.pendingEnvironment.title)?", isPresented: $showConfirm,
                            titleVisibility: .visible) {
            Button("Switch and sign out", role: .destructive) {
                Task { await viewModel.confirmEnvironmentSwitch() }
            }
        }
        .alert("Error", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }
}
