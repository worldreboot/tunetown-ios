import SwiftUI

struct ArtistLevelBadge: View {
    let level: Int
    let fontSize: CGFloat
    let progressRankKey: String? // Optional progress rank key (rare/uncommon/common/epic)
    
    init(level: Int, fontSize: CGFloat, progressRankKey: String? = nil) {
        self.level = level
        self.fontSize = fontSize
        self.progressRankKey = progressRankKey
    }
    
    @State private var glowProgress: Double = 0
    @State private var shimmerOffset: CGFloat = -100
    @State private var pillWidth: CGFloat = 0
    
    // Map progress rank key or level to badge style
    // If progressRankKey is provided, use it (rare=gold, uncommon=silver, common=bronze, epic=epic)
    // Otherwise fall back to level-based mapping (10+=epic, 7-9=gold, 4-6=silver, 1-3=bronze)
    private var badgeStyle: PremiumBadgeVisual {
        if let rankKey = progressRankKey {
            // Use progress rank key (collection completion based)
            let normalizedKey = rankKey.lowercased()
            switch normalizedKey {
            case "epic", "legendary":
                return PremiumBadgeStyles.epic
            case "rare":
                return PremiumBadgeStyles.craft1 // Gold
            case "uncommon":
                return PremiumBadgeStyles.craft2 // Silver
            case "common":
                return PremiumBadgeStyles.craft3 // Bronze
            default:
                // Fall through to level-based mapping
                break
            }
        }
        
        // Fall back to level-based mapping (XP based)
        if level >= 10 {
            return PremiumBadgeStyles.epic // Epic style for high levels
        } else if level >= 7 {
            return PremiumBadgeStyles.craft1 // Gold
        } else if level >= 4 {
            return PremiumBadgeStyles.craft2 // Silver
        } else {
            return PremiumBadgeStyles.craft3 // Bronze
        }
    }
    
    private var displayText: String {
        if let rankKey = progressRankKey {
            // Use progress rank key (collection completion based)
            let normalizedKey = rankKey.lowercased()
            switch normalizedKey {
            case "epic", "legendary":
                return "Epic"
            case "rare":
                return "Gold"
            case "uncommon":
                return "Silver"
            case "common":
                return "Bronze"
            default:
                // Fall through to level-based mapping
                break
            }
        }
        
        // Fall back to level-based mapping (XP based)
        if level >= 10 {
            return "Epic"
        } else if level >= 7 {
            return "Gold"
        } else if level >= 4 {
            return "Silver"
        } else {
            return "Bronze"
        }
    }
    
    private var shouldShowSheen: Bool {
        // Show sheen for silver and gold tiers
        if let rankKey = progressRankKey {
            let normalizedKey = rankKey.lowercased()
            return normalizedKey == "rare" || normalizedKey == "uncommon"
        }
        // Fall back to level-based: silver (level 4-6) and gold (level 7-9)
        return level >= 4 && level <= 9
    }
    
    private var shouldShowGlow: Bool {
        // Show glow for silver, gold, and epic tiers only (not bronze)
        if let rankKey = progressRankKey {
            let normalizedKey = rankKey.lowercased()
            return normalizedKey == "rare" || normalizedKey == "uncommon" || normalizedKey == "epic" || normalizedKey == "legendary"
        }
        // Fall back to level-based
        return level >= 4
    }
    
    // Pill shape dimensions - dynamically sized based on text
    private var pillHeight: CGFloat {
        fontSize * 2.2
    }
    
    private var horizontalPadding: CGFloat {
        fontSize * 0.8
    }
    
    private var pillCornerRadius: CGFloat {
        pillHeight / 2 // Makes it a perfect pill shape
    }
    
    // Helper to convert rgba string to Color
    private func colorFromRGBA(_ rgbaString: String) -> Color {
        // Try hex first
        if let hexColor = Color(hex: rgbaString) {
            return hexColor
        }
        
        // Parse rgba format: "rgba(r, g, b, a)"
        if rgbaString.hasPrefix("rgba(") && rgbaString.hasSuffix(")") {
            let content = rgbaString
                .replacingOccurrences(of: "rgba(", with: "")
                .replacingOccurrences(of: ")", with: "")
                .replacingOccurrences(of: " ", with: "")
            let components = content.split(separator: ",")
            
            if components.count == 4,
               let r = Double(components[0]),
               let g = Double(components[1]),
               let b = Double(components[2]),
               let a = Double(components[3]) {
                return Color(
                    red: r / 255.0,
                    green: g / 255.0,
                    blue: b / 255.0,
                    opacity: a
                )
            }
        }
        
        // Fallback: use first gradient color
        if let gradientColor = Color(hex: badgeStyle.gradient[0]) {
            return gradientColor
        }
        
        return Color.clear
    }
    
    private var glowColor: Color {
        colorFromRGBA(badgeStyle.glowColor)
    }
    
    var body: some View {
        Text(displayText)
            .font(.monumentExtended(size: fontSize))
            .foregroundColor(Color(hex: badgeStyle.textColor) ?? .black)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, fontSize * 0.25)
            .frame(height: pillHeight)
            .fixedSize(horizontal: true, vertical: false)
            .background(
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let height = geometry.size.height
                    
                    ZStack {
                        // Outer glow (blurred) - pill shaped, only for non-bronze tiers
                        if shouldShowGlow {
                            RoundedRectangle(cornerRadius: pillCornerRadius)
                                .fill(glowColor)
                                .opacity(0.4 + glowProgress * 0.6)
                                .blur(radius: 2)
                                .frame(
                                    width: width + glowProgress * fontSize * 0.12,
                                    height: height + glowProgress * fontSize * 0.12
                                )
                        }
                        
                        // Inner glow - pill shaped, only for non-bronze tiers
                        if shouldShowGlow {
                            RoundedRectangle(cornerRadius: pillCornerRadius)
                                .fill(glowColor)
                                .opacity(0.3 + glowProgress * 0.45)
                                .blur(radius: 1)
                                .frame(
                                    width: width + glowProgress * fontSize * 0.1,
                                    height: height + glowProgress * fontSize * 0.1
                                )
                        }
                        
                        // Badge background with gradient (pill shaped)
                        RoundedRectangle(cornerRadius: pillCornerRadius)
                            .fill(
                                LinearGradient(
                                    gradient: Gradient(colors: [
                                        Color(hex: badgeStyle.gradient[0]) ?? Color.clear,
                                        Color(hex: badgeStyle.gradient[1]) ?? Color.clear
                                    ]),
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: width, height: height)
                            .overlay(
                                RoundedRectangle(cornerRadius: pillCornerRadius)
                                    .stroke(Color.white.opacity(0.18), lineWidth: 1.2)
                            )
                        
                        // Sheen effect overlay - for silver and gold tiers
                        if shouldShowSheen {
                            LinearGradient(
                                gradient: Gradient(stops: [
                                    .init(color: .clear, location: 0.0),
                                    .init(color: .clear, location: 0.4),
                                    .init(color: Color.white.opacity(0.4), location: 0.5),
                                    .init(color: .clear, location: 0.6),
                                    .init(color: .clear, location: 1.0)
                                ]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: fontSize * 2.0)
                            .offset(x: shimmerOffset)
                            .blendMode(.overlay)
                            .frame(width: width, height: height)
                            .clipShape(RoundedRectangle(cornerRadius: pillCornerRadius))
                        }
                    }
                    .onAppear {
                        // Update pill width for shimmer animation
                        pillWidth = width
                    }
                    .onChange(of: geometry.size.width) { newWidth in
                        pillWidth = newWidth
                    }
                }
            )
            .onAppear {
                // Pulsing glow animation - only for non-bronze tiers
                if shouldShowGlow {
                    withAnimation(
                        .easeInOut(duration: 0.8)
                        .repeatForever(autoreverses: true)
                    ) {
                        glowProgress = 1.0
                    }
                }
                
                // Sheen sweep animation
                if shouldShowSheen {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation(
                            .linear(duration: 2.5)
                            .repeatForever(autoreverses: false)
                        ) {
                            shimmerOffset = pillWidth > 0 ? pillWidth + fontSize * 2.0 : fontSize * 5.0
                        }
                    }
                }
            }
            .onChange(of: pillWidth) { newWidth in
                if shouldShowSheen && newWidth > 0 {
                    shimmerOffset = newWidth + fontSize * 2.0
                }
            }
    }
}

#Preview {
    HStack {
        ArtistLevelBadge(level: 1, fontSize: 14)
        ArtistLevelBadge(level: 4, fontSize: 14)
        ArtistLevelBadge(level: 7, fontSize: 14)
        ArtistLevelBadge(level: 10, fontSize: 14)
        ArtistLevelBadge(level: 15, fontSize: 14)
    }
    .padding()
    .background(Color.black)
}

