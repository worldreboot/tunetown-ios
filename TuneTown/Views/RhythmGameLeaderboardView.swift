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
                    VStack(spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(trackTitle ?? "Leaderboard")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                
                                Text(artistName ?? "Rhythm ranking")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.46))
                                    .lineLimit(1)
                            }
                            
                            Spacer()
                            
                            Text("\(entries.count)")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundColor(.white.opacity(0.58))
                                .monospacedDigit()
                        }
                        
                        Picker("View", selection: $bestPerUser) {
                            Text("Best").tag(true)
                            Text("All Runs").tag(false)
                        }
                        .pickerStyle(SegmentedPickerStyle())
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
                                    Text("Play")
                                        .fontWeight(.semibold)
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color.white.opacity(0.14))
                                .cornerRadius(8)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color(red: 0.05, green: 0.05, blue: 0.07))
                    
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
                            LazyVStack(spacing: 2) {
                                ForEach(entries) { entry in
                                    LeaderboardRow(entry: entry)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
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
    
    private var noteCount: Int {
        entry.perfectCount + entry.greatCount + entry.goodCount + entry.missCount
    }
    
    var body: some View {
        HStack(spacing: 10) {
            Text("\(entry.rank)")
                .font(.system(size: 15, weight: .black, design: .rounded))
                .foregroundColor(rankColor(entry.rank))
                .monospacedDigit()
                .frame(width: 30, alignment: .center)
            
            avatar
            
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.username)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                HStack(spacing: 8) {
                    // Abbreviations of the in-game names: PERFECT+, PERFECT, GREAT, MISS.
                    judgementText("P+", entry.perfectCount, Color(red: 1, green: 0.82, blue: 0.28))
                    judgementText("P", entry.greatCount, Color(red: 0.43, green: 1, blue: 0.60))
                    judgementText("G", entry.goodCount, Color(red: 0.48, green: 0.76, blue: 1))
                    judgementText("M", entry.missCount, Color.white.opacity(0.48))
                }
                .lineLimit(1)
                
                Text("x\(entry.maxCombo) combo  •  \(noteCount) notes")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.38))
                    .lineLimit(1)
                    .monospacedDigit()
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            
            VStack(alignment: .trailing, spacing: 4) {
                Text("\(entry.score)")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                
                Text(String(format: "%.2f%%", entry.accuracy * 100))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
                    .monospacedDigit()
            }
            .frame(width: 92, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(rowBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(rankColor(entry.rank).opacity(entry.rank <= 3 ? 0.55 : 0.12), lineWidth: 1)
                )
        )
    }
    
    @ViewBuilder
    private var avatar: some View {
        if let avatarUrl = entry.avatarUrl, let url = URL(string: avatarUrl) {
            CachedAsyncImage(url: url) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.gray.opacity(0.3))
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.gray.opacity(0.3))
                .frame(width: 36, height: 36)
                .overlay(
                    Text(String(entry.username.prefix(1)).uppercased())
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                )
        }
    }
    
    private var rowBackground: Color {
        switch entry.rank {
        case 1: return Color(red: 0.15, green: 0.12, blue: 0.05).opacity(0.94)
        case 2: return Color.white.opacity(0.105)
        case 3: return Color(red: 0.16, green: 0.09, blue: 0.04).opacity(0.9)
        default: return Color.white.opacity(0.055)
        }
    }
    
    private func judgementText(_ label: String, _ count: Int, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .foregroundColor(color)
            Text("\(count)")
                .foregroundColor(.white.opacity(0.66))
                .monospacedDigit()
        }
        .font(.system(size: 10, weight: .black, design: .rounded))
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
