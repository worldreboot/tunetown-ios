import SwiftUI

struct DropRevealModal: View {
    let drop: Drop
    @Binding var isVisible: Bool
    let onClose: () -> Void
    let onNextDrop: (() -> Void)?
    let hasNextDrop: Bool
    
    var body: some View {
        if isVisible {
            ZStack {
                Color.black.opacity(0.8)
                    .ignoresSafeArea()
                    .onTapGesture {
                        onClose()
                    }
                
                VStack(spacing: 20) {
                    // Drop Card Image
                    CachedAsyncImage(url: URL(string: drop.imageUrl ?? "")) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.gray.opacity(0.3))
                    }
                    .frame(height: 300)
                    .cornerRadius(12)
                    .padding()
                    
                    // Drop Info
                    VStack(spacing: 8) {
                        Text(drop.trackName)
                            .font(.title2)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                        
                        Text(drop.artistName)
                            .font(.title3)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                        
                        if let albumName = drop.albumName {
                            Text(albumName)
                                .font(.subheadline)
                                .foregroundColor(.gray.opacity(0.8))
                                .multilineTextAlignment(.center)
                        }
                        
                        // Rarity Badge
                        Text(drop.rarityTier.uppercased())
                            .font(.caption)
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                            .cornerRadius(15)
                            .padding(.top, 8)
                    }
                    .padding(.horizontal)
                    
                    // Action Buttons
                    HStack(spacing: 16) {
                        Button(action: onClose) {
                            Text("Close")
                                .fontWeight(.semibold)
                                .foregroundColor(.white)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 24)
                                .background(Color.gray.opacity(0.3))
                                .cornerRadius(12)
                        }
                        
                        if let onNext = onNextDrop, hasNextDrop {
                            Button(action: onNext) {
                                HStack {
                                    Text("Next Drop")
                                        .fontWeight(.semibold)
                                    Image(systemName: "arrow.right")
                                }
                                .foregroundColor(.white)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 24)
                                .background(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 1.0, green: 0.43, blue: 0.78),
                                            Color(red: 0.5, green: 0.42, blue: 1.0)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .cornerRadius(12)
                            }
                        }
                    }
                    .padding()
                }
                .background(Color(red: 30/255, green: 30/255, blue: 30/255))
                .cornerRadius(20)
                .padding()
            }
            .transition(.opacity)
        }
    }
}

#Preview {
    DropRevealModal(
        drop: Drop(
            id: 1,
            userId: "test",
            spotifyTrackId: nil as String?,
            trackName: "Test Track",
            artistName: "Test Artist",
            albumName: "Test Album",
            imageUrl: nil as String?,
            spotifyPopularity: nil as Int?,
            rarityTier: "common",
            sourceData: nil as [String: AnyCodable]?,
            droppedAt: "",
            isOpened: true
        ),
        isVisible: .constant(true),
        onClose: {},
        onNextDrop: nil as (() -> Void)?,
        hasNextDrop: false
    )
}

