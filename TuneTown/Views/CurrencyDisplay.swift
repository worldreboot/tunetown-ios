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
    
    // OSRS GP color coding based on coin amount
    private func coinColor(for amount: Double) -> Color {
        switch amount {
        case 0..<25:
            // Bronze/Copper for very small amounts
            return Color(red: 184/255, green: 115/255, blue: 51/255) // #B87333
        case 25..<100:
            // Silver
            return Color(red: 192/255, green: 192/255, blue: 192/255) // #C0C0C0
        case 100..<1000:
            // Gold
            return Color(red: 1.0, green: 0.84, blue: 0.0) // #FFD700
        case 1000..<10000:
            // Green
            return Color(red: 0.0, green: 0.8, blue: 0.0) // #00CC00
        case 10000..<100000:
            // Cyan/Blue
            return Color(red: 0.0, green: 0.8, blue: 1.0) // #00CCFF
        case 100000..<1000000:
            // Purple
            return Color(red: 0.6, green: 0.0, blue: 0.8) // #9900CC
        default:
            // Red for 1M+
            return Color(red: 1.0, green: 0.0, blue: 0.0) // #FF0000
        }
    }
    
    var body: some View {
        HStack(spacing: 8) {
            if showIcon {
                AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } placeholder: {
                    Image(systemName: "dollarsign.circle.fill")
                        .resizable()
                        .foregroundColor(coinColor(for: amount))
                }
                .frame(width: size.iconSize, height: size.iconSize)
            }
            
            Text(formatCurrency(amount))
                .font(.monumentExtended(size: size.fontSize))
                .fontWeight(.bold)
                .foregroundColor(coinColor(for: amount))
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

