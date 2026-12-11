import SwiftUI

// MARK: - Coin Reward Popup

struct CoinRewardPopupView: View {
    // Modern Minimalist color coding: White text with colored stroke based on magnitude
    private func coinStrokeColor(for amount: Double) -> Color {
        if amount >= 100000 {
            // Vault tier (100,000+): Amethyst/Purple stroke
            return Color(red: 0xD5/255.0, green: 0x00/255.0, blue: 0xF9/255.0) // #D500F9
        } else if amount >= 10000 {
            // Bank tier (10,000+): Emerald/Mint stroke
            return Color(red: 0x00/255.0, green: 0xE6/255.0, blue: 0x76/255.0) // #00E676
        } else if amount >= 1000 {
            // Stack tier (1,000+): Gold/Yellow stroke
            return Color(red: 0xFF/255.0, green: 0xC1/255.0, blue: 0x07/255.0) // #FFC107
        } else {
            // Pocket Change tier (0-999): Black outline/shadow
            return Color.black
        }
    }
    
    // Helper function to create text with stroke effect
    @ViewBuilder
    private func strokedText(_ text: String, fontSize: CGFloat, amount: Double) -> some View {
        let strokeWidth: CGFloat = max(1, fontSize * 0.08) // Proportional stroke width
        ZStack {
            // Stroke layer (multiple offsets to create outline)
            ForEach([-1, 0, 1], id: \.self) { x in
                ForEach([-1, 0, 1], id: \.self) { y in
                    if x != 0 || y != 0 {
                        Text(text)
                            .font(.system(size: fontSize, weight: .bold))
                            .foregroundColor(coinStrokeColor(for: amount))
                            .offset(x: CGFloat(x) * strokeWidth, y: CGFloat(y) * strokeWidth)
                    }
                }
            }
            // White text on top
            Text(text)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundColor(.white)
        }
    }
    let coinsAwarded: Double
    let previousBalance: Double
    let newBalance: Double
    /// Shows a note that today's rhythm coin limit was reached.
    let dailyCapReached: Bool
    /// The player's artist goal. Shown under the balance; when the coins went to the goal's own
    /// meter instead of the wallet (an older server), its bar replaces the balance.
    let goal: ArtistGoal?

    private var coinsWentToMeter: Bool { goal != nil && goal?.applied != false }

    /// Gets the goal pack and opens it. When set and the wallet now covers the pack, the popup
    /// asks whether to open it now.
    let onOpenPack: (() -> Void)?

    /// The goal whose pack the wallet can pay for, when opening it from here is on offer.
    private var packOnOffer: ArtistGoal? {
        guard onOpenPack != nil, let goal, !coinsWentToMeter, goal.canRedeem else { return nil }
        return goal
    }
    let onDismiss: () -> Void

    @State private var displayedBalance: Double
    @State private var animationProgress: Double = 0.0

    init(coinsAwarded: Double, previousBalance: Double, newBalance: Double, dailyCapReached: Bool = false, goal: ArtistGoal? = nil, onOpenPack: (() -> Void)? = nil, onDismiss: @escaping () -> Void) {
        self.coinsAwarded = coinsAwarded
        self.previousBalance = previousBalance
        self.newBalance = newBalance
        self.dailyCapReached = dailyCapReached
        self.goal = goal
        self.onOpenPack = onOpenPack
        self.onDismiss = onDismiss
        _displayedBalance = State(initialValue: previousBalance)
    }
    
    var body: some View {
        GeometryReader { geometry in
            let isCompactLandscape = geometry.size.width > geometry.size.height && geometry.size.height < 430
            let cardWidth = min(geometry.size.width - (isCompactLandscape ? 48 : 80), isCompactLandscape ? 420 : 360)
            let cardPadding: CGFloat = isCompactLandscape ? 18 : 24
            let contentSpacing: CGFloat = isCompactLandscape ? 12 : 20
            let heroIconSize: CGFloat = isCompactLandscape ? 44 : 60
            let amountIconSize: CGFloat = isCompactLandscape ? 34 : 48
            let amountFontSize: CGFloat = isCompactLandscape ? 34 : 48
            let balanceFontSize: CGFloat = isCompactLandscape ? 20 : 24
            let balanceIconSize: CGFloat = isCompactLandscape ? 17 : 20
            let buttonVerticalPadding: CGFloat = isCompactLandscape ? 11 : 16

            ZStack {
                // Dimmed background
                Color.black.opacity(0.7)
                    .ignoresSafeArea()
                    .onTapGesture {
                        onDismiss()
                    }

                // Popup card
                VStack(spacing: contentSpacing) {
                    // Coin icon
                    CachedAsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } placeholder: {
                        Image(systemName: "dollarsign.circle.fill")
                            .resizable()
                            .foregroundColor(coinStrokeColor(for: coinsAwarded))
                    }
                    .frame(width: heroIconSize, height: heroIconSize)
                    .scaleEffect(1.0 + animationProgress * 0.2)
                    .animation(.easeInOut(duration: 0.3).repeatCount(3, autoreverses: true), value: animationProgress)

                    // Title
                    Text(coinsWentToMeter ? "Goal Progress!" : "Coins Earned!")
                        .font(isCompactLandscape ? .headline : .title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)

                    // Coins awarded
                    HStack(spacing: 8) {
                        CachedAsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } placeholder: {
                            Image(systemName: "dollarsign.circle.fill")
                                .resizable()
                                .foregroundColor(coinStrokeColor(for: coinsAwarded))
                        }
                        .frame(width: amountIconSize, height: amountIconSize)

                        strokedText("+\(String(format: "%.2f", coinsAwarded))", fontSize: amountFontSize, amount: coinsAwarded)
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                    }

                    if dailyCapReached {
                        Text("You've reached today's coin limit from songs. Keep playing for fun and high scores; coins come back tomorrow.")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.75))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let goal, coinsWentToMeter {
                        ArtistGoalRunSummary(goal: goal)
                    } else {
                    // Balance animation
                    VStack(spacing: isCompactLandscape ? 5 : 8) {
                        Text("Balance")
                            .font(.caption)
                            .foregroundColor(.gray)

                        HStack(spacing: 4) {
                            strokedText("\(String(format: "%.2f", displayedBalance))", fontSize: balanceFontSize, amount: displayedBalance)
                                .contentTransition(.numericText())
                                .lineLimit(1)
                                .minimumScaleFactor(0.74)

                            CachedAsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                            } placeholder: {
                                Image(systemName: "dollarsign.circle.fill")
                                    .resizable()
                                    .foregroundColor(coinStrokeColor(for: displayedBalance))
                            }
                            .frame(width: balanceIconSize, height: balanceIconSize)
                        }
                    }

                    // How far the wallet now is toward the goal pack.
                    if let goal, !isCompactLandscape {
                        ArtistGoalRunSummary(goal: goal, asksToOpen: packOnOffer != nil)
                    }
                    }

                    if let offer = packOnOffer, let onOpenPack {
                        // Enough coins for the goal pack: open it now, or carry on.
                        let cost = Int(offer.redeemCost.rounded(.up))
                        VStack(spacing: 8) {
                            if isCompactLandscape {
                                Text("You have enough coins for the \(offer.artistName) pack.")
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.75))
                                    .multilineTextAlignment(.center)
                            }
                            Button(action: onOpenPack) {
                                Text(cost > 0 ? "Open pack now (\(cost) coins)" : "Open pack now")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, buttonVerticalPadding)
                                    .background(
                                        LinearGradient(
                                            colors: [
                                                Color(red: 127/255, green: 108/255, blue: 255/255),
                                                Color(red: 1, green: 0.43, blue: 0.78),
                                            ],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .cornerRadius(12)
                            }
                            Button(action: onDismiss) {
                                Text("Not now")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white.opacity(0.7))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                        }
                    } else {
                    // Dismiss button
                    Button(action: onDismiss) {
                        Text("Continue")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, buttonVerticalPadding)
                            .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                            .cornerRadius(12)
                    }
                    }
                }
                .padding(cardPadding)
                .frame(width: max(280, cardWidth))
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(red: 0.1, green: 0.1, blue: 0.15))
                        .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
                )

                // The coins just earned, falling past the popup.
                if coinsAwarded > 0 {
                    CoinShowerView(count: Int(coinsAwarded.rounded()))
                }
            }
        }
        .onAppear {
            // Start coin animation
            withAnimation(.easeInOut(duration: 0.3)) {
                animationProgress = 1.0
            }
            
            // Animate balance update
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                withAnimation(.easeOut(duration: 1.0)) {
                    displayedBalance = newBalance
                }
            }
        }
    }
}
