import SwiftUI

struct CardView: View {
    let card: UserCard
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let onPress: () -> Void
    
    // Optional props for enhanced features
    var collectionName: String? = nil
    var tokenId: String? = nil
    var enableScrollAnimation: Bool = true
    var enable3DGestures: Bool = false
    var borderWidth: CGFloat = 12
    var staticBackgroundColor: String? = nil
    
    @State private var isPressed = false
    @State private var rotationX: Double = 0
    @State private var rotationY: Double = 0
    @State private var savedRotationX: Double = 0
    @State private var savedRotationY: Double = 0
    @State private var titleScrollOffset: CGFloat = 0
    @State private var titleScrollAnimation: Animation? = nil
    @State private var titleTextWidth: CGFloat = 0
    @State private var shimmerOffset: CGFloat = -100
    @State private var titleShimmerOffset: CGFloat = -100
    @State private var shouldStartTitleScroll: Bool = false
    @State private var titleScrollTarget: String? = nil
    @State private var titleScrollDuration: Double = 3.0
    @State private var needsScrolling: Bool = false
    
    // Epic Animation States
    @State private var auraScale: CGFloat = 1.0
    @State private var auraOpacity: Double = 0.5
    @State private var titleLightOpacity: Double = 0.0
    @State private var titleBlurRadius: CGFloat = 0.0
    
    // Layout constants
    private let imageTopPadding: CGFloat = 0
    private let textBlockPaddingFromImage: CGFloat = 8
    private let textHorizontalPadding: CGFloat = 18
    private let collectionInfoPaddingFromText: CGFloat = 8
    private let bottomPadding: CGFloat = 16
    private let craftNumberRightPadding: CGFloat = 16
    
    // Helper computed properties
    private var isEpic: Bool {
        let normalized = normalizeRarity(card.rarityTier)
        return normalized == "epic"
    }
    
    private var borderType: AnimatedBorderView.BorderType {
        let normalized = normalizeRarity(card.rarityTier)
        switch normalized {
        case "epic": return .epic
        case "rare": return .gold  // Rare should be gold
        case "uncommon": return .silver  // Uncommon should be silver
        case "common": return .bronze  // Common should be bronze
        case "bronze": return .bronze
        case "silver": return .silver
        default: return .bronze  // Default to bronze instead of gold
        }
    }
    
    private var backgroundColor: Color {
        // Static background takes precedence if provided
        if let staticBg = staticBackgroundColor,
           let color = Color(hex: staticBg) {
            return color
        }
        // Use palette background color if available
        if let paletteBg = card.albumArtPalettes?.backgroundColor,
           let color = Color(hex: paletteBg) {
            return color
        }
        
        // Epic specific default
        if isEpic {
            return Color(hex: "#1a1a1a") ?? Color.black
        }
        
        // Rarity-based fallback
        let bgHex = RarityBackgroundColors.color(for: card.rarityTier)
        return Color(hex: bgHex) ?? Color(red: 35/255, green: 36/255, blue: 58/255)
    }
    
    private var borderColor: Color {
        // Use palette border color if available
        if let paletteBorder = card.albumArtPalettes?.borderColor,
           let color = Color(hex: paletteBorder) {
            return color
        }
        // Rarity-based fallback (but prioritize rarity for library cards)
        let borderHex = RarityBorderColors.color(for: card.rarityTier)
        return Color(hex: borderHex) ?? Color(red: 127/255, green: 108/255, blue: 255/255)
    }
    
    private var isPremiumCraft: Bool {
        guard let craftNumber = card.craftNumber else { return false }
        return craftNumber == 1 || craftNumber == 2 || craftNumber == 3
    }
    
    private var premiumBadgeStyle: PremiumBadgeVisual? {
        guard let craftNumber = card.craftNumber else { return nil }
        return PremiumBadgeStyles.style(for: craftNumber)
    }
    
    private var availableTextWidth: CGFloat {
        cardWidth - borderWidth * 2 - textHorizontalPadding * 2
    }
    
    private var baseFontSize: CGFloat {
        max(8, cardWidth / 15) // Increased from /20 to /15
    }
    
    private var titleCalculatedFontSize: CGFloat {
        max(14, baseFontSize * 1.3) // Increased from 1.1 to 1.3
    }
    
    private var artistCalculatedFontSize: CGFloat {
        max(12, baseFontSize * 1.1) // Increased from 0.9 to 1.1
    }
    
    private var detailCalculatedFontSize: CGFloat {
        max(8, baseFontSize * 0.8)
    }
    
    private var craftCalculatedFontSize: CGFloat {
        max(16, cardWidth * 0.08) // Increased from 0.06 to 0.08
    }
    
    // MARK: - Epic Rainbow Aura
    private var epicRainbowAura: some View {
        ZStack {
            Color.white
                .blur(radius: 25)
                .scaleEffect(auraScale)
                .opacity(auraOpacity)
        }
        .frame(width: cardWidth + 20, height: cardHeight + 20) // Slightly tighter initial frame so expansion is visible
        .onAppear {
            // Breathing animation: Scale up/down and pulse opacity
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                auraScale = 1.15 // Expand by 15%
                auraOpacity = 0.8 // Pulse to higher opacity
                
                // Title blinding light effect (sync with aura)
                titleLightOpacity = 1.0 // Full blinding intensity
                titleBlurRadius = 4.0 // Soft bloom
            }
        }
    }
    
    var body: some View {
        Button(action: {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                    isPressed = false
                }
                onPress()
            }
        }) {
            ZStack {
                // Epic Aura Layer
                if isEpic {
                    epicRainbowAura
                }
                
                VStack(spacing: 0) {
                    // Album Art - Top Half (Full Width, No Borders)
                    ZStack {
                        AsyncImage(url: URL(string: card.imageUrl)) { phase in
                            switch phase {
                            case .empty:
                                ProgressView()
                                    .frame(width: cardWidth, height: cardHeight * 0.6)
                            case .success(let image):
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            case .failure:
                                Image(systemName: "music.note")
                                    .font(.system(size: 40))
                                    .foregroundColor(.white.opacity(0.5))
                            @unknown default:
                                EmptyView()
                            }
                        }
                        .mask(
                            LinearGradient(
                                gradient: Gradient(stops: [
                                    .init(color: .black, location: 0.0),
                                    .init(color: .black, location: 0.7),
                                    .init(color: .clear, location: 1.0)
                                ]),
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        
                        // Gradient overlay for smooth transition to bottom half color
                        LinearGradient(
                            gradient: Gradient(stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .clear, location: 0.5),
                                .init(color: backgroundColor.opacity(0.6), location: 0.8),
                                .init(color: backgroundColor, location: 1.0)
                            ]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .frame(width: cardWidth, height: cardHeight * 0.6)
                    .clipped()
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 28,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 28
                        )
                    )
                    
                    // Bottom Half - Background with Border
                    ZStack {
                        // Background
                        UnevenRoundedRectangle(
                            topLeadingRadius: 0,
                            bottomLeadingRadius: 28,
                            bottomTrailingRadius: 28,
                            topTrailingRadius: 0
                        )
                        .fill(backgroundColor)
                        .frame(width: cardWidth, height: cardHeight * 0.4)
                        .overlay(
                            // Animated border (sides and bottom only, U-shaped)
                            AnimatedBorderView(
                                borderType: borderType,
                                borderWidth: borderWidth,
                                cornerRadius: 28,
                                customBorderColor: card.albumArtPalettes?.borderColor,
                                topLeadingRadius: 0,
                                topTrailingRadius: 0,
                                bottomLeadingRadius: 28,
                                bottomTrailingRadius: 28,
                                isOpenTop: true // Use U-shaped border
                            )
                            .frame(width: cardWidth, height: cardHeight * 0.4)
                        )
                        
                        // Text Content Area - Centered in bottom half
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                VStack(alignment: .center, spacing: 4) {
                                    // Title with auto-scroll
                                    titleView
                                    
                                    // Artist name
                                    artistView
                                    
                                    // Collection Name & Token ID
                                    if let collectionName = collectionName {
                                        collectionNameView(collectionName)
                                    }
                                    if let tokenId = tokenId {
                                        tokenIdView(tokenId)
                                    }
                                }
                                .frame(width: cardWidth - borderWidth * 2)
                                Spacer()
                            }
                            .padding(.horizontal, textHorizontalPadding)
                            Spacer()
                        }
                        .frame(width: cardWidth, height: cardHeight * 0.4)
                    }
                    .clipped() // Clip to remove any border artifacts extending outside bounds
                }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
                
                // Craft Number Badge (Top Right, protruding)
                if let craftNumber = card.craftNumber {
                    craftNumberBadge(craftNumber)
                }
            }
            .padding(.top, 16) // Space for badge that protrudes upward
            .scaleEffect(isPressed ? 0.96 : 1.0)
            .rotation3DEffect(
                .degrees(rotationX),
                axis: (x: 1, y: 0, z: 0),
                perspective: 0.5
            )
            .rotation3DEffect(
                .degrees(rotationY),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.5
            )
            .if(enable3DGestures) { view in
                view.gesture(dragGesture)
            }
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - Title View with Auto-Scroll
    private var titleView: some View {
        // Always use single-line with scrolling - never wrap to multiple lines
        return GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Base text with gradient - always visible
                ZStack {
                    Text(card.trackName)
                        .font(.monumentExtended(size: titleCalculatedFontSize))
                        .fontWeight(.bold)
                        .foregroundStyle(premiumTextGradient)
                        .shadow(color: isEpic ? .white.opacity(0.8) : .clear, radius: isEpic ? 8 : 0)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    
                    // Blinding Light Effect Overlay (Epic only)
                    if isEpic {
                        Text(card.trackName)
                            .font(.monumentExtended(size: titleCalculatedFontSize))
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .blur(radius: titleBlurRadius) // Breathing blur
                            .opacity(titleLightOpacity) // Breathing opacity
                            .blendMode(.plusLighter) // Additive blend for "light" effect
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .background(
                        GeometryReader { textGeometry in
                            Color.clear.preference(
                                key: TextWidthPreferenceKey.self,
                                value: textGeometry.size.width
                            )
                        }
                    )
                    .offset(x: needsScrolling ? titleScrollOffset : (titleTextWidth > 0 && titleTextWidth < availableTextWidth ? (availableTextWidth - titleTextWidth) / 2 : 0)) // Center if short, align leading if long/scrolling
                    .overlay(
                        // Sheen effect overlay - only for silver (uncommon) and gold (rare) rarities
                        Group {
                            let normalized = normalizeRarity(card.rarityTier)
                            if normalized == "uncommon" || normalized == "rare" {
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
                                .frame(width: max(titleTextWidth, availableTextWidth) * 0.6)
                                .offset(x: titleShimmerOffset + (titleTextWidth > 0 && titleTextWidth < availableTextWidth ? (availableTextWidth - titleTextWidth) / 2 : 0))
                                .blendMode(.overlay)
                                .mask(
                                    // Mask sheen to text shape only
                                    Text(card.trackName)
                                        .font(.monumentExtended(size: titleCalculatedFontSize))
                                        .fontWeight(.bold)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .offset(x: titleTextWidth > 0 && titleTextWidth < availableTextWidth ? (availableTextWidth - titleTextWidth) / 2 : 0)
                                )
                            }
                        }
                    )
            }
            .frame(width: availableTextWidth, alignment: .leading)
            .clipped() // Clip content that overflows
            .frame(maxWidth: .infinity, alignment: .center) // Center the text block within the container
            .frame(height: titleCalculatedFontSize * 1.4)
            .onPreferenceChange(TextWidthPreferenceKey.self) { width in
                titleTextWidth = width
                let shouldScroll = width > availableTextWidth && enableScrollAnimation
                
                // Reset offset when scrolling state changes to ensure text starts at the beginning
                if shouldScroll != needsScrolling {
                    titleScrollOffset = 0
                }
                
                needsScrolling = shouldScroll
                
                // Enable scrolling if text width exceeds available width and scrolling is enabled
                if shouldScroll && titleScrollAnimation == nil {
                    startTitleScroll(totalWidth: width)
                } else if !shouldScroll {
                    // Reset scroll offset if text no longer needs scrolling
                    titleScrollOffset = 0
                }
            }
            .onAppear {
                // Start sheen animation for title - only for silver (uncommon) and gold (rare) rarities
                let normalized = normalizeRarity(card.rarityTier)
                if normalized == "uncommon" || normalized == "rare" {
                    withAnimation(
                        .linear(duration: 2.5)
                        .repeatForever(autoreverses: false)
                    ) {
                        titleShimmerOffset = availableTextWidth + availableTextWidth * 0.6
                    }
                }
            }
        }
        .frame(height: titleCalculatedFontSize * 1.4)
    }
    
    // MARK: - Artist View
    private var artistView: some View {
        let artistText = TextUtilities.getFirstArtistName(card.artistName)
        let processed = TextProcessor.processText(
            text: artistText,
            initialFontSize: artistCalculatedFontSize,
            minFontSize: max(6, artistCalculatedFontSize * 0.4),
            maxWidth: availableTextWidth,
            maxLines: 2,
            preventEllipsis: false
        )
        
        return VStack(alignment: .center, spacing: 0) {
                    ForEach(Array(processed.lines.enumerated()), id: \.offset) { _, line in
                        ZStack {
                            Text(line)
                                .font(.custom("Satoshi-Regular", size: processed.fontSize))
                                .fontWeight(.medium)
                                .foregroundColor(premiumArtistColor)
                                .shadow(color: isEpic ? .white.opacity(0.6) : .clear, radius: isEpic ? 5 : 0)
                                .multilineTextAlignment(.center)
                            
                            // Blinding Light Effect Overlay (Epic only)
                            if isEpic {
                                Text(line)
                                    .font(.custom("Satoshi-Regular", size: processed.fontSize))
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                                    .blur(radius: titleBlurRadius) // Breathing blur
                                    .opacity(titleLightOpacity) // Breathing opacity
                                    .blendMode(.plusLighter) // Additive blend for "light" effect
                                    .multilineTextAlignment(.center)
                            }
                        }
                    }
        }
    }
    
    // MARK: - Collection Name View
    private func collectionNameView(_ name: String) -> some View {
        let processed = TextProcessor.processText(
            text: name,
            initialFontSize: detailCalculatedFontSize,
            minFontSize: max(6, detailCalculatedFontSize * 0.5),
            maxWidth: availableTextWidth,
            maxLines: 1,
            preventEllipsis: false
        )
        
        if let line = processed.lines.first {
            return AnyView(Text(line)
                .font(.custom("Satoshi-Regular", size: processed.fontSize))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center))
        }
        return AnyView(Text("").font(.system(size: processed.fontSize)))
    }
    
    // MARK: - Token ID View
    private func tokenIdView(_ tokenId: String) -> some View {
        let tokenText = "Token ID: \(tokenId)"
        let processed = TextProcessor.processText(
            text: tokenText,
            initialFontSize: detailCalculatedFontSize,
            minFontSize: max(6, detailCalculatedFontSize * 0.5),
            maxWidth: availableTextWidth,
            maxLines: 1,
            preventEllipsis: false
        )
        
        if let line = processed.lines.first {
            return AnyView(Text(line)
                .font(.custom("Satoshi-Regular", size: processed.fontSize))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center))
        }
        return AnyView(Text("").font(.system(size: processed.fontSize)))
    }
    
    // MARK: - Craft Number Badge
    private func craftNumberBadge(_ craftNumber: Int) -> some View {
        VStack {
            HStack {
                Spacer()
                ZStack {
                    if isEpic {
                        // White Glow for Badge
                        Color.white
                            .blur(radius: 10)
                            .frame(width: 40, height: 40)
                            .opacity(0.8)
                            .scaleEffect(auraScale) // Pulse with the main aura
                    }
                        
                    PremiumCraftBadge(craftNumber: craftNumber, fontSize: craftCalculatedFontSize, rarityTier: card.rarityTier)
                        .overlay(
                            // Blinding Light Effect Overlay for Badge
                            Group {
                                if isEpic {
                                    RoundedRectangle(cornerRadius: craftCalculatedFontSize * 0.65)
                                        .fill(Color.white)
                                        .frame(width: craftCalculatedFontSize * 3.2, height: craftCalculatedFontSize * 2.2)
                                        .blur(radius: titleBlurRadius)
                                        .opacity(titleLightOpacity)
                                        .blendMode(.plusLighter)
                                        .scaleEffect(1.2) // Make glow slightly larger than badge
                                }
                            }
                        )
                }
                .offset(x: 12, y: -12) // Protrude right and top
            }
            Spacer()
        }
        .frame(width: cardWidth, height: cardHeight)
    }
    
    // MARK: - Circular Artist Overlay
    private var circularArtistOverlay: some View {
        let radius = max(15, min(30, cardWidth * 0.12))
        let fontSize = max(6, min(12, cardWidth * 0.04))
        let containerSize = max(30, min(60, cardWidth * 0.25))
        let artistText = "\(card.artistName.uppercased()) • "
        
        return CircularArtistText(
            text: artistText,
            radius: radius,
            fontSize: fontSize,
            duration: 18,
            direction: .normal
        )
        .frame(width: containerSize, height: containerSize)
        .position(
            x: cardWidth - 20,
            y: cardHeight - 20
        )
    }
    
    // MARK: - Premium Text Colors
    // For library cards, always use rarity-based colors (bronze/silver/gold)
    // regardless of premium craft status
    private var premiumTextGradient: LinearGradient {
        if isEpic {
            return LinearGradient(
                gradient: Gradient(colors: [.white, .white]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        
        let normalized = normalizeRarity(card.rarityTier)
        let badgeStyle: PremiumBadgeVisual?
        
        switch normalized {
        case "epic":
            badgeStyle = PremiumBadgeStyles.epic // Epic-specific purple/gold gradient
        case "rare":
            badgeStyle = PremiumBadgeStyles.style(for: 1) // craft1 = gold gradient
        case "uncommon":
            badgeStyle = PremiumBadgeStyles.style(for: 2) // craft2 = silver gradient
        case "common":
            badgeStyle = PremiumBadgeStyles.style(for: 3) // craft3 = bronze gradient
        default:
            badgeStyle = PremiumBadgeStyles.style(for: 3) // default to bronze
        }
        
        if let style = badgeStyle,
           let color1 = Color(hex: style.gradient[0]),
           let color2 = Color(hex: style.gradient[1]) {
            return LinearGradient(
                gradient: Gradient(colors: [color1, color2]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        
        // Fallback to solid color
        let rarityHex = RarityTextColors.titleColor(for: card.rarityTier)
        let fallbackColor = Color(hex: rarityHex) ?? .white
        return LinearGradient(
            gradient: Gradient(colors: [fallbackColor, fallbackColor]),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    private var premiumTextColor: Color {
        let rarityHex = RarityTextColors.titleColor(for: card.rarityTier)
        return Color(hex: rarityHex) ?? .white
    }
    
    private var premiumArtistColor: Color {
        if isEpic { return .white }
        let rarityHex = RarityTextColors.artistColor(for: card.rarityTier)
        return Color(hex: rarityHex) ?? .white.opacity(0.7)
    }
    
    // MARK: - Premium Text Shimmer
    private var premiumTextShimmer: some View {
        GeometryReader { geometry in
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .white.opacity(0), location: 0),
                    .init(color: .white.opacity(0.8), location: 0.5),
                    .init(color: .white.opacity(0), location: 1)
                ]),
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 60)
            .offset(x: shimmerOffset)
            .mask(
                Rectangle()
                    .frame(width: geometry.size.width, height: geometry.size.height)
            )
            .onAppear {
                withAnimation(
                    .linear(duration: 1.0)
                    .repeatForever(autoreverses: false)
                ) {
                    shimmerOffset = 200
                }
            }
        }
    }
    
    // MARK: - Title Auto-Scroll Animation
    private func startTitleScroll(totalWidth: CGFloat) {
        let rawOverflow = max(0, totalWidth - availableTextWidth)
        // Add some padding so the text doesn't just touch the edge
        let scrollDistance = rawOverflow + 4
        // Calculate duration based on speed (approx 30pt per second), min 3 seconds
        let animationDuration = max(3.0, Double(scrollDistance) / 30.0)
        
        guard scrollDistance > 0 else { return }
        
        // Store the animation duration
        titleScrollDuration = animationDuration
        
        // Mark that we've started scrolling to prevent multiple starts
        titleScrollAnimation = .easeInOut(duration: animationDuration)
        
        // Delay before starting scroll
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            // Scroll to the end (negative offset)
            withAnimation(.easeInOut(duration: animationDuration)) {
                titleScrollOffset = -scrollDistance
            }
            
            // Then scroll back to the start after a delay
            DispatchQueue.main.asyncAfter(deadline: .now() + animationDuration + 1.0) {
                withAnimation(.easeInOut(duration: animationDuration)) {
                    titleScrollOffset = 0
                }
                
                // Repeat the animation after a pause
                DispatchQueue.main.asyncAfter(deadline: .now() + animationDuration + 1.0) {
                    startTitleScroll(totalWidth: totalWidth)
                }
            }
        }
    }
    
    // MARK: - 3D Gesture
    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                let sensitivity: CGFloat = 0.4
                rotationY = savedRotationY + value.translation.width * sensitivity
                rotationX = savedRotationX - value.translation.height * sensitivity
            }
            .onEnded { _ in
                savedRotationX = rotationX
                savedRotationY = rotationY
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    rotationX = 0
                    rotationY = 0
                }
            }
    }
}

// MARK: - Preference Key for Text Width
struct TextWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - View Extension for Conditional Modifier
extension View {
    @ViewBuilder func `if`<Transform: View>(_ condition: Bool, transform: (Self) -> Transform) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }
}

// MARK: - Color Extension
extension Color {
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            return nil
        }
        
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Preview
#Preview {
    CardView(
        card: UserCard(
            id: 1,
            imageUrl: "https://example.com/image.jpg",
            trackName: "Sample Track with Very Long Title That Should Scroll",
            artistName: "Sample Artist",
            rarityTier: "epic",
            craftNumber: 1,
            paletteAlbumSpotifyId: nil as String?,
            albumArtPalettes: AlbumArtPalettes(backgroundColor: "#23243A", borderColor: "#7F6CFF"),
            droppedAt: nil as String?
        ),
        cardWidth: 150,
        cardHeight: 240,
        onPress: {},
        enable3DGestures: true
    )
    .padding()
    .background(Color.black)
}
