import SwiftUI
import Supabase

struct NetWorthLeaderboardEntry: Identifiable {
    let id: String
    let rank: Int
    let userId: String
    let username: String
    let avatarUrl: String?
    let netWorth: Double
}

struct LeaderboardsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hideTabBar) private var hideTabBar
    
    @State private var entries: [NetWorthLeaderboardEntry] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var currentPage = 0
    @State private var hasMore = true
    private let pageSize = 20
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if isLoading && entries.isEmpty {
                VStack(spacing: 20) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    Text("Loading leaderboard...")
                        .foregroundColor(.white)
                }
            } else if let error = errorMessage {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 50))
                        .foregroundColor(.red)
                    Text("Error loading leaderboard")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Button("Retry") {
                        Task {
                            await loadLeaderboard(page: 0, reset: true)
                        }
                    }
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(8)
                }
            } else {
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        Button(action: {
                            dismiss()
                        }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        
                        Spacer()
                        
                        Text("Net Worth")
                            .font(.monumentExtended(size: 24))
                            .foregroundColor(.white)
                        
                        Spacer()
                        
                        // Invisible button for balance
                        Button(action: {}) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.clear)
                        }
                        .disabled(true)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 20)
                    
                    // Leaderboard list
                    if entries.isEmpty {
                        VStack(spacing: 20) {
                            Image(systemName: "trophy")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                            Text("No entries yet")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("Be the first to appear on the leaderboard!")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(entries) { entry in
                                    NetWorthLeaderboardRow(entry: entry)
                                }
                                
                                // Load more button
                                if hasMore {
                                    Button(action: {
                                        Task {
                                            await loadLeaderboard(page: currentPage + 1, reset: false)
                                        }
                                    }) {
                                        Text("Load More")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.white)
                                            .padding(.vertical, 12)
                                            .padding(.horizontal, 24)
                                            .background(Color.white.opacity(0.1))
                                            .cornerRadius(8)
                                    }
                                    .padding(.top, 8)
                                }
                            }
                            .padding()
                        }
                    }
                }
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            hideTabBar?(true)
            Task {
                await loadLeaderboard(page: 0, reset: true)
            }
        }
        .onDisappear {
            hideTabBar?(false)
        }
    }
    
    private func loadLeaderboard(page: Int, reset: Bool) async {
        if reset {
            await MainActor.run {
                isLoading = true
                errorMessage = nil
                entries = []
                currentPage = 0
                hasMore = true
            }
        }
        
        do {
            let from = page * pageSize
            let to = from + pageSize - 1
            
            // Use RPC function to get net worth leaderboard (card value + coins)
            let leaderboardData: [NetWorthLeaderboardRPC] = try await SupabaseManager.client
                .rpc("get_net_worth_leaderboard", params: [
                    "p_from": AnyCodable(from),
                    "p_to": AnyCodable(to)
                ])
                .execute()
                .value
            
            let newEntries = leaderboardData
                .map { item in
                    NetWorthLeaderboardEntry(
                        id: item.userId,
                        rank: item.rankNum,
                        userId: item.userId,
                        username: item.fullName?.trimmingCharacters(in: .whitespaces) ?? item.username ?? "N/A",
                        avatarUrl: item.avatarUrl,
                        netWorth: item.netWorth
                    )
                }
            
            await MainActor.run {
                if reset {
                    entries = newEntries
                } else {
                    entries.append(contentsOf: newEntries)
                }
                currentPage = page
                hasMore = newEntries.count == pageSize
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }
}

struct NetWorthLeaderboardRPC: Codable {
    let userId: String
    let username: String?
    let fullName: String?
    let avatarUrl: String?
    let netWorth: Double
    let cardValue: Double
    let coins: Double
    let rankNum: Int
    
    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case username
        case fullName = "full_name"
        case avatarUrl = "avatar_url"
        case netWorth = "net_worth"
        case cardValue = "card_value"
        case coins
        case rankNum = "rank_num"
    }
}

struct NetWorthLeaderboardRow: View {
    let entry: NetWorthLeaderboardEntry
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank
            Text("#\(entry.rank)")
                .font(.monumentExtended(size: 18))
                .foregroundColor(rankColor(entry.rank))
                .frame(width: 50, alignment: .leading)
            
            // Avatar
            if let avatarUrl = entry.avatarUrl, let url = URL(string: avatarUrl) {
                CachedAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.3))
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Text(String(entry.username.prefix(1)).uppercased())
                            .font(.monumentExtended(size: 18))
                            .foregroundColor(.white)
                    )
            }
            
            // Username
            Text(entry.username)
                .font(.monumentExtended(size: 16))
                .foregroundColor(.white)
                .lineLimit(1)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            
            // Net Worth (Card Value + Coins)
            HStack(spacing: 4) {
                CachedAsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } placeholder: {
                    Image(systemName: "dollarsign.circle.fill")
                        .resizable()
                        .foregroundColor(coinStrokeColor(for: entry.netWorth))
                }
                .frame(width: 16, height: 16)
                
                strokedText(formatValue(entry.netWorth), fontSize: 18, amount: entry.netWorth)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(minWidth: 100, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
    }
    
    private func rankColor(_ rank: Int) -> Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return Color(red: 0.8, green: 0.5, blue: 0.2) // Bronze
        default: return .white
        }
    }
    
    private func formatValue(_ value: Double) -> String {
        if value >= 1000000 {
            return String(format: "%.1fM", value / 1000000)
        } else if value >= 1000 {
            return String(format: "%.1fK", value / 1000)
        } else {
            return String(format: "%.0f", value)
        }
    }
    
    // Modern Minimalist color coding: White text with colored stroke based on magnitude
    private func coinStrokeColor(for amount: Double) -> Color {
        if amount >= 100000 {
            // Vault tier (100,000+): Amethyst/Purple stroke
            return Color(red: 0xD5/255.0, green: 0x00/255.0, blue: 0xF9/255.0) // #D500F9
        } else if amount >= 10000 {
            // Bank tier (10,000+): Emerald/Mint stroke
            return Color(red: 0x00/255.0, green: 0xE6/255.0, blue: 0x76/255.0) // #00E676
        } else if amount >= 1000 {
            // Stack tier (1,000+): Gold/Yellow stroke
            return Color(red: 0xFF/255.0, green: 0xC1/255.0, blue: 0x07/255.0) // #FFC107
        } else {
            // Pocket Change tier (0-999): Black outline/shadow
            return Color.black
        }
    }
    
    // Helper function to create text with stroke effect
    @ViewBuilder
    private func strokedText(_ text: String, fontSize: CGFloat, amount: Double) -> some View {
        let strokeWidth: CGFloat = max(1, fontSize * 0.08) // Proportional stroke width
        ZStack {
            // Stroke layer (multiple offsets to create outline)
            ForEach([-1, 0, 1], id: \.self) { x in
                ForEach([-1, 0, 1], id: \.self) { y in
                    if x != 0 || y != 0 {
                        Text(text)
                            .font(.monumentExtended(size: fontSize))
                            .foregroundColor(coinStrokeColor(for: amount))
                            .offset(x: CGFloat(x) * strokeWidth, y: CGFloat(y) * strokeWidth)
                    }
                }
            }
            // White text on top
            Text(text)
                .font(.monumentExtended(size: fontSize))
                .foregroundColor(.white)
        }
    }
}

#Preview {
    LeaderboardsView()
}

