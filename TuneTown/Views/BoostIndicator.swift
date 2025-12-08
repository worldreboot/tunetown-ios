import SwiftUI

struct BoostIndicator: View {
    let multiplier: Double
    var onTap: (() -> Void)? = nil
    
    private var isActive: Bool {
        multiplier > 0.5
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

