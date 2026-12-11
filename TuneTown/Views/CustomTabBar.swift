import SwiftUI
import Supabase

struct CustomTabBar: View {
    @Binding var selectedTab: Int
    @State private var tabAnimations: [Int: CGFloat] = [:]
    @StateObject private var inboxBadge = InboxBadgeModel()
    
    let tabs = [
        TabItem(icon: "house", activeIcon: "house.fill", label: "Home"),
        TabItem(icon: "square.stack", activeIcon: "square.stack.fill", label: "Library"),
        TabItem(icon: "arrow.left.arrow.right", activeIcon: "arrow.left.arrow.right", label: "Trade"),
        TabItem(icon: "envelope", activeIcon: "envelope.fill", label: "Inbox"),
        TabItem(icon: "person", activeIcon: "person.fill", label: "Profile")
    ]
    
    struct TabItem {
        let icon: String
        let activeIcon: String
        let label: String
    }
    
    var body: some View {
        GeometryReader { geometry in
            let safeAreaBottom = geometry.safeAreaInsets.bottom
            
            VStack(spacing: 0) {
                Spacer()
                HStack(spacing: 0) {
                    ForEach(0..<tabs.count, id: \.self) { index in
                        Button(action: {
                            withAnimation(.easeOut(duration: 0.2)) {
                                selectedTab = index
                                triggerTabAnimation(for: index)
                            }
                        }) {
                            ZStack {
                                // Animated background
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.white.opacity(tabAnimations[index] ?? 0))
                                    .frame(width: 35, height: 35)
                                
                                VStack(spacing: 2) {
                                    ZStack {
                                        Image(systemName: selectedTab == index ? tabs[index].activeIcon : tabs[index].icon)
                                            .font(.system(size: 22))
                                            .foregroundColor(selectedTab == index ? .white : Color(red: 68/255, green: 68/255, blue: 68/255))
                                        
                                        // Notification badge for inbox
                                        if index == 3 && inboxBadge.count > 0 {
                                            VStack {
                                                HStack {
                                                    Spacer()
                                                    Text(inboxBadge.count > 99 ? "99+" : "\(inboxBadge.count)")
                                                        .font(.system(size: 10, weight: .bold))
                                                        .foregroundColor(.white)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(Color(red: 1.0, green: 0.27, blue: 0.27))
                                                        .clipShape(Capsule())
                                                        .overlay(
                                                            Capsule()
                                                                .stroke(Color.black, lineWidth: 2)
                                                        )
                                                }
                                                Spacer()
                                            }
                                            .frame(width: 35, height: 35)
                                            .offset(x: 6, y: -6)
                                        }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                        }
                    }
                }
                .frame(height: 60)
                .padding(.bottom, safeAreaBottom)
                .background(Color.black)
            }
        }
        .onAppear {
            // Fetch incoming offers count
            Task {
                await inboxBadge.refresh()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: InboxBadgeModel.refreshNotification)) { _ in
            Task {
                await inboxBadge.refresh()
            }
        }
    }
    
    private func triggerTabAnimation(for index: Int) {
        withAnimation(.easeOut(duration: 0.2)) {
            tabAnimations[index] = 0.15
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            withAnimation(.easeIn(duration: 0.3)) {
                tabAnimations[index] = 0
            }
        }
    }
}

/// The Inbox tab's badge: how many trade offers are waiting for this player. Shared by the
/// custom bar and the native glass TabView.
@MainActor
final class InboxBadgeModel: ObservableObject {
    /// Posted (by InboxView) when offers change and the badge should be counted again.
    static let refreshNotification = NSNotification.Name("RefreshInboxBadge")

    @Published private(set) var count: Int = 0

    func refresh() async {
        guard let user = try? await SupabaseManager.client.auth.session.user else {
            count = 0
            return
        }

        // Fetch IDs of pending incoming offers and count them
        struct OfferId: Codable {
            let id: String
        }

        do {
            let offers: [OfferId] = try await SupabaseManager.client
                .from("trade_offers")
                .select("id")
                .eq("receiver_user_id", value: user.id)
                .eq("status", value: "pending")
                .execute()
                .value
            count = offers.count
        } catch {
            print("Error fetching incoming offers count: \(error)")
            count = 0
        }
    }
}

#Preview {
    CustomTabBar(selectedTab: .constant(0))
        .previewLayout(.sizeThatFits)
}

