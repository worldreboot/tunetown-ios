import SwiftUI

/// Entry screen for the LiveMeta feature, opened from Home's Play section.
struct LiveMetaRootView: View {
    var body: some View {
        CollectorComingSoonView(feature: .liveMeta)
    }
}
