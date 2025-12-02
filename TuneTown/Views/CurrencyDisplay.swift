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
        return String(format: "%.2f", amount)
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
                        .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0))
                }
                .frame(width: size.iconSize, height: size.iconSize)
            }
            
            Text(formatCurrency(amount))
                .font(.monumentExtended(size: size.fontSize))
                .fontWeight(.bold)
                .foregroundColor(Color(red: 1.0, green: 0.84, blue: 0.0)) // #FFD700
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

