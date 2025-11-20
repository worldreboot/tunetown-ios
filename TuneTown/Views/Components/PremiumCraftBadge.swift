import SwiftUI

struct PremiumCraftBadge: View {
    let craftNumber: Int
    let fontSize: CGFloat
    
    @State private var glowProgress: Double = 0
    @State private var shimmerOffset: CGFloat = -100
    
    private var badgeStyle: PremiumBadgeVisual? {
        PremiumBadgeStyles.style(for: craftNumber)
    }
    
    private var displayText: String {
        "#\(craftNumber)"
    }
    
    var body: some View {
        if let style = badgeStyle {
            ZStack {
                // Outer glow (blurred)
                RoundedRectangle(cornerRadius: fontSize * 0.65)
                    .fill(Color(hex: style.glowColor) ?? Color.clear)
                    .opacity(0.4 + glowProgress * 0.6)
                    .blur(radius: 2)
                    .frame(
                        width: fontSize * 2.8 + glowProgress * fontSize * 0.12,
                        height: fontSize * 2.8 + glowProgress * fontSize * 0.12
                    )
                
                // Inner glow
                RoundedRectangle(cornerRadius: fontSize * 0.55)
                    .fill(Color(hex: style.glowColor) ?? Color.clear)
                    .opacity(0.3 + glowProgress * 0.45)
                    .blur(radius: 1)
                    .frame(
                        width: fontSize * 2.2 + glowProgress * fontSize * 0.1,
                        height: fontSize * 2.2 + glowProgress * fontSize * 0.1
                    )
                
                // Badge background with gradient
                RoundedRectangle(cornerRadius: fontSize * 0.45)
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color(hex: style.gradient[0]) ?? Color.clear,
                                Color(hex: style.gradient[1]) ?? Color.clear
                            ]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: fontSize * 1.9, height: fontSize * 1.9)
                    .overlay(
                        RoundedRectangle(cornerRadius: fontSize * 0.45)
                            .stroke(Color.white.opacity(0.18), lineWidth: 1.2)
                    )
                    .overlay(
                        // Shimmer effect
                        GeometryReader { geometry in
                            LinearGradient(
                                gradient: Gradient(stops: [
                                    .init(color: .white.opacity(0), location: 0),
                                    .init(color: .white.opacity(0.95), location: 0.5),
                                    .init(color: .white.opacity(0), location: 1)
                                ]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: 80)
                            .offset(x: shimmerOffset)
                            .mask(
                                RoundedRectangle(cornerRadius: fontSize * 0.45)
                            )
                        }
                    )
                
                // Craft number text
                Text(displayText)
                    .font(.system(size: fontSize, weight: .bold, design: .rounded))
                    .foregroundColor(Color(hex: style.textColor) ?? .black)
            }
            .onAppear {
                // Pulsing glow animation
                withAnimation(
                    .easeInOut(duration: 0.8)
                    .repeatForever(autoreverses: true)
                ) {
                    glowProgress = 1.0
                }
                
                // Shimmer animation
                withAnimation(
                    .linear(duration: 1.0)
                    .repeatForever(autoreverses: false)
                ) {
                    shimmerOffset = 200
                }
            }
        } else {
            // Non-premium craft number (simple display)
            Text(displayText)
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.6))
                .padding(.horizontal, fontSize * 0.5)
                .padding(.vertical, fontSize * 0.35)
                .background(
                    RoundedRectangle(cornerRadius: fontSize * 0.3)
                        .fill(Color.white.opacity(0.1))
                )
        }
    }
}

#Preview {
    HStack {
        PremiumCraftBadge(craftNumber: 1, fontSize: 16)
        PremiumCraftBadge(craftNumber: 2, fontSize: 16)
        PremiumCraftBadge(craftNumber: 3, fontSize: 16)
        PremiumCraftBadge(craftNumber: 42, fontSize: 16)
    }
    .padding()
    .background(Color.black)
}

