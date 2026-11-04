import SwiftUI
import Supabase

struct AppHeader: View {
    var avatarUrl: String?
    var auxRating: Int?
    var inGameCurrency: Double?
    var openedCardCount: Int?
    var avatarUploading: Bool = false
    var onAvatarPress: (() -> Void)?
    var onSettingsPress: (() -> Void)?
    
    private func formatCurrency(_ amount: Double) -> String {
        return String(format: "%.2f", amount)
    }
    
    var body: some View {
        HStack {
            // Profile Section (Left)
            HStack(spacing: 8) {
                Button(action: {
                    onAvatarPress?()
                }) {
                    ZStack {
                        CachedAsyncImage(url: URL(string: avatarUrl ?? "")) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } placeholder: {
                            Image(systemName: "person.circle.fill")
                                .foregroundColor(.gray)
                        }
                        .frame(width: 40, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.white, lineWidth: 1)
                        )
                        
                        if avatarUploading {
                            Color.black.opacity(0.7)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Color(red: 127/255, green: 108/255, blue: 255/255)))
                        }
                    }
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 3) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 15))
                            .foregroundColor(Color(red: 179/255, green: 179/255, blue: 179/255))
                        Text("\(openedCardCount ?? 0)")
                            .font(.system(size: 11))
                            .foregroundColor(Color(red: 179/255, green: 179/255, blue: 179/255))
                    }
                    
                    HStack(spacing: 4) {
                        Image(systemName: "circle.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
                        Text(formatCurrency(inGameCurrency ?? 0.0))
                            .font(.system(size: 11))
                            .foregroundColor(Color(red: 179/255, green: 179/255, blue: 179/255))
                    }
                }
            }
            
            Spacer()
            
            // Settings Button (Right)
            Button(action: {
                onSettingsPress?()
            }) {
                ZStack {
                    Circle()
                        .fill(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.15))
                        .frame(width: 40, height: 40)
                        .overlay(
                            Circle()
                                .stroke(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.3), lineWidth: 1)
                        )
                    
                    Image(systemName: "gearshape")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color(red: 28/255, green: 28/255, blue: 28/255))
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color(red: 40/255, green: 40/255, blue: 40/255)),
            alignment: .bottom
        )
    }
}

#Preview {
    AppHeader(
        avatarUrl: nil,
        auxRating: 1200,
        inGameCurrency: 500.75,
        openedCardCount: 42,
        onAvatarPress: {},
        onSettingsPress: {}
    )
    .background(Color.black)
}

