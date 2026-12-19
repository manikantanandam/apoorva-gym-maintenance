import SwiftUI
import GymModules
import ManiSwiftUIComponents

/// The app's root view. Tabs for the other modules are added as they are built.
public struct MainView: View {
    @State var container = AppContainer()

    public init() {}

    public var body: some View {
        MembersView(viewModel: container.membersViewModel)
            .maniTheme(.apoorvaInk)
    }
}
