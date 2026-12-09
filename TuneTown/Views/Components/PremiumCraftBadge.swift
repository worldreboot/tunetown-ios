import SwiftUI

struct PremiumCraftBadge: View {
    let craftNumber: Int
    let fontSize: CGFloat
    let rarityTier: String?
    
    /// When false the badge is drawn once, with the glow at a fixed mid level and no sheen. Grid
    /// cards pass false: every badge on screen pulsing (its frame and two blurs, every frame) cost
    /// about 20% CPU on an idle Library screen on an iPhone 8 Plus.
    let animated: Bool

    @State private var glowProgress: Double
    @State private var shimmerOffset: CGFloat = -100

    init(craftNumber: Int, fontSize: CGFloat, rarityTier: String? = nil, animated: Bool = true) {
        self.craftNumber = craftNumber
        self.fontSize = fontSize
        self.rarityTier = rarityTier
        self.animated = animated
        _glowProgress = State(initialValue: animated ? 0 : 0.5)
    }
    
    private var badgeStyle: PremiumBadgeVisual? {
        PremiumBadgeStyles.style(for: craftNumber)
    }
    
    // For library cards, get premium badge style based on rarity instead of craft number
    private var rarityBasedBadgeStyle: PremiumBadgeVisual? {
        guard let rarityTier = rarityTier else {
            return badgeStyle
        }
        let normalized = normalizeRarity(rarityTier)
        switch normalized {
        case "epic":
            return PremiumBadgeStyles.epic // Epic-specific purple/gold gradient
        case "rare":
            return PremiumBadgeStyles.style(for: 1) // craft1 = gold
        case "uncommon":
            return PremiumBadgeStyles.style(for: 2) // craft2 = silver
        case "common":
            return PremiumBadgeStyles.style(for: 3) // craft3 = bronze
        default:
            return PremiumBadgeStyles.style(for: 3) // default to bronze
        }
    }
    
    // For library cards, use rarity-based premium badge styling
    private var shouldUseRarityStyling: Bool {
        rarityTier != nil
    }
    
    private var displayText: String {
        "#\(craftNumber)"
    }
    
    // Calculate number of digits to adjust sizing
    private var numberOfDigits: Int {
        String(craftNumber).count
    }
    
    private var adjustedFontSize: CGFloat {
        Self.textSize(craftNumber: craftNumber, fontSize: fontSize)
    }

    private var badgeWidth: CGFloat {
        Self.width(craftNumber: craftNumber, fontSize: fontSize)
    }

    /// The number's font size: smaller the more digits it has, so thousands still fit.
    static func textSize(craftNumber: Int, fontSize: CGFloat) -> CGFloat {
        switch String(craftNumber).count {
        case 1: return fontSize
        case 2: return fontSize * 0.9
        case 3: return fontSize * 0.75
        default: return fontSize * 0.66
        }
    }

    /// The badge's width: wider the more digits the number has.
    static func width(craftNumber: Int, fontSize: CGFloat) -> CGFloat {
        let digits = String(craftNumber).count
        switch digits {
        case 1: return fontSize * 3.2
        case 2: return fontSize * 3.5
        case 3: return fontSize * 4.0
        default: return fontSize * (4.0 + 0.65 * CGFloat(digits - 3))
        }
    }
    
    var body: some View {
        // If rarityTier is provided (library cards), use rarity-based premium badge styling
        // craft1 (gold) for rare, craft2 (silver) for uncommon, craft3 (bronze) for common
        // Otherwise use premium badge styling based on craft number (1, 2, 3)
        let styleToUse = shouldUseRarityStyling ? rarityBasedBadgeStyle : badgeStyle
        
        if let style = styleToUse {
            ZStack {
                // Outer glow (blurred)
                RoundedRectangle(cornerRadius: fontSize * 0.9)
                    .fill(Color(hex: style.glowColor) ?? Color.clear)
                    .opacity(0.4 + glowProgress * 0.6)
                    .blur(radius: 2)
                    .frame(
                        width: badgeWidth * 1.2 + glowProgress * fontSize * 0.12,
                        height: fontSize * 2.8 + glowProgress * fontSize * 0.12
                    )
                
                // Inner glow
                RoundedRectangle(cornerRadius: fontSize * 0.75)
                    .fill(Color(hex: style.glowColor) ?? Color.clear)
                    .opacity(0.3 + glowProgress * 0.45)
                    .blur(radius: 1)
                    .frame(
                        width: badgeWidth + glowProgress * fontSize * 0.1,
                        height: fontSize * 2.2 + glowProgress * fontSize * 0.1
                    )
                
                // Badge background with gradient
                RoundedRectangle(cornerRadius: fontSize * 0.65)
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
                    .frame(width: badgeWidth, height: fontSize * 2.2)
                    .overlay(
                        RoundedRectangle(cornerRadius: fontSize * 0.65)
                            .stroke(Color.white.opacity(0.18), lineWidth: 1.2)
                    )
                
                // Craft number text
                Text(displayText)
                    .font(.monumentExtended(size: adjustedFontSize))
                    .foregroundColor(Color(hex: style.textColor) ?? .black)
                    .minimumScaleFactor(0.7) // Allow further scaling if needed
                    .lineLimit(1)
                    .padding(.horizontal, fontSize * 0.8)
                    .padding(.vertical, fontSize * 0.3)
                
                // Sheen effect overlay - only for silver (uncommon) and gold (rare) rarities
                Group {
                    if !animated {
                        // A still sheen sits off-screen, so there is nothing to draw.
                        EmptyView()
                    } else if let rarityTier = rarityTier {
                        let normalized = normalizeRarity(rarityTier)
                        if normalized == "uncommon" || normalized == "rare" {
                            GeometryReader { geometry in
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
                            }
                            .frame(width: badgeWidth, height: fontSize * 2.2)
                            .clipShape(RoundedRectangle(cornerRadius: fontSize * 0.65))
                        }
                    } else {
                        // For non-library cards (no rarityTier), show sheen for craft 1 and 2 (gold and silver)
                        if craftNumber == 1 || craftNumber == 2 {
                            GeometryReader { geometry in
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
                            }
                            .frame(width: badgeWidth, height: fontSize * 2.2)
                            .clipShape(RoundedRectangle(cornerRadius: fontSize * 0.65))
                        }
                    }
                }
            }
            .onAppear {
                if animated { startAnimations() }
            }
            .onChange(of: animated) { isAnimated in
                if isAnimated { startAnimations() } else { stopAnimations() }
            }
        } else {
            // Non-premium craft number (fallback - use bronze if no rarity)
            let fallbackColor = Color.white.opacity(0.6)
            Text(displayText)
                .font(.monumentExtended(size: adjustedFontSize))
                .foregroundColor(fallbackColor)
                .minimumScaleFactor(0.7) // Allow further scaling if needed
                .lineLimit(1)
                .padding(.horizontal, fontSize * 0.8)
                .padding(.vertical, fontSize * 0.35)
                .background(
                    RoundedRectangle(cornerRadius: fontSize * 0.5)
                        .fill(Color.white.opacity(0.1))
                        .frame(width: badgeWidth, height: fontSize * 2.2)
                )
        }
    }

    // Sheen sweep only for silver (uncommon) and gold (rare); without a rarity, craft 1 and 2.
    private var showsSheen: Bool {
        if let rarityTier = rarityTier {
            let normalized = normalizeRarity(rarityTier)
            return normalized == "uncommon" || normalized == "rare"
        }
        return craftNumber == 1 || craftNumber == 2
    }

    private func startAnimations() {
        glowProgress = 0
        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
            glowProgress = 1.0
        }
        if showsSheen {
            shimmerOffset = -100
            withAnimation(.linear(duration: 2.5).repeatForever(autoreverses: false)) {
                shimmerOffset = badgeWidth + fontSize * 2.0
            }
        }
    }

    // Overwriting the repeatForever animations with short ones cancels them.
    private func stopAnimations() {
        withAnimation(.linear(duration: 0.1)) {
            glowProgress = 0.5
            shimmerOffset = -100
        }
    }
}

#Preview {
    HStack {
        PremiumCraftBadge(craftNumber: 1, fontSize: 16)
        PremiumCraftBadge(craftNumber: 2, fontSize: 16)
        PremiumCraftBadge(craftNumber: 3, fontSize: 16)
        PremiumCraftBadge(craftNumber: 42, fontSize: 16, rarityTier: "common")
        PremiumCraftBadge(craftNumber: 43, fontSize: 16, rarityTier: "uncommon")
        PremiumCraftBadge(craftNumber: 44, fontSize: 16, rarityTier: "rare")
    }
    .padding()
    .background(Color.black)
}

