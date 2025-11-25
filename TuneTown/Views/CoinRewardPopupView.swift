import SwiftUI

// MARK: - Coin Reward Popup

struct CoinRewardPopupView: View {
    let coinsAwarded: Int
    let previousBalance: Double
    let newBalance: Double
    let onDismiss: () -> Void
    
    @State private var displayedBalance: Double
    @State private var animationProgress: Double = 0.0
    
    init(coinsAwarded: Int, previousBalance: Double, newBalance: Double, onDismiss: @escaping () -> Void) {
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
                Image(systemName: "bitcoinsign.circle.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.yellow)
                    .scaleEffect(1.0 + animationProgress * 0.2)
                    .animation(.easeInOut(duration: 0.3).repeatCount(3, autoreverses: true), value: animationProgress)
                
                // Title
                Text("Coins Earned!")
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                
                // Coins awarded
                Text("+\(coinsAwarded)")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundColor(.yellow)
                
                // Balance animation
                VStack(spacing: 8) {
                    Text("Balance")
                        .font(.caption)
                        .foregroundColor(.gray)
                    
                    HStack(spacing: 4) {
                        Text("\(Int(displayedBalance))")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundColor(.white)
                            .contentTransition(.numericText())
                        
                        Image(systemName: "bitcoinsign.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.yellow)
                    }
                }
                
                // Dismiss button
                Button(action: onDismiss) {
                    Text("Continue")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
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

