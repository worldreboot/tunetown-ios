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
    // When true, suspends all per-frame work (border shimmer, sheen, aura,
    // title scroll) so cards covered by another screen stop burning CPU.
    var animationsPaused: Bool = false
    // False fades out the wide white glow behind a top-rarity card. For cards that sit behind
    // others (a fan), where the glow would spill onto the cards around it.
    var showsAura: Bool = true
    // True adds the tilt light and foil over a large card's face. Off everywhere except the
    // Card Effects test screen.
    var showsGloss: Bool = false
    // False hides the "#n" badge, for cards that don't have a craft number yet.
    var showsCraftBadge: Bool = true
    // True slides a long title back and forth for as long as the card is on screen, instead of
    // once when nothing is scrolling. For the few cards of the sign-in carousel.
    var repeatsTitleSlide: Bool = false
    // OPTIMIZATION 1: Cache processed artist text to avoid recalculating 60 times per second
    private let processedArtistText: ProcessedText

    // Animation States
    @State private var isPressed = false
    @State private var rotationX: Double = 0
    @State private var rotationY: Double = 0

    // Text Scroll States
    @State private var titleScrollOffset: CGFloat = 0
    @State private var titleTextWidth: CGFloat = 0
    @State private var needsScrolling: Bool = false
    @State private var idleTitleSliding = false

    // Epic Animation States
    @State private var auraScale: CGFloat = 1.0
    @State private var auraOpacity: Double = 0.5
    @State private var titleLightOpacity: Double = 0.0
    @State private var titleBlurRadius: CGFloat = 0.0

    // MARK: - Computed Props (Cached for performance)

    private var isEpic: Bool {
        normalizeRarity(card.rarityTier) == "epic"
    }

    // NEW: Helper for Rare check
    private var isRare: Bool {
        normalizeRarity(card.rarityTier) == "rare"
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

    // NEW HELPER: Ensures Offset is Identical for Text and Mask
    private var currentTitleOffset: CGFloat {
        if needsScrolling {
            return titleScrollOffset
        }
        if titleTextWidth > 0 && titleTextWidth < availableTextWidth {
            return (availableTextWidth - titleTextWidth) / 2
        }
        return 0
    }

    // MARK: - Initializer

    init(
        card: UserCard,
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        onPress: @escaping () -> Void,
        collectionName: String? = nil,
        tokenId: String? = nil,
        enableScrollAnimation: Bool = true,
        enable3DGestures: Bool = false,
        borderWidth: CGFloat = 12,
        staticBackgroundColor: String? = nil,
        isInteractive: Bool = true,
        animationsPaused: Bool = false,
        showsCraftBadge: Bool = true,
        showsAura: Bool = true,
        showsGloss: Bool = false,
        repeatsTitleSlide: Bool = false
    ) {
        self.repeatsTitleSlide = repeatsTitleSlide
        self.showsAura = showsAura
        self.showsGloss = showsGloss
        self.card = card
        self.cardWidth = cardWidth
        self.cardHeight = cardHeight
        self.onPress = onPress
        self.collectionName = collectionName
        self.tokenId = tokenId
        self.enableScrollAnimation = enableScrollAnimation
        self.enable3DGestures = enable3DGestures
        self.borderWidth = borderWidth
        self.staticBackgroundColor = staticBackgroundColor
        self.isInteractive = isInteractive
        self.animationsPaused = animationsPaused
        self.showsCraftBadge = showsCraftBadge
        // OPTIMIZATION 1: Calculate processed artist text once during initialization
        // This prevents expensive text processing from running 60 times per second during animations
        let artistSize = max(12, cardWidth / 15 * 1.1)
        let availWidth = cardWidth - borderWidth * 2 - 36

        self.processedArtistText = TextProcessor.processText(
            text: TextUtilities.getFirstArtistName(card.artistName),
            initialFontSize: artistSize,
            minFontSize: max(6, artistSize * 0.4),
            maxWidth: availWidth,
            maxLines: 2,
            preventEllipsis: false
        )
    }

    // Font calculations (Pure functions)
    private var titleCalculatedFontSize: CGFloat { max(14, cardWidth / 15 * 1.3) }
    private var artistCalculatedFontSize: CGFloat { max(12, cardWidth / 15 * 1.1) }
    private var detailCalculatedFontSize: CGFloat { max(8, cardWidth / 15 * 0.8) }
    private var craftCalculatedFontSize: CGFloat { max(16, cardWidth * 0.08) }
    private var availableTextWidth: CGFloat { cardWidth - borderWidth * 2 - 36 } // 36 = padding

    // MARK: - Epic Rainbow Aura
    private var epicRainbowAura: some View {
        // Pre-rendered glow (a white card-sized blur, radius 35) instead of a live .blur, which
        // was re-rendered every frame while it pulsed or scrolled.
        SoftGlowShape(size: CGSize(width: cardWidth, height: cardHeight), blurRadius: 35, color: .white)
            .scaleEffect(auraScale)
            .opacity(auraOpacity)
        .onAppear {
            if runsLoopingEffects {
                startEpicAnimations()
            } else {
                showStaticEpicGlow()
            }
        }
        .onChange(of: animationsPaused) { _ in
            if runsLoopingEffects {
                startEpicAnimations()
            } else {
                stopEpicAnimations()
                showStaticEpicGlow()
            }
        }
    }

    /// Looping effects (the epic pulse, the metallic title sheen) only run on large cards such as
    /// card details and the reveal. In grids, many cards on screen each animating every frame kept
    /// the main thread busy (about 50% CPU on an idle Library screen on an iPhone 8 Plus) and
    /// dropped frames while scrolling. Grid cards show the effects at a fixed, mid-level look.
    private var runsLoopingEffects: Bool {
        !animationsPaused && cardWidth >= 230
    }

    /// The epic glow at a fixed level between the pulse's low and high points.
    private func showStaticEpicGlow() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            auraScale = 1.07
            auraOpacity = 0.65
            titleLightOpacity = 0.5
            titleBlurRadius = 2.0
        }
    }
    
    private func startEpicAnimations() {
        withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
            auraScale = 1.15
            auraOpacity = 0.8
            titleLightOpacity = 1.0
            titleBlurRadius = 4.0
        }
    }
    
    // Overwriting the repeatForever animation with a short one cancels it
    private func stopEpicAnimations() {
        withAnimation(.linear(duration: 0.1)) {
            auraScale = 1.0
            auraOpacity = 0.5
            titleLightOpacity = 0.0
            titleBlurRadius = 0.0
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
                    .opacity(showsAura ? 1 : 0)
                    .animation(.easeInOut(duration: 0.35), value: showsAura)
            }

            // OPTIMIZATION 2: Shadow with opacity instead of conditional view
            // Using opacity is more performant than adding/removing views from the hierarchy
            // Pre-rendered once per card size instead of a live .blur(radius: 8) on every card.
            SoftGlowShape(
                size: CGSize(width: cardWidth, height: cardHeight),
                cornerRadius: 28,
                blurRadius: 8,
                color: UIColor.black.withAlphaComponent(0.3)
            )
                .offset(y: 4)
                .opacity(isPressed ? 0 : 1)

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
        // Live Meta's Viral aura and Viral/Legacy badges (only where a screen provides a
        // LiveStatusStore). The card face sits 8pt below this ZStack's centre (16pt top padding).
        .liveMetaAura(
            trackId: card.spotifyTrackId,
            cardSize: CGSize(width: cardWidth, height: cardHeight),
            centerOffsetY: 8,
            paused: animationsPaused
        )
        .scaleEffect(isPressed ? 0.96 : 1.0)
        // 3D transforms force a separate render pass, so they're only applied on cards that can
        // actually tilt (enable3DGestures); the angles are always 0 otherwise.
        .if(enable3DGestures) { view in
            view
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
                .gesture(dragGesture)
        }
    }

    // MARK: - Content Components

    private var mainCardContent: some View {
        nativeCardContent
            // Grid cards are still, so draw each one into a single offscreen image instead of
            // compositing dozens of layers (blurs, masks, gradients, clips) per card. Measured on an
            // iPhone 8 Plus this roughly halved the stutter of cards scrolling into view. The padding
            // keeps the badge, which hangs past the card's corner, from being clipped. Animated cards
            // aren't flattened: they would re-render the whole image every frame.
            .if(!runsLoopingEffects) { view in
                view
                    .padding(16)
                    .drawingGroup()
                    .padding(-16)
            }
            .overlayPreferenceValue(SlidingTitleBoundsKey.self) { bounds in
                slidingTitleOverlay(bounds)
            }
    }

    private var nativeCardContent: some View {
        ZStack {
            // 1. The Card Structure
            // FIX: AsyncImage removed from drawingGroup to prevent blank rendering
            VStack(spacing: 0) {
                topHalfImage

                // FIX: Apply drawingGroup ONLY to the complex vector background
                bottomHalfBackground
                    .drawingGroup()
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

            // 1b. Light that moves with the phone's tilt, and foil on the metallic rarities.
            // Large cards only: grid cards are drawn once and stay still.
            if cardWidth >= 230, showsGloss {
                CardFoilOverlay(
                    rarity: normalizeRarity(card.rarityTier),
                    size: CGSize(width: cardWidth, height: cardHeight),
                    cornerRadius: 28,
                    isActive: runsLoopingEffects
                )
            }

            // 2. Dynamic Text Overlay
            // Must sit ON TOP of the drawingGroup to render sharp text
            VStack {
                Spacer()
                textContentArea
                    .frame(width: cardWidth, height: cardHeight * 0.4)
            }

            // 3. Badge (Rasterized)
            if showsCraftBadge {
                craftNumberBadge(card.craftNumber ?? 1)
            }

            // 4. Pressings: variant ribbon and First Pressing stamp, when the card has them.
            if let stamps = card.stamps {
                CardStampOverlay(stamps: stamps, cardWidth: cardWidth, cardHeight: cardHeight)
            }
        }
        .frame(width: cardWidth, height: cardHeight + (isEpic ? 20 : 0)) // Adjust frame for aura
        .padding(.top, 16)
    }


    private var topHalfImage: some View {
        ZStack {
            // OPTIMIZATION 4: Transaction animation nil
            // Prevents fading animation when used in scrolling lists/reels
            CachedAsyncImage(url: URL(string: card.imageUrl), transaction: Transaction(animation: nil)) { phase in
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

            // Print texture on the cover: film grain and a fine halftone dot screen.
            CoverPrintTexture()
                .frame(width: cardWidth, height: cardHeight * 0.6)
                .clipped()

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
                isOpenTop: true,
                // The shimmer redraws the border's Canvas every frame (TimelineView at 60 Hz),
                // inside a drawingGroup. On grid cards that meant every visible card redrawing on
                // the main thread each frame: 35-50% CPU on idle card screens and dropped frames
                // while scrolling. Grid cards draw it once; large cards keep the shimmer.
                isPaused: !runsLoopingEffects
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

    private var titleTextContent: some View {
        ZStack {
            // 1. Base Text
            Text(card.trackName)
                .font(.monumentExtended(size: titleCalculatedFontSize))
                .fontWeight(.bold)
                .foregroundStyle(premiumTextGradient)
                .shadow(color: isEpic ? .white.opacity(0.8) : .clear, radius: isEpic ? 8 : 0)
                .lineLimit(1)

            // 2. NEW: Rare "Soft Gold Bloom"
            // Less dramatic than Epic, static (no pulsing), softer blend mode
            if isRare {
                Text(card.trackName)
                    .font(.monumentExtended(size: titleCalculatedFontSize))
                    .fontWeight(.bold)
                    // Reuse the gold gradient for the glow color
                    .foregroundStyle(premiumTextGradient)
                    .blur(radius: 5.0) // More spread for a more apparent glow
                    .opacity(0.75)     // More visible while still being elegant
                    .blendMode(.screen) // Adds luminosity without "burning" white
                    .lineLimit(1)
            }

            // 3. Epic "Blinding Light"
            if isEpic {
                Text(card.trackName)
                    .font(.monumentExtended(size: titleCalculatedFontSize))
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .blur(radius: titleBlurRadius) // Animated
                    .opacity(titleLightOpacity)    // Animated
                    .blendMode(.plusLighter)       // Intense brightness
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private var titleView: some View {
        if !enableScrollAnimation {
            ZStack(alignment: .leading) {
                titleTextContent
                    .offset(x: currentTitleOffset) // Use helper
                // The sheen only shows while it sweeps. On grid cards it sat off-screen but still
                // rendered a mask built from a second copy of every title layer, blur included:
                // the biggest single cost of a card scrolling into view.
                if runsLoopingEffects {
                    sheenOverlay
                }
            }
            .frame(height: titleCalculatedFontSize * 1.4)
        } else if !runsLoopingEffects {
            idleSlideTitle
        } else {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // LAYER 1: The Scrolling Text
                    titleTextContent
                        .fixedSize(horizontal: true, vertical: false)
                        .background(
                            GeometryReader { textGeo in
                                Color.clear.preference(key: TextWidthPreferenceKey.self, value: textGeo.size.width)
                            }
                        )
                        .offset(x: currentTitleOffset) // Use helper

                    // LAYER 2: The Sheen Overlay
                    sheenOverlay
                }
                .frame(width: availableTextWidth, alignment: .leading)
                // FIX PART 1: Remove .clipped() from here
                // .clipped() was previously causing the artifact here
                .frame(maxWidth: .infinity, alignment: .center)
            }
            // FIX PART 2: Add breathing room inside the container
            .padding(.vertical, 5)
            // FIX PART 3: Make the frame taller to accommodate the glow
            // We add 10px total (5 top + 5 bottom) to catch the blur bleed
            .frame(height: titleCalculatedFontSize * 1.4 + 10)
            // FIX PART 4: Clip at the LARGER size
            .clipped()
            // FIX PART 5: Use negative padding to restore the original layout height
            // This pulls the Artist Name back up to its correct position
            .padding(.vertical, -5)
            .onPreferenceChange(TextWidthPreferenceKey.self) { width in
                if width > availableTextWidth {
                    titleTextWidth = width
                    needsScrolling = true
                } else {
                    titleTextWidth = width
                    needsScrolling = false
                }
            }
            // FIX: Using .task ensures the loop dies when View disappears, needsScrolling
            // becomes false, or animations are paused
            .task(id: needsScrolling && !animationsPaused) {
                if needsScrolling && !animationsPaused {
                    await runScrollAnimation(totalWidth: titleTextWidth)
                } else {
                    titleScrollOffset = 0
                }
            }
        }
    }

    // MARK: - Grid card title

    /// Width the title gets inside a card (textContentArea pads 18 pt on each side).
    private var gridTitleWidth: CGFloat { cardWidth - 36 }

    /// Grid cards show long titles cut off with "…". Once nothing has scrolled for a second, the
    /// title slides once to show the full name and back (a couple of cards at a time).
    /// An endless marquee on every grid card, where almost every title overflows, kept the main
    /// thread busy re-rendering titles and their glow every frame.
    private var idleSlideTitle: some View {
        titleTextContent
            .frame(width: gridTitleWidth)
            // While sliding, this copy (inside the flattened card) is hidden and the moving title
            // is drawn on top of the card by slidingTitleOverlay, so the card's image isn't
            // redrawn every frame of the slide.
            .opacity(idleTitleSliding ? 0 : 1)
            .frame(height: titleCalculatedFontSize * 1.4)
            .anchorPreference(key: SlidingTitleBoundsKey.self, value: .bounds) { bounds in
                idleTitleSliding ? bounds : nil
            }
            .background(
            // Measures the full title once (hidden, plain text in the same font).
            Text(card.trackName)
                .font(.monumentExtended(size: titleCalculatedFontSize))
                .fontWeight(.bold)
                .lineLimit(1)
                .fixedSize()
                .hidden()
                .background(
                    GeometryReader { textGeo in
                        Color.clear.preference(key: TextWidthPreferenceKey.self, value: textGeo.size.width)
                    }
                )
        )
        .onPreferenceChange(TextWidthPreferenceKey.self) { width in
            titleTextWidth = width
            needsScrolling = width > gridTitleWidth
        }
        .task(id: needsScrolling && !animationsPaused) {
            guard needsScrolling && !animationsPaused else { return }
            if repeatsTitleSlide {
                await runRepeatingTitleSlide(totalWidth: titleTextWidth)
            } else {
                await runIdleTitleSlide(totalWidth: titleTextWidth)
            }
        }
    }

    /// The sliding title, drawn over the card at the hidden title's position.
    @ViewBuilder
    private func slidingTitleOverlay(_ bounds: Anchor<CGRect>?) -> some View {
        if let bounds {
            GeometryReader { proxy in
                let rect = proxy[bounds]
                titleTextContent
                    .fixedSize(horizontal: true, vertical: false)
                    .offset(x: titleScrollOffset)
                    .frame(width: rect.width, alignment: .leading)
                    // Room above and below for the glow, then clip, then restore the height.
                    .padding(.vertical, 5)
                    .frame(height: rect.height + 10)
                    .clipped()
                    .padding(.vertical, -5)
                    .position(x: rect.midX, y: rect.midY)
            }
            .allowsHitTesting(false)
        }
    }

    @MainActor
    private func runIdleTitleSlide(totalWidth: CGFloat) async {
        let slides = TitleSlideCoordinator.shared
        guard await slides.beginSlide(afterStillFor: 1.0) else { return }
        defer { slides.endSlide() }

        let overflow = totalWidth - gridTitleWidth + 4
        let duration = max(2.0, Double(overflow) / 30.0)

        // Swap in the full-width title first, so the slide animates from its starting position.
        idleTitleSliding = true
        try? await Task.sleep(for: .milliseconds(50))

        withAnimation(.easeInOut(duration: duration)) { titleScrollOffset = -overflow }
        guard await slides.sleepWhileStill(duration + 1.0) else { return endIdleTitleSlide() }
        withAnimation(.easeInOut(duration: duration)) { titleScrollOffset = 0 }
        guard await slides.sleepWhileStill(duration) else { return endIdleTitleSlide() }
        endIdleTitleSlide()
    }

    /// Slides the full title to its end and back, pausing at each end, until the card goes away.
    /// The moving title is drawn over the card (slidingTitleOverlay), so the flattened card
    /// isn't redrawn every frame.
    @MainActor
    private func runRepeatingTitleSlide(totalWidth: CGFloat) async {
        let overflow = totalWidth - gridTitleWidth + 4
        let duration = max(2.0, Double(overflow) / 30.0)

        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled else { return }
        idleTitleSliding = true
        try? await Task.sleep(for: .milliseconds(50))

        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: duration)) { titleScrollOffset = -overflow }
            try? await Task.sleep(for: .seconds(duration + 1.0))
            if Task.isCancelled { break }
            withAnimation(.easeInOut(duration: duration)) { titleScrollOffset = 0 }
            try? await Task.sleep(for: .seconds(duration + 1.5))
        }
        endIdleTitleSlide()
    }

    /// Back to the cut-off title, with no animation (also when scrolling starts mid-slide).
    @MainActor
    private func endIdleTitleSlide() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            titleScrollOffset = 0
            idleTitleSliding = false
        }
    }

    private var sheenOverlay: some View {
        Group {
            let normalized = normalizeRarity(card.rarityTier)
            // Include silver for metallic tiers (uncommon, rare, silver)
            if normalized == "uncommon" || normalized == "rare" || normalized == "silver" {
                // 1. Establish a stable "Canvas" for the effect that matches the viewport width
                Color.clear
                    .frame(width: availableTextWidth, height: titleCalculatedFontSize * 1.4)
                    .overlay(
                        // 2. The light source: it follows the phone's tilt (CardFoilOverlay on
                        // the same card keeps the tilt reader running).
                        TiltTitleLight(width: availableTextWidth)
                    )
                    .mask(
                        // FIX IS HERE:
                        // 1. Take the text
                        titleTextContent
                            .fixedSize(horizontal: true, vertical: false)
                            // 2. Apply the EXACT same offset as the main view
                            .offset(x: currentTitleOffset)
                            // 3. CRITICAL: Force the mask to align .leading within the viewport frame
                            //    This ensures the mask's coordinate system matches the ZStack's coordinate system
                            .frame(width: availableTextWidth, alignment: .leading)
                    )
            }
        }
    }

    private var artistView: some View {
        artistLines
            // Rare cards: the same tilt-following light as the title, on large cards only.
            .overlay {
                if isRare && runsLoopingEffects {
                    Color.clear
                        .overlay(TiltTitleLight(width: availableTextWidth))
                        .mask(artistLines)
                        .allowsHitTesting(false)
                }
            }
    }

    private var artistLines: some View {
        // OPTIMIZATION 1: Use cached processed text instead of recalculating every frame
        VStack(spacing: 0) {
            ForEach(Array(processedArtistText.lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.satoshiBold(size: processedArtistText.fontSize))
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

                    PremiumCraftBadge(craftNumber: craftNumber, fontSize: craftCalculatedFontSize, rarityTier: card.rarityTier, animated: runsLoopingEffects)
                        .overlay(
                            ZStack {
                                // Rare "Soft Gold Bloom" for Badge (behind text)
                                if isRare {
                                    RoundedRectangle(cornerRadius: craftCalculatedFontSize * 0.65)
                                        .fill(
                                            LinearGradient(
                                                gradient: Gradient(colors: [
                                                    Color(hex: "#FFD700") ?? .yellow,
                                                    Color(hex: "#FFA500") ?? .orange
                                                ]),
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: craftCalculatedFontSize * 3.2, height: craftCalculatedFontSize * 2.2)
                                        .blur(radius: 8.0) // More significant spread for a more prominent glow
                                        .opacity(0.9)      // Much more visible and impactful
                                        .blendMode(.screen) // Adds luminosity without "burning" white
                                        .scaleEffect(1.3) // Larger scale for more presence
                                }

                                // Epic "Blinding Light" Effect Overlay for Badge (behind text)
                                if isEpic {
                                    RoundedRectangle(cornerRadius: craftCalculatedFontSize * 0.65)
                                        .fill(Color.white)
                                        .frame(width: craftCalculatedFontSize * 3.2, height: craftCalculatedFontSize * 2.2)
                                        .blur(radius: titleBlurRadius)
                                        .opacity(titleLightOpacity)
                                        .blendMode(.plusLighter)
                                        .scaleEffect(1.2)
                                }

                                // Make craft text fully black (on top) - hide for Epic to show only glow
                                if !isEpic {
                                    Text("#\(craftNumber)")
                                        .font(.monumentExtended(size: PremiumCraftBadge.textSize(craftNumber: craftNumber, fontSize: craftCalculatedFontSize)))
                                        .foregroundColor(.black)
                                        .minimumScaleFactor(0.6)
                                        .lineLimit(1)
                                        .padding(.horizontal, craftCalculatedFontSize * 0.8)
                                        .padding(.vertical, craftCalculatedFontSize * 0.3)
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

    // FIX: Converted to async/await to work with .task modifier safely
    // This ensures the loop is automatically cancelled when the view disappears
    // OPTIMIZATION 3: Modernized Task.sleep syntax for iOS 16+ (cleaner and more readable)
    private func runScrollAnimation(totalWidth: CGFloat) async {
        let overflow = totalWidth - availableTextWidth + 4
        let duration = max(3.0, Double(overflow) / 30.0)

        // Initial Delay
        try? await Task.sleep(for: .seconds(1.5))

        // Infinite Loop (automatically cancelled by .task when view disappears)
        while !Task.isCancelled {
            withAnimation(.easeInOut(duration: duration)) {
                titleScrollOffset = -overflow
            }

            // Wait for scroll to finish + pause
            try? await Task.sleep(for: .seconds(duration + 1.0))

            withAnimation(.easeInOut(duration: duration)) {
                titleScrollOffset = 0
            }

            // Wait for return + pause
            try? await Task.sleep(for: .seconds(duration + 1.5))
        }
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

/// Where a grid card's title is while it slides (nil otherwise).
struct SlidingTitleBoundsKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Lets long titles on grid cards slide only while nothing is scrolling, a couple at a time.
@MainActor
final class TitleSlideCoordinator {
    static let shared = TitleSlideCoordinator()

    /// Each sliding title re-renders its (flattened) card every frame, so keep it to a few.
    private let maxConcurrentSlides = 2
    private var activeSlides = 0

    /// UIScrollView runs the main run loop in tracking mode while dragging and decelerating.
    var isScrolling: Bool { RunLoop.main.currentMode == .tracking }

    /// Waits until nothing has scrolled for `seconds` and a slide slot is free.
    /// Returns false if the waiting task was cancelled (the card went away).
    func beginSlide(afterStillFor seconds: Double) async -> Bool {
        while !Task.isCancelled {
            var still = 0.0
            while still < seconds {
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return false }
                still = isScrolling ? 0 : still + 0.1
            }
            if activeSlides < maxConcurrentSlides {
                activeSlides += 1
                return true
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return false
    }

    func endSlide() {
        activeSlides = max(0, activeSlides - 1)
    }

    /// Sleeps, returning false early if scrolling starts or the task is cancelled.
    func sleepWhileStill(_ seconds: Double) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            try? await Task.sleep(for: .milliseconds(100))
            if Task.isCancelled || isScrolling { return false }
        }
        return true
    }
}

struct CardFaceView: View {
    let card: UserCard
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    var borderWidth: CGFloat = 12
    var staticBackgroundColor: String? = nil

    private let processedArtistText: ProcessedText

    init(
        card: UserCard,
        cardWidth: CGFloat,
        cardHeight: CGFloat,
        borderWidth: CGFloat = 12,
        staticBackgroundColor: String? = nil
    ) {
        self.card = card
        self.cardWidth = cardWidth
        self.cardHeight = cardHeight
        self.borderWidth = borderWidth
        self.staticBackgroundColor = staticBackgroundColor

        let artistSize = max(12, cardWidth / 15 * 1.1)
        let availableWidth = cardWidth - borderWidth * 2 - 36
        self.processedArtistText = TextProcessor.processText(
            text: TextUtilities.getFirstArtistName(card.artistName),
            initialFontSize: artistSize,
            minFontSize: max(6, artistSize * 0.4),
            maxWidth: availableWidth,
            maxLines: 2,
            preventEllipsis: false
        )
    }

    private var isEpic: Bool {
        normalizeRarity(card.rarityTier) == "epic"
    }

    private var isRare: Bool {
        normalizeRarity(card.rarityTier) == "rare"
    }

    private var backgroundColor: Color {
        if let staticBackgroundColor, let color = Color(hex: staticBackgroundColor) { return color }
        if let paletteBackground = card.albumArtPalettes?.backgroundColor, let color = Color(hex: paletteBackground) { return color }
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

    private var titleCalculatedFontSize: CGFloat { max(14, cardWidth / 15 * 1.3) }
    private var craftCalculatedFontSize: CGFloat { max(16, cardWidth * 0.08) }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.black.opacity(0.3))
                .blur(radius: 8)
                .offset(y: 4)
                .frame(width: cardWidth, height: cardHeight)

            ZStack {
                VStack(spacing: 0) {
                    topHalfImage
                    bottomHalfBackground
                        .drawingGroup()
                }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

                VStack {
                    Spacer()
                    textContentArea
                        .frame(width: cardWidth, height: cardHeight * 0.4)
                }

                craftNumberBadge(card.craftNumber ?? 1)
            }
            .frame(width: cardWidth, height: cardHeight + (isEpic ? 20 : 0))
            .padding(.top, 16)
        }
    }

    private var topHalfImage: some View {
        ZStack {
            CachedAsyncImage(url: URL(string: card.imageUrl), transaction: Transaction(animation: nil)) { phase in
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

            // Print texture on the cover: film grain and a fine halftone dot screen.
            CoverPrintTexture()
                .frame(width: cardWidth, height: cardHeight * 0.6)
                .clipped()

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

            AnimatedBorderView(
                borderType: borderType,
                borderWidth: borderWidth,
                cornerRadius: 28,
                customBorderColor: card.albumArtPalettes?.borderColor,
                topLeadingRadius: 0,
                topTrailingRadius: 0,
                bottomLeadingRadius: 28,
                bottomTrailingRadius: 28,
                isOpenTop: true,
                isPaused: true
            )
        }
        .frame(width: cardWidth, height: cardHeight * 0.4)
    }

    private var textContentArea: some View {
        VStack(alignment: .center, spacing: 4) {
            titleText

            VStack(spacing: 0) {
                ForEach(Array(processedArtistText.lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.satoshiBold(size: processedArtistText.fontSize))
                        .foregroundColor(premiumArtistColor)
                        .shadow(color: isEpic ? .white.opacity(0.6) : .clear, radius: isEpic ? 5 : 0)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 16)
    }

    private var titleText: some View {
        Text(card.trackName)
            .font(.monumentExtended(size: titleCalculatedFontSize))
            .fontWeight(.bold)
            .foregroundStyle(premiumTextGradient)
            .shadow(color: isEpic ? .white.opacity(0.8) : .clear, radius: isEpic ? 8 : 0)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
            .frame(maxWidth: cardWidth - borderWidth * 2 - 36)
    }

    private func craftNumberBadge(_ craftNumber: Int) -> some View {
        VStack {
            HStack {
                Spacer()
                PremiumCraftBadge(craftNumber: craftNumber, fontSize: craftCalculatedFontSize, rarityTier: card.rarityTier)
                    .overlay(
                        ZStack {
                            if isRare {
                                RoundedRectangle(cornerRadius: craftCalculatedFontSize * 0.65)
                                    .fill(
                                        LinearGradient(
                                            gradient: Gradient(colors: [
                                                Color(hex: "#FFD700") ?? .yellow,
                                                Color(hex: "#FFA500") ?? .orange
                                            ]),
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: craftCalculatedFontSize * 3.2, height: craftCalculatedFontSize * 2.2)
                                    .blur(radius: 8.0)
                                    .opacity(0.75)
                                    .blendMode(.screen)
                                    .scaleEffect(1.25)
                            }

                            if !isEpic {
                                Text("#\(craftNumber)")
                                    .font(.monumentExtended(size: PremiumCraftBadge.textSize(craftNumber: craftNumber, fontSize: craftCalculatedFontSize)))
                                    .foregroundColor(.black)
                                    .minimumScaleFactor(0.6)
                                    .lineLimit(1)
                                    .padding(.horizontal, craftCalculatedFontSize * 0.8)
                                    .padding(.vertical, craftCalculatedFontSize * 0.3)
                            }
                        }
                    )
                    .offset(x: 12, y: -12)
            }
            Spacer()
        }
        .frame(width: cardWidth, height: cardHeight)
    }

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
            badgeStyle = PremiumBadgeStyles.epic
        case "rare":
            badgeStyle = PremiumBadgeStyles.style(for: 1)
        case "uncommon":
            badgeStyle = PremiumBadgeStyles.style(for: 2)
        case "common":
            badgeStyle = PremiumBadgeStyles.style(for: 3)
        default:
            badgeStyle = PremiumBadgeStyles.style(for: 3)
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

        let fallbackColor = Color(hex: RarityTextColors.titleColor(for: card.rarityTier)) ?? .white
        return LinearGradient(
            gradient: Gradient(colors: [fallbackColor, fallbackColor]),
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var premiumArtistColor: Color {
        if isEpic { return .white }
        return Color(hex: RarityTextColors.artistColor(for: card.rarityTier)) ?? .white.opacity(0.7)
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

/// Caches parsed hex colors. `Color(hex:)` is called from per-frame drawing
/// code (e.g. AnimatedBorderView's Canvas), so parsing with Scanner each call
/// shows up in profiles. Access is lock-protected for thread safety.
private final class HexColorCache {
    static let shared = HexColorCache()
    private var cache: [String: Color?] = [:]
    private let lock = NSLock()
    
    func color(for hex: String) -> Color?? {
        lock.lock()
        defer { lock.unlock() }
        return cache[hex]
    }
    
    func store(_ color: Color?, for hex: String) {
        lock.lock()
        defer { lock.unlock() }
        // Bound the cache; the app uses a finite palette so this rarely trips
        if cache.count > 512 {
            cache.removeAll(keepingCapacity: true)
        }
        cache[hex] = color
    }
}

extension Color {
    init?(hex: String) {
        if let cached = HexColorCache.shared.color(for: hex) {
            guard let color = cached else { return nil }
            self = color
            return
        }
        
        let parsed = Color.parseHex(hex)
        HexColorCache.shared.store(parsed, for: hex)
        guard let parsed else { return nil }
        self = parsed
    }
    
    private static func parseHex(_ rawHex: String) -> Color? {
        let hex = rawHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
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
        
        return Color(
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

/// The printed look on a card's cover art: film grain with a fine halftone dot screen over it.
/// Both are small tiles made once, so a card only composites them.
struct CoverPrintTexture: View {
    var body: some View {
        ZStack {
            Image(uiImage: GrainTexture.tile)
                .resizable(resizingMode: .tile)
                .blendMode(.overlay)
                .opacity(0.30)
            Image(uiImage: HalftoneTexture.tile)
                .resizable(resizingMode: .tile)
                .blendMode(.overlay)
                .opacity(0.26)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One tile of a 45-degree dot screen: a dot at the centre and a quarter dot at each corner, on
/// mid grey (which the overlay blend leaves unchanged), so only the dots darken the art.
enum HalftoneTexture {
    static let tile: UIImage = {
        let side: CGFloat = 5
        let radius: CGFloat = 0.95
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { context in
            let cg = context.cgContext
            cg.setFillColor(gray: 0.5, alpha: 1)
            cg.fill(CGRect(x: 0, y: 0, width: side, height: side))
            cg.setFillColor(gray: 0.2, alpha: 1)
            let centres = [
                CGPoint(x: side / 2, y: side / 2),
                CGPoint(x: 0, y: 0), CGPoint(x: side, y: 0),
                CGPoint(x: 0, y: side), CGPoint(x: side, y: side)
            ]
            for centre in centres {
                cg.fillEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
            }
        }
    }()
}
