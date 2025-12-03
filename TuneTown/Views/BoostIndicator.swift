import SwiftUI

struct BoostIndicator: View {
    let multiplier: Double
    var onTap: (() -> Void)? = nil
    
    @State private var shakeOffset: CGFloat = 0
    @State private var animationTimer: Timer?
    
    private var isActive: Bool {
        multiplier > 0.5
    }
    
    // Calculate animation parameters based on multiplier
    private var shakeIntensity: CGFloat {
        // Higher multiplier = more intense shake
        // 0.5x = 0, 2x = 2, 3x = 3, 6x = 5
        if multiplier <= 0.5 {
            return 0
        } else if multiplier <= 2.0 {
            return 2.0
        } else if multiplier <= 3.0 {
            return 3.0
        } else {
            return 5.0
        }
    }
    
    private var shakeDuration: Double {
        // Higher multiplier = faster shake
        // 0.5x = no animation, 2x = 0.8s, 3x = 0.6s, 6x = 0.4s
        if multiplier <= 0.5 {
            return 1.0
        } else if multiplier <= 2.0 {
            return 0.8
        } else if multiplier <= 3.0 {
            return 0.6
        } else {
            return 0.4
        }
    }
    
    var body: some View {
        Button(action: {
            onTap?()
        }) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(isActive ? Color(red: 1.0, green: 0.84, blue: 0.0) : Color.gray.opacity(0.5))
                
                Text("\(multiplier, specifier: "%.1f")x")
                    .font(.monumentExtended(size: 12))
                    .fontWeight(.bold)
                    .foregroundColor(isActive ? Color(red: 1.0, green: 0.84, blue: 0.0) : Color.gray.opacity(0.5))
                    .tracking(0.5)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .offset(x: shakeOffset)
            .animation(.easeInOut(duration: shakeDuration), value: shakeOffset)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        isActive 
                            ? LinearGradient(
                                gradient: Gradient(colors: [
                                    Color(red: 1.0, green: 0.84, blue: 0.0).opacity(0.2),
                                    Color(red: 1.0, green: 0.65, blue: 0.0).opacity(0.15)
                                ]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                gradient: Gradient(colors: [
                                    Color.gray.opacity(0.1),
                                    Color.gray.opacity(0.05)
                                ]),
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        isActive 
                            ? Color(red: 1.0, green: 0.84, blue: 0.0).opacity(0.4)
                            : Color.gray.opacity(0.2),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: isActive 
                    ? Color(red: 1.0, green: 0.84, blue: 0.0).opacity(0.3)
                    : Color.clear,
                radius: isActive ? 4 : 0,
                x: 0,
                y: 2
            )
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            startShakeAnimation()
        }
        .onDisappear {
            stopShakeAnimation()
        }
        .onChange(of: multiplier) { _ in
            stopShakeAnimation()
            if isActive {
                startShakeAnimation()
            } else {
                shakeOffset = 0
            }
        }
    }
    
    private func startShakeAnimation() {
        guard isActive && shakeIntensity > 0 else {
            shakeOffset = 0
            return
        }
        
        // Start with positive offset
        shakeOffset = shakeIntensity
        
        // Create timer to alternate the shake
        animationTimer = Timer.scheduledTimer(withTimeInterval: shakeDuration, repeats: true) { _ in
            withAnimation(.easeInOut(duration: shakeDuration)) {
                shakeOffset = shakeOffset == shakeIntensity ? -shakeIntensity : shakeIntensity
            }
        }
    }
    
    private func stopShakeAnimation() {
        animationTimer?.invalidate()
        animationTimer = nil
        shakeOffset = 0
    }
}

#Preview {
    VStack(spacing: 20) {
        BoostIndicator(multiplier: 6.0) {
            print("Boost tapped (6x)")
        }
        BoostIndicator(multiplier: 3.0) {
            print("Boost tapped (3x)")
        }
        BoostIndicator(multiplier: 2.0) {
            print("Boost tapped (2x)")
        }
        BoostIndicator(multiplier: 0.5) {
            print("Boost tapped (0.5x)")
        }
    }
    .padding()
    .background(Color.black)
}

