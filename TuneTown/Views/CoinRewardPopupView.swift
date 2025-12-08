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
    let onDismiss: () -> Void
    
    @State private var displayedBalance: Double
    @State private var animationProgress: Double = 0.0
    
    init(coinsAwarded: Double, previousBalance: Double, newBalance: Double, onDismiss: @escaping () -> Void) {
        self.coinsAwarded = coinsAwarded
        self.previousBalance = previousBalance
        self.newBalance = newBalance
        self.onDismiss = onDismiss
        _displayedBalance = State(initialValue: previousBalance)
    }
    
    var body: some View {
        ZStack {
            // Dimmed background
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }
            
            // Popup card
            VStack(spacing: 20) {
                // Coin icon
                AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } placeholder: {
                    Image(systemName: "dollarsign.circle.fill")
                        .resizable()
                        .foregroundColor(coinStrokeColor(for: coinsAwarded))
                }
                .frame(width: 60, height: 60)
                .scaleEffect(1.0 + animationProgress * 0.2)
                .animation(.easeInOut(duration: 0.3).repeatCount(3, autoreverses: true), value: animationProgress)
                
                // Title
                Text("Coins Earned!")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                
                // Coins awarded
                HStack(spacing: 8) {
                    AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } placeholder: {
                        Image(systemName: "dollarsign.circle.fill")
                            .resizable()
                            .foregroundColor(coinStrokeColor(for: coinsAwarded))
                    }
                    .frame(width: 48, height: 48)
                    
                    strokedText("+\(String(format: "%.2f", coinsAwarded))", fontSize: 48, amount: coinsAwarded)
                }
                
                // Balance animation
                VStack(spacing: 8) {
                    Text("Balance")
                        .font(.caption)
                        .foregroundColor(.gray)
                    
                    HStack(spacing: 4) {
                        strokedText("\(String(format: "%.2f", displayedBalance))", fontSize: 24, amount: displayedBalance)
                            .contentTransition(.numericText())
                        
                        AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } placeholder: {
                            Image(systemName: "dollarsign.circle.fill")
                                .resizable()
                                .foregroundColor(coinStrokeColor(for: displayedBalance))
                        }
                        .frame(width: 20, height: 20)
                    }
                }
                
                // Dismiss button
                Button(action: onDismiss) {
                    Text("Continue")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                        .cornerRadius(12)
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(red: 0.1, green: 0.1, blue: 0.15))
                    .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
            )
            .padding(.horizontal, 40)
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

