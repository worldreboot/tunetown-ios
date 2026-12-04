import SwiftUI

/// Entry screen for the Mixtapes feature, opened from Home's Play section.
struct MixtapesRootView: View {
    var body: some View {
        CollectorComingSoonView(feature: .mixtapes)
    }
}
