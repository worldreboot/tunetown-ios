import SwiftUI

// The Liquid Glass theme's tab bar: Apple's own TabView, which iOS 26 draws as a floating glass
// bar with a highlight that slides between tabs. Classic, and every phone before iOS 26, keeps
// CustomTabBar instead (see ContentView.mainContent).
#if compiler(>=6.2)
@available(iOS 26.0, *)
struct NativeGlassTabs: View {
    @Binding var selectedTab: Int
    /// Screens that cover the whole display (card details, pack opening) ask for the bar to go.
    let isTabBarHidden: Bool
    let onSettingsPress: () -> Void

    @StateObject private var inboxBadge = InboxBadgeModel()

    var body: some View {
        // Tab values match the indices CustomTabBar uses, so `selectedTab` means the same thing
        // in both themes.
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house", value: 0) {
                page { HomeView(onSettingsPress: onSettingsPress) }
            }
            Tab("Library", systemImage: "square.stack", value: 1) {
                page { LibraryView() }
            }
            Tab("Trade", systemImage: "arrow.left.arrow.right", value: 2) {
                page { TradeView() }
            }
            Tab("Inbox", systemImage: "envelope", value: 3) {
                page { InboxView() }
            }
            .badge(inboxBadge.count)
            Tab("Profile", systemImage: "person", value: 4) {
                page { ProfileView(onSettingsPress: onSettingsPress) }
            }
        }
        .tint(.white)
        .tabBarMinimizeBehavior(.onScrollDown)
        .task { await inboxBadge.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: InboxBadgeModel.refreshNotification)) { _ in
            Task { await inboxBadge.refresh() }
        }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbarVisibility(isTabBarHidden ? .hidden : .visible, for: .tabBar)
    }
}
#endif
