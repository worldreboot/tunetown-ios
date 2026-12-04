import SwiftUI

/// Entry screen for the Pressings feature, opened from Home's Play section.
struct PressingsRootView: View {
    var body: some View {
        CollectorComingSoonView(feature: .pressings)
    }
}
