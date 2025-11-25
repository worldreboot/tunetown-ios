import SwiftUI
import Supabase

struct RhythmGameLeaderboardView: View {
    let trackId: String
    let trackTitle: String?
    let artistName: String?
    var onPlay: (() -> Void)? = nil
    
    @State private var entries: [RhythmGameService.LeaderboardEntry] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var bestPerUser = true
    
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            if isLoading {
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
                            await loadLeaderboard()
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
                    VStack(spacing: 8) {
                        Text("Leaderboard")
                            .font(.title)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                        
                        if let title = trackTitle {
                            Text(title)
                                .font(.headline)
                                .foregroundColor(.gray)
                        }
                        
                        if let artist = artistName {
                            Text(artist)
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }
                        
                        // Toggle between best per user and all runs
                        Picker("View", selection: $bestPerUser) {
                            Text("Best Scores").tag(true)
                            Text("All Runs").tag(false)
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .padding(.horizontal)
                        .onChange(of: bestPerUser) { _ in
                            Task {
                                await loadLeaderboard()
                            }
                        }
                        
                        // Play button (only shown in slide-in mode)
                        if let onPlay = onPlay {
                            Button(action: onPlay) {
                                HStack {
                                    Image(systemName: "play.fill")
                                    Text("Play Rhythm Game")
                                        .fontWeight(.semibold)
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    LinearGradient(
                                        colors: [Color.blue, Color.purple],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .cornerRadius(12)
                            }
                            .padding(.horizontal)
                            .padding(.top, 8)
                        }
                    }
                    .padding()
                    .background(Color.black.opacity(0.8))
                    
                    // Leaderboard list
                    if entries.isEmpty {
                        VStack(spacing: 20) {
                            Image(systemName: "trophy")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                            Text("No scores yet")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("Be the first to set a score!")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 12) {
                                ForEach(entries) { entry in
                                    LeaderboardRow(entry: entry)
                                }
                            }
                            .padding()
                        }
                    }
                }
            }
        }
        .onAppear {
            Task {
                await loadLeaderboard()
            }
        }
    }
    
    private func loadLeaderboard() async {
        isLoading = true
        errorMessage = nil
        
        do {
            let leaderboard = try await RhythmGameService.shared.getLeaderboard(
                trackId: trackId,
                limit: 100,
                bestPerUser: bestPerUser
            )
            
            await MainActor.run {
                entries = leaderboard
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

struct LeaderboardRow: View {
    let entry: RhythmGameService.LeaderboardEntry
    
    var body: some View {
        HStack(spacing: 12) {
            // Rank
            Text("#\(entry.rank)")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(rankColor(entry.rank))
                .frame(width: 45, alignment: .leading)
            
            // Avatar - rounded square
            if let avatarUrl = entry.avatarUrl, let url = URL(string: avatarUrl) {
                AsyncImage(url: url) { image in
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
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                    )
            }
            
            // Username - give it flexible space
            Text(entry.username)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white)
                .lineLimit(1)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            
            // Accuracy (only stat shown)
            Text("\(String(format: "%.2f", entry.accuracy * 100))%")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 75, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
    }
    
    private func rankColor(_ rank: Int64) -> Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return Color(red: 0.8, green: 0.5, blue: 0.2) // Bronze
        default: return .white
        }
    }
}

