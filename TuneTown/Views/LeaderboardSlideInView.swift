import SwiftUI

struct LeaderboardSlideInView: View {
    let drop: OpenedDrop
    let chartData: RhythmGameService.BeatChartResponse
    let onClose: () -> Void
    let onPlay: () -> Void
    
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Dimmed overlay to close
                Color.black.opacity(0.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onTapGesture {
                        onClose()
                    }
                
                // Leaderboard content sliding from left
                VStack(spacing: 0) {
                    // Close button at top
                    HStack {
                        Spacer()
                        Button(action: onClose) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.white)
                                .padding()
                        }
                    }
                    .background(Color.black.opacity(0.8))
                    
                    RhythmGameLeaderboardView(
                        trackId: chartData.trackId,
                        trackTitle: chartData.trackTitle,
                        artistName: chartData.artistName,
                        onPlay: onPlay
                    )
                }
                .frame(width: min(geometry.size.width * 0.85, 400))
                .background(Color.black)
                .shadow(color: .black.opacity(0.3), radius: 10, x: 5, y: 0)
            }
        }
    }
}

