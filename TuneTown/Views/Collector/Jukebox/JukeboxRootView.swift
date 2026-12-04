import SwiftUI

/// Entry screen for the Jukebox feature, opened from Home's Play section.
struct JukeboxRootView: View {
    var body: some View {
        CollectorComingSoonView(feature: .jukebox)
    }
}
