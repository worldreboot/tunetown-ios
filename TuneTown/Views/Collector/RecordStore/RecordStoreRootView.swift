import SwiftUI

/// Entry screen for the Record Store, opened from Home's Play section: the bounty board and the
/// player's Vinyl Shelf of album sets.
struct RecordStoreRootView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case bounties = "Bounties"
        case shelf = "Vinyl Shelf"
        var id: String { rawValue }
    }

    @State private var tab: Tab = .bounties

    var body: some View {
        CollectorScreen(title: "Record Store", subtitle: HomeGame.recordStore.tagline) {
            Picker("Section", selection: $tab) {
                ForEach(Tab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            switch tab {
            case .bounties:
                BountyBoardView()
            case .shelf:
                VinylShelfView()
            }
        }
    }
}
