import SwiftUI

/// Entry screen for the Soundcheck feature, opened from Home's Play section.
struct SoundcheckRootView: View {
    var body: some View {
        CollectorComingSoonView(feature: .soundcheck)
    }
}
