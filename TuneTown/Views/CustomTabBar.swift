import SwiftUI
import Supabase

struct CustomTabBar: View {
    @Binding var selectedTab: Int
    @State private var tabAnimations: [Int: CGFloat] = [:]
    @State private var incomingOffersCount: Int = 0
    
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
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.white.opacity(tabAnimations[index] ?? 0))
                                .frame(width: 40, height: 40)
                            
                            VStack(spacing: 4) {
                                ZStack {
                                    Image(systemName: selectedTab == index ? tabs[index].activeIcon : tabs[index].icon)
                                        .font(.system(size: 24))
                                        .foregroundColor(selectedTab == index ? .white : Color(red: 68/255, green: 68/255, blue: 68/255))
                                    
                                    // Notification badge for inbox
                                    if index == 3 && incomingOffersCount > 0 {
                                        VStack {
                                            HStack {
                                                Spacer()
                                                Text(incomingOffersCount > 99 ? "99+" : "\(incomingOffersCount)")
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
                                        .frame(width: 40, height: 40)
                                        .offset(x: 8, y: -8)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 85)
                    }
                }
            }
            .frame(height: 85)
            .padding(.bottom, max(safeAreaBottom, 5))
            .background(Color.black)
        }
        .frame(height: 90)
        .onAppear {
            // Fetch incoming offers count
            Task {
                await fetchIncomingOffersCount()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("RefreshInboxBadge"))) { _ in
            Task {
                await fetchIncomingOffersCount()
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
    
    private func fetchIncomingOffersCount() async {
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else {
                await MainActor.run {
                    incomingOffersCount = 0
                }
                return
            }
            
            // Fetch IDs of pending incoming offers and count them
            struct OfferId: Codable {
                let id: String
            }
            
            let offers: [OfferId] = try await SupabaseManager.client
                .from("trade_offers")
                .select("id")
                .eq("receiver_user_id", value: user.id)
                .eq("status", value: "pending")
                .execute()
                .value
            
            await MainActor.run {
                incomingOffersCount = offers.count
            }
        } catch {
            print("Error fetching incoming offers count: \(error)")
            await MainActor.run {
                incomingOffersCount = 0
            }
        }
    }
}

#Preview {
    CustomTabBar(selectedTab: .constant(0))
        .previewLayout(.sizeThatFits)
}

