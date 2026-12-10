import SwiftUI
import Supabase

struct CustomTabBar: View {
    @Binding var selectedTab: Int
    @State private var tabAnimations: [Int: CGFloat] = [:]
    @State private var incomingOffersCount: Int = 0
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue

    /// Liquid Glass theme: the bar floats as a glass capsule instead of a black strip.
    private var isGlass: Bool { AppTheme.resolve(themeRaw) == .liquidGlass }
    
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

                                // On glass the selected tab keeps a soft pill behind it.
                                if isGlass && selectedTab == index {
                                    Capsule()
                                        .fill(Color.white.opacity(0.16))
                                        .frame(width: 56, height: 40)
                                }
                                
                                VStack(spacing: 2) {
                                    ZStack {
                                        Image(systemName: selectedTab == index ? tabs[index].activeIcon : tabs[index].icon)
                                            .font(.system(size: 22))
                                            // The classic dark grey disappears against glass.
                                            .foregroundColor(selectedTab == index
                                                ? .white
                                                : (isGlass ? Color.white.opacity(0.6) : Color(red: 68/255, green: 68/255, blue: 68/255)))
                                        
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
                .padding(.bottom, isGlass ? 0 : safeAreaBottom)
                .themedChromeBackground(
                    in: RoundedRectangle(cornerRadius: isGlass ? 30 : 0, style: .continuous),
                    classicColor: .black,
                    interactive: true
                )
                // The glass capsule sits inside the strip the classic bar fills, so screens
                // that leave room for the bar need no changes.
                .padding(.horizontal, isGlass ? 16 : 0)
                .padding(.bottom, isGlass ? max(safeAreaBottom - 10, 6) : 0)
            }
        }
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

