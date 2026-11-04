import SwiftUI

struct CurrencyDisplay: View {
    var amount: Double
    var size: Size = .medium
    var showIcon: Bool = true
    var centered: Bool = true
    
    enum Size {
        case small, medium, large
        
        var fontSize: CGFloat {
            switch self {
            case .small: return 14
            case .medium: return 18
            case .large: return 32
            }
        }
        
        var paddingVertical: CGFloat {
            switch self {
            case .small: return 4
            case .medium: return 8
            case .large: return 12
            }
        }
        
        var paddingHorizontal: CGFloat {
            switch self {
            case .small: return 8
            case .medium: return 16
            case .large: return 20
            }
        }
        
        var iconSize: CGFloat {
            switch self {
            case .small: return 16
            case .medium: return 24
            case .large: return 32
            }
        }
        
        var cornerRadius: CGFloat {
            switch self {
            case .small: return 8
            case .medium: return 12
            case .large: return 16
            }
        }
    }
    
    private func formatCurrency(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: amount)) ?? String(format: "%.2f", amount)
    }
    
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
    private func strokedText(_ text: String, fontSize: CGFloat) -> some View {
        let strokeWidth: CGFloat = max(1, fontSize * 0.08) // Proportional stroke width
        ZStack {
            // Stroke layer (multiple offsets to create outline)
            ForEach([-1, 0, 1], id: \.self) { x in
                ForEach([-1, 0, 1], id: \.self) { y in
                    if x != 0 || y != 0 {
                        Text(text)
                            .font(.monumentExtended(size: fontSize))
                            .fontWeight(.bold)
                            .foregroundColor(coinStrokeColor(for: amount))
                            .offset(x: CGFloat(x) * strokeWidth, y: CGFloat(y) * strokeWidth)
                    }
                }
            }
            // White text on top
            Text(text)
                .font(.monumentExtended(size: fontSize))
                .fontWeight(.bold)
                .foregroundColor(.white)
        }
    }
    
    var body: some View {
        HStack(spacing: 8) {
            if showIcon {
                CachedAsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } placeholder: {
                    Image(systemName: "dollarsign.circle.fill")
                        .resizable()
                        .foregroundColor(coinStrokeColor(for: amount))
                }
                .frame(width: size.iconSize, height: size.iconSize)
            }
            
            strokedText(formatCurrency(amount), fontSize: size.fontSize)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, size.paddingVertical)
        .padding(.horizontal, size.paddingHorizontal)
        .background(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.12))
        .cornerRadius(size.cornerRadius)
        .frame(maxWidth: centered ? nil : .infinity, alignment: centered ? .center : .leading)
    }
}

#Preview {
    CurrencyDisplay(amount: 1000.50, size: .large)
        .padding()
        .background(Color.black)
}

