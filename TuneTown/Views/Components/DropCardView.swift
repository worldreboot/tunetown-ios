import SwiftUI

struct DropCardView: View {
    let imageUrl: String?
    let title: String
    let artist: String
    let rarityTier: String
    let backgroundColor: String
    let borderColor: String
    
    var body: some View {
        VStack(spacing: 0) {
            // Image Area
            ZStack {
                Rectangle()
                    .fill(Color(hex: backgroundColor) ?? Color.black)
                
                if let imageUrl = imageUrl, let url = URL(string: imageUrl) {
                    CachedAsyncImage(url: url) { phase in
                        switch phase {
                        case .empty:
                            ProgressView()
                                .tint(.white)
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        case .failure:
                            Image(systemName: "music.note")
                                .foregroundColor(.white.opacity(0.3))
                                .font(.system(size: 40))
                        @unknown default:
                            EmptyView()
                        }
                    }
                } else {
                    Image(systemName: "music.note")
                        .foregroundColor(.white.opacity(0.3))
                        .font(.system(size: 40))
                }
                
                // Rarity Badge
                VStack {
                    HStack {
                        Spacer()
                        Text(rarityTier.uppercased())
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(getRarityColor(rarityTier))
                            .cornerRadius(4)
                    }
                    Spacer()
                }
                .padding(8)
            }
            .frame(height: 140) // Fixed height for image area
            .clipped()
            
            // Info Area
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Text(artist)
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: "#1A1A1A"))
        }
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color(hex: borderColor) ?? Color.clear, lineWidth: 2)
        )
        .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
    }
    
    private func getRarityColor(_ tier: String) -> Color {
        switch tier.lowercased() {
        case "common": return Color.gray
        case "rare": return Color.blue
        case "epic": return Color.purple
        case "legendary": return Color.orange
        default: return Color.gray
        }
    }
}


