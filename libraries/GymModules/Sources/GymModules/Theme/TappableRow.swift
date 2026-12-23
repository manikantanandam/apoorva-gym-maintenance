import SwiftUI

extension View {
    /// Makes the whole row of a plain button tappable, including its empty space. SkipSwiftUI has no `contentShape`,
    /// so Android skips it: Compose already hit-tests the button's full bounds.
    func tappableRow() -> some View {
        #if os(Android)
        return self
        #else
        return contentShape(Rectangle())
        #endif
    }
}
