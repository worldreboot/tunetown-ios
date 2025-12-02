import SwiftUI

// MARK: - Coin Reward Popup

struct CoinRewardPopupView: View {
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
                        .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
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
                            .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
                    }
                    .frame(width: 48, height: 48)
                    
                    Text("+\(String(format: "%.2f", coinsAwarded))")
                        .font(.system(size: 48, weight: .bold))
                        .foregroundColor(Color(red: 0.5, green: 1.0, blue: 0.5))
                }
                
                // Balance animation
                VStack(spacing: 8) {
                    Text("Balance")
                        .font(.caption)
                        .foregroundColor(.gray)
                    
                    HStack(spacing: 4) {
                        Text("\(String(format: "%.2f", displayedBalance))")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundColor(.white)
                            .contentTransition(.numericText())
                        
                        AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } placeholder: {
                            Image(systemName: "dollarsign.circle.fill")
                                .resizable()
                                .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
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

