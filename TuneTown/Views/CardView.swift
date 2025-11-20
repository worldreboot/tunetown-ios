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
    var borderWidth: CGFloat = 8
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
    
    // Layout constants
    private let imageTopPadding: CGFloat = 0
    private let textBlockPaddingFromImage: CGFloat = 8
    private let textHorizontalPadding: CGFloat = 18
    private let collectionInfoPaddingFromText: CGFloat = 8
    private let bottomPadding: CGFloat = 16
    private let craftNumberRightPadding: CGFloat = 16
    
    // Helper computed properties
    private var borderType: AnimatedBorderView.BorderType {
        let normalized = normalizeRarity(card.rarityTier)
        switch normalized {
        case "epic": return .epic
        case "rare", "silver": return .silver
        case "bronze": return .bronze
        default: return .gold
        }
    }
    
    private var backgroundColor: Color {
        if let staticBg = staticBackgroundColor,
           let color = Color(hex: staticBg) {
            return color
        }
        if let paletteBg = card.albumArtPalettes?.backgroundColor,
           let color = Color(hex: paletteBg) {
            return color
        }
        // Rarity-based fallback
        let bgHex = RarityBackgroundColors.color(for: card.rarityTier)
        return Color(hex: bgHex) ?? Color(red: 35/255, green: 36/255, blue: 58/255)
    }
    
    private var borderColor: Color {
        if let paletteBorder = card.albumArtPalettes?.borderColor,
           let color = Color(hex: paletteBorder) {
            return color
        }
        // Rarity-based fallback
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
        max(8, cardWidth / 20)
    }
    
    private var titleCalculatedFontSize: CGFloat {
        max(10, baseFontSize * 1.1)
    }
    
    private var artistCalculatedFontSize: CGFloat {
        max(9, baseFontSize * 0.9)
    }
    
    private var detailCalculatedFontSize: CGFloat {
        max(8, baseFontSize * 0.8)
    }
    
    private var craftCalculatedFontSize: CGFloat {
        max(12, cardWidth * 0.06)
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
                // Background
                RoundedRectangle(cornerRadius: 16)
                    .fill(backgroundColor)
                    .frame(width: cardWidth, height: cardHeight)
                    .overlay(
                        // Animated border (uses backend border color if available)
                        AnimatedBorderView(
                            borderType: borderType,
                            borderWidth: borderWidth,
                            cornerRadius: 16,
                            customBorderColor: card.albumArtPalettes?.borderColor
                        )
                    )
                    .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
                
                VStack(spacing: 0) {
                    // Album Art
                    ZStack {
                        AsyncImage(url: URL(string: card.imageUrl)) { phase in
                            switch phase {
                            case .empty:
                                ProgressView()
                                    .frame(width: cardWidth - borderWidth, height: cardWidth - borderWidth)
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
                        .frame(width: cardWidth - borderWidth, height: cardWidth - borderWidth)
                        .clipShape(
                            UnevenRoundedRectangle(
                                topLeadingRadius: 16,
                                bottomLeadingRadius: 12,
                                bottomTrailingRadius: 12,
                                topTrailingRadius: 16
                            )
                        )
                        
                        // Gradient overlay (fade from transparent to background)
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color.clear,
                                backgroundColor.opacity(0.7),
                                backgroundColor
                            ]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .clipShape(
                            UnevenRoundedRectangle(
                                topLeadingRadius: 16,
                                bottomLeadingRadius: 12,
                                bottomTrailingRadius: 12,
                                topTrailingRadius: 16
                            )
                        )
                    }
                    .padding(.top, imageTopPadding + borderWidth / 2)
                    
                    Spacer()
                    
                    // Text Content Area
                    VStack(spacing: 4) {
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
                    .padding(.horizontal, textHorizontalPadding)
                    .padding(.bottom, bottomPadding)
                }
                
                // Craft Number Badge (Top Right, protruding)
                if let craftNumber = card.craftNumber {
                    craftNumberBadge(craftNumber)
                }
                
                // Circular Artist Text Overlay (Bottom Right)
                circularArtistOverlay
            }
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
        Group {
            let titleText = card.trackName
            let shouldScroll = TextUtilities.shouldTitleScroll(titleText) && enableScrollAnimation
            
            if shouldScroll {
                // Scrolling title - Use GeometryReader for measurement
                GeometryReader { geometry in
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(titleText)
                            .font(.custom("MonumentExtended-Regular", size: titleCalculatedFontSize))
                            .fontWeight(.bold)
                            .foregroundColor(premiumTextColor)
                            .background(
                                GeometryReader { textGeometry in
                                    Color.clear.preference(
                                        key: TextWidthPreferenceKey.self,
                                        value: textGeometry.size.width
                                    )
                                }
                            )
                    }
                    .scrollDisabled(true)
                    .offset(x: titleScrollOffset)
                    .clipped()
                    .frame(height: titleCalculatedFontSize * 1.4)
                    .onPreferenceChange(TextWidthPreferenceKey.self) { width in
                        if width > availableTextWidth && titleScrollAnimation == nil {
                            startTitleScroll(totalWidth: width)
                        }
                    }
                }
                .frame(height: titleCalculatedFontSize * 1.4)
            } else {
                // Multi-line title
                let processed = TextProcessor.processText(
                    text: titleText,
                    initialFontSize: titleCalculatedFontSize,
                    minFontSize: max(6, titleCalculatedFontSize * 0.4),
                    maxWidth: availableTextWidth,
                    maxLines: 3,
                    preventEllipsis: false
                )
                
                VStack(alignment: .center, spacing: 0) {
                    ForEach(Array(processed.lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.custom("MonumentExtended-Regular", size: processed.fontSize))
                            .fontWeight(.bold)
                            .foregroundColor(premiumTextColor)
                            .multilineTextAlignment(.center)
                            .overlay(
                                // Premium text shimmer
                                isPremiumCraft ? AnyView(premiumTextShimmer) : AnyView(Color.clear)
                            )
                    }
                }
            }
        }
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
                        Text(line)
                            .font(.custom("Satoshi-Regular", size: processed.fontSize))
                            .fontWeight(.medium)
                            .foregroundColor(premiumArtistColor)
                            .multilineTextAlignment(.center)
                            .overlay(
                                // Premium text shimmer
                                isPremiumCraft ? AnyView(premiumTextShimmer) : AnyView(Color.clear)
                            )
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
            return Text(line)
                .font(.custom("Satoshi-Regular", size: processed.fontSize))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        return Text("").font(.system(size: processed.fontSize))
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
            return Text(line)
                .font(.custom("Satoshi-Regular", size: processed.fontSize))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        return Text("").font(.system(size: processed.fontSize))
    }
    
    // MARK: - Craft Number Badge
    private func craftNumberBadge(_ craftNumber: Int) -> some View {
        PremiumCraftBadge(craftNumber: craftNumber, fontSize: craftCalculatedFontSize)
            .position(
                x: cardWidth + 8, // Protrude right by 8px
                y: craftCalculatedFontSize * 1.9 / 2 - 8 // Protrude top by 8px
            )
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
    private var premiumTextColor: Color {
        if let style = premiumBadgeStyle,
           let gradientStart = Color(hex: style.gradient[0]) {
            return gradientStart
        }
        return .white
    }
    
    private var premiumArtistColor: Color {
        if let style = premiumBadgeStyle,
           let gradientEnd = Color(hex: style.gradient[1]) {
            return gradientEnd
        }
        return .white.opacity(0.7)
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
        let safeScrollDistance = rawOverflow * 0.9
        let animationDuration = max(3.0, Double(safeScrollDistance) * 0.03)
        
        guard safeScrollDistance > 0 else { return }
        
        titleScrollAnimation = .linear(duration: animationDuration)
            .delay(1.0)
            .repeatForever(autoreverses: true)
        
        withAnimation(titleScrollAnimation) {
            titleScrollOffset = safeScrollDistance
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
        value = nextValue()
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
            paletteAlbumSpotifyId: nil,
            albumArtPalettes: AlbumArtPalettes(backgroundColor: "#23243A", borderColor: "#7F6CFF"),
            droppedAt: nil
        ),
        cardWidth: 150,
        cardHeight: 240,
        onPress: {},
        enable3DGestures: true
    )
    .padding()
    .background(Color.black)
}
