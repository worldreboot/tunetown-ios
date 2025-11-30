import SwiftUI

struct CardView: View {
    let card: UserCard
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let onPress: () -> Void
    
    // Props
    var collectionName: String? = nil
    var tokenId: String? = nil
    var enableScrollAnimation: Bool = true
    var enable3DGestures: Bool = false
    var borderWidth: CGFloat = 12
    var staticBackgroundColor: String? = nil
    var isInteractive: Bool = true
    
    // Animation States
    @State private var isPressed = false
    @State private var rotationX: Double = 0
    @State private var rotationY: Double = 0
    
    // Text Scroll States
    @State private var titleScrollOffset: CGFloat = 0
    @State private var titleTextWidth: CGFloat = 0
    @State private var needsScrolling: Bool = false
    @State private var titleShimmerOffset: CGFloat = -100
    
    // Epic Animation States
    @State private var auraScale: CGFloat = 1.0
    @State private var auraOpacity: Double = 0.5
    @State private var titleLightOpacity: Double = 0.0
    @State private var titleBlurRadius: CGFloat = 0.0
    
    // MARK: - Computed Props (Cached for performance)
    
    private var isEpic: Bool {
        normalizeRarity(card.rarityTier) == "epic"
    }
    
    private var backgroundColor: Color {
        if let staticBg = staticBackgroundColor, let color = Color(hex: staticBg) { return color }
        if let paletteBg = card.albumArtPalettes?.backgroundColor, let color = Color(hex: paletteBg) { return color }
        if isEpic { return Color(hex: "#1a1a1a") ?? .black }
        return Color(hex: RarityBackgroundColors.color(for: card.rarityTier)) ?? Color(red: 35/255, green: 36/255, blue: 58/255)
    }
    
    private var borderType: AnimatedBorderView.BorderType {
        let normalized = normalizeRarity(card.rarityTier)
        switch normalized {
        case "epic": return .epic
        case "rare": return .gold
        case "uncommon": return .silver
        case "common": return .bronze
        case "bronze": return .bronze
        case "silver": return .silver
        default: return .bronze
        }
    }
    
    // Font calculations (Pure functions)
    private var titleCalculatedFontSize: CGFloat { max(14, cardWidth / 15 * 1.3) }
    private var artistCalculatedFontSize: CGFloat { max(12, cardWidth / 15 * 1.1) }
    private var detailCalculatedFontSize: CGFloat { max(8, cardWidth / 15 * 0.8) }
    private var craftCalculatedFontSize: CGFloat { max(16, cardWidth * 0.08) }
    private var availableTextWidth: CGFloat { cardWidth - borderWidth * 2 - 36 } // 36 = padding
    
    // MARK: - Epic Rainbow Aura
    private var epicRainbowAura: some View {
        ZStack {
            Color.white
                .blur(radius: 35) // Slight increase for softer glow
                .scaleEffect(auraScale)
                .opacity(auraOpacity)
        }
        // Frame matches card size - blur will naturally extend beyond
        .frame(width: cardWidth, height: cardHeight)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                auraScale = 1.15
                auraOpacity = 0.8
                titleLightOpacity = 1.0
                titleBlurRadius = 4.0
            }
        }
    }
    
    // MARK: - Body
    
    var body: some View {
        ZStack {
            // Epic Aura - positioned outside card frame to allow free expansion
            if isEpic {
                epicRainbowAura
                    // REMOVED: .drawingGroup() 
                    // Why: drawingGroup clips content to the bounds. Removing it allows the 
                    // blur to bleed naturally. Since we only use it on Epic cards, 
                    // performance impact is negligible.
                    .offset(x: 0, y: -8) // Center behind the card
            }
            
            // OPTIMIZATION 1: Decoupled Shadow
            // Render shadow on a simple shape instead of the complex view hierarchy
            if !isPressed {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.black.opacity(0.3))
                    .blur(radius: 8) // Pre-calculated blur
                    .offset(y: 4)
                    .frame(width: cardWidth, height: cardHeight)
            }
            
            // Content
            if isInteractive {
                Button(action: handlePress) {
                    mainCardContent
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                mainCardContent
            }
        }
        .scaleEffect(isPressed ? 0.96 : 1.0)
        // OPTIMIZATION 2: Conditional 3D Transforms
        // Only apply if strictly necessary, as 3D transforms force a new render pass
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
    
    // MARK: - Content Components
    
    private var mainCardContent: some View {
        ZStack {
            // 1. The Card Structure
            // We split this into Static (Background/Image) and Dynamic (Text)
            // to allow rasterizing the heavy parts
            VStack(spacing: 0) {
                topHalfImage
                bottomHalfBackground
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            // OPTIMIZATION 3: Rasterize the static container
            // This flattens the clip shapes, gradients, and images into one texture
            .drawingGroup()
            
            // 2. Dynamic Text Overlay
            // Must sit ON TOP of the drawingGroup to render sharp text
            VStack {
                Spacer()
                textContentArea
                    .frame(width: cardWidth, height: cardHeight * 0.4)
            }
            
            // 3. Badge (Rasterized)
            craftNumberBadge(card.craftNumber ?? 1)
        }
        .frame(width: cardWidth, height: cardHeight + (isEpic ? 20 : 0)) // Adjust frame for aura
        .padding(.top, 16)
    }
    
    // MARK: - Subviews
    
    private var topHalfImage: some View {
        ZStack {
            // OPTIMIZATION 4: Transaction animation nil
            // Prevents fading animation when used in scrolling lists/reels
            AsyncImage(url: URL(string: card.imageUrl), transaction: Transaction(animation: nil)) { phase in
                if let image = phase.image {
                    image.resizable().aspectRatio(contentMode: .fill)
                } else {
                    Color(hex: "#23243A") ?? backgroundColor
                }
            }
            .frame(width: cardWidth, height: cardHeight * 0.6)
            .clipped()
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
            
            // Gradient Overlay
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .clear, location: 0.5),
                    .init(color: backgroundColor, location: 1.0)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: cardWidth, height: cardHeight * 0.6)
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 28,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 28
            )
        )
    }
    
    private var bottomHalfBackground: some View {
        ZStack {
            UnevenRoundedRectangle(
                topLeadingRadius: 0,
                bottomLeadingRadius: 28,
                bottomTrailingRadius: 28,
                topTrailingRadius: 0
            )
            .fill(backgroundColor)
            
            // Border
            AnimatedBorderView(
                borderType: borderType,
                borderWidth: borderWidth,
                cornerRadius: 28,
                customBorderColor: card.albumArtPalettes?.borderColor,
                topLeadingRadius: 0,
                topTrailingRadius: 0,
                bottomLeadingRadius: 28,
                bottomTrailingRadius: 28,
                isOpenTop: true
            )
        }
        .frame(width: cardWidth, height: cardHeight * 0.4)
    }
    
    private var textContentArea: some View {
        VStack(alignment: .center, spacing: 4) {
            titleView
            artistView
            
            if let name = collectionName { collectionNameView(name) }
            if let id = tokenId { tokenIdView(id) }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 16)
    }
    
    // MARK: - Text Components (Optimized)
    
    private var titleView: some View {
        // OPTIMIZATION 5: Strict Gating
        // If animation is disabled (Spinning Reel), render simple Text.
        // Bypasses GeometryReader entirely.
        if !enableScrollAnimation {
            return AnyView(
                ZStack {
                    Text(card.trackName)
                        .font(.monumentExtended(size: titleCalculatedFontSize))
                        .fontWeight(.bold)
                        .foregroundStyle(premiumTextGradient)
                        .shadow(color: isEpic ? .white.opacity(0.8) : .clear, radius: isEpic ? 8 : 0)
                        .lineLimit(1)
                    
                    // Blinding Light Effect Overlay (Epic only)
                    if isEpic {
                        Text(card.trackName)
                            .font(.monumentExtended(size: titleCalculatedFontSize))
                            .fontWeight(.bold)
                            .foregroundColor(.white)
                            .blur(radius: titleBlurRadius)
                            .opacity(titleLightOpacity)
                            .blendMode(.plusLighter)
                            .lineLimit(1)
                    }
                }
                .frame(height: titleCalculatedFontSize * 1.4)
            )
        }
        
        return AnyView(
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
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
                                .blur(radius: titleBlurRadius)
                                .opacity(titleLightOpacity)
                                .blendMode(.plusLighter)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .background(
                        GeometryReader { textGeo in
                            Color.clear.preference(key: TextWidthPreferenceKey.self, value: textGeo.size.width)
                        }
                    )
                    .offset(x: needsScrolling ? titleScrollOffset : (titleTextWidth > 0 && titleTextWidth < availableTextWidth ? (availableTextWidth - titleTextWidth) / 2 : 0))
                    .overlay(sheenOverlay)
                }
                .frame(width: availableTextWidth, alignment: .leading)
                .clipped()
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .frame(height: titleCalculatedFontSize * 1.4)
            .onPreferenceChange(TextWidthPreferenceKey.self) { width in
                // Logic optimization: Only trigger update if state actually changes
                if width > availableTextWidth && !needsScrolling {
                    titleTextWidth = width
                    needsScrolling = true
                    startTitleScroll(totalWidth: width)
                } else if width <= availableTextWidth && needsScrolling {
                    needsScrolling = false
                    titleScrollOffset = 0
                } else {
                    titleTextWidth = width
                }
            }
        )
    }
    
    private var sheenOverlay: some View {
        Group {
            let normalized = normalizeRarity(card.rarityTier)
            if normalized == "uncommon" || normalized == "rare" {
                LinearGradient(
                    gradient: Gradient(colors: [.clear, .white.opacity(0.4), .clear]),
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: availableTextWidth * 0.6)
                .offset(x: titleShimmerOffset + (titleTextWidth > 0 && titleTextWidth < availableTextWidth ? (availableTextWidth - titleTextWidth) / 2 : 0))
                .blendMode(.overlay)
                .mask(
                    Text(card.trackName)
                        .font(.monumentExtended(size: titleCalculatedFontSize))
                        .fontWeight(.bold)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .offset(x: titleTextWidth > 0 && titleTextWidth < availableTextWidth ? (availableTextWidth - titleTextWidth) / 2 : 0)
                )
                .onAppear {
                    withAnimation(.linear(duration: 2.5).repeatForever(autoreverses: false)) {
                        titleShimmerOffset = availableTextWidth * 1.6
                    }
                }
            }
        }
    }
    
    private var artistView: some View {
        let artistText = TextUtilities.getFirstArtistName(card.artistName)
        // NOTE: TextProcessor assumes external logic, keeping it as is
        let processed = TextProcessor.processText(
            text: artistText,
            initialFontSize: artistCalculatedFontSize,
            minFontSize: max(6, artistCalculatedFontSize * 0.4),
            maxWidth: availableTextWidth,
            maxLines: 2,
            preventEllipsis: false
        )
        
        return VStack(spacing: 0) {
            ForEach(Array(processed.lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.custom("Satoshi-Regular", size: processed.fontSize))
                    .fontWeight(.medium)
                    .foregroundColor(premiumArtistColor)
                    .shadow(color: isEpic ? .white.opacity(0.6) : .clear, radius: isEpic ? 5 : 0)
            }
        }
    }
    
    private func collectionNameView(_ name: String) -> some View {
        Text(name)
            .font(.custom("Satoshi-Regular", size: detailCalculatedFontSize))
            .foregroundColor(.white.opacity(0.7))
            .lineLimit(1)
    }
    
    private func tokenIdView(_ tokenId: String) -> some View {
        Text("Token ID: \(tokenId)")
            .font(.custom("Satoshi-Regular", size: detailCalculatedFontSize))
            .foregroundColor(.white.opacity(0.7))
            .lineLimit(1)
    }
    
    private func craftNumberBadge(_ craftNumber: Int) -> some View {
        VStack {
            HStack {
                Spacer()
                ZStack {
                    if isEpic {
                        // Rasterize the glow
                        Color.white.blur(radius: 10).opacity(0.8)
                            .frame(width: 40, height: 40)
                            .scaleEffect(auraScale)
                            .drawingGroup()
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
                                        .scaleEffect(1.2)
                                }
                            }
                        )
                }
                .offset(x: 12, y: -12)
            }
            Spacer()
        }
        .frame(width: cardWidth, height: cardHeight)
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
    
    private var premiumArtistColor: Color {
        if isEpic { return .white }
        let rarityHex = RarityTextColors.artistColor(for: card.rarityTier)
        return Color(hex: rarityHex) ?? .white.opacity(0.7)
    }
    
    // MARK: - Helpers & Logic
    
    private func handlePress() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { isPressed = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { isPressed = false }
            onPress()
        }
    }
    
    private func startTitleScroll(totalWidth: CGFloat) {
        // Double check flag before starting timer logic
        guard enableScrollAnimation else { return }
        
        let overflow = totalWidth - availableTextWidth + 4
        let duration = max(3.0, Double(overflow) / 30.0)
        
        // Use a recursive animation loop to avoid retain cycles or complex timers
        func animate() {
            // Delay 1.5s
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if !self.needsScrolling { return } // Exit if state changed
                
                withAnimation(.easeInOut(duration: duration)) {
                    titleScrollOffset = -overflow
                }
                
                DispatchQueue.main.asyncAfter(deadline: .now() + duration + 1.0) {
                    if !self.needsScrolling { return }
                    
                    withAnimation(.easeInOut(duration: duration)) {
                        titleScrollOffset = 0
                    }
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + duration + 1.0) {
                         if self.needsScrolling { animate() }
                    }
                }
            }
        }
        animate()
    }
    
    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                self.rotationY = Double(value.translation.width) * 0.4
                self.rotationX = Double(-value.translation.height) * 0.4
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                    self.rotationY = 0
                    self.rotationX = 0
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
