import SwiftUI

struct AnimatedBorderView: View {
    let borderType: BorderType
    let borderWidth: CGFloat
    let cornerRadius: CGFloat
    var customBorderColor: String? = nil // Backend-provided border color
    
    @State private var animationPhase: Double = 0
    @State private var rotationAngle: Double = 0
    
    enum BorderType {
        case gold
        case silver
        case bronze
        case epic
        
        var waveSpeed: Double {
            switch self {
            case .gold: return 2.0
            case .silver: return 1.5
            case .bronze: return 0.3
            case .epic: return 3.0 // Currently disabled, treat as gold
            }
        }
        
        var rotationSpeed: Double {
            switch self {
            case .gold: return 0.4
            case .silver: return 0.3
            case .bronze: return 0.1
            case .epic: return 0.5 // Currently disabled, treat as gold
            }
        }
        
        var density: Double {
            switch self {
            case .gold: return 4.0
            case .silver: return 2.0
            case .bronze: return 1.0
            case .epic: return 4.0 // Currently disabled, treat as gold
            }
        }
        
        var baseColors: (Color, Color, Color) {
            switch self {
            case .gold:
                return (
                    Color(red: 0.83, green: 0.69, blue: 0.22),
                    Color(red: 1.0, green: 0.84, blue: 0.0),
                    Color(red: 1.0, green: 0.98, blue: 0.8)
                )
            case .silver:
                return (
                    Color(red: 0.75, green: 0.75, blue: 0.75),
                    Color(red: 0.9, green: 0.9, blue: 0.9),
                    Color(red: 1.0, green: 1.0, blue: 1.0)
                )
            case .bronze:
                return (
                    Color(red: 0.8, green: 0.5, blue: 0.2),
                    Color(red: 0.9, green: 0.6, blue: 0.3),
                    Color(red: 1.0, green: 0.75, blue: 0.5)
                )
            case .epic:
                // Epic is disabled, use gold colors
                return (
                    Color(red: 0.83, green: 0.69, blue: 0.22),
                    Color(red: 1.0, green: 0.84, blue: 0.0),
                    Color(red: 1.0, green: 0.98, blue: 0.8)
                )
            }
        }
        
        // Get base colors, optionally using custom border color
        func baseColorsWithCustom(customColor: String?) -> (Color, Color, Color) {
            guard let customHex = customColor,
                  let customColorObj = Color(hex: customHex) else {
                return baseColors
            }
            
            // Use custom color from backend as base
            // Create shimmer colors using brightness adjustments
            return (
                customColorObj, // Base color from backend
                customColorObj.opacity(0.9), // Slightly transparent for shimmer mid
                customColorObj.opacity(0.85) // More transparent for highlight shimmer
            )
        }
        
        
        var shimmerIntensity: Double {
            switch self {
            case .gold: return 1.0
            case .silver: return 0.6
            case .bronze: return 0.6
            case .epic: return 1.0
            }
        }
    }
    
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.016)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSince1970
                
                // Calculate wave position based on time
                let effectiveWaveSpeed = borderType.waveSpeed
                let effectiveRotationSpeed = borderType.rotationSpeed
                
                // Create gradient colors for shimmer (use custom color if provided)
                let colors = borderType.baseColorsWithCustom(customColor: customBorderColor)
                
                // Draw border with animated shimmer
                let rect = CGRect(origin: .zero, size: size)
                let path = Path(roundedRect: rect, cornerRadius: cornerRadius)
                
                // Base border
                context.stroke(path, with: .color(colors.0), lineWidth: borderWidth)
                
                // Rotate coordinate system for shimmer effect
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.rotate(by: .degrees(time * effectiveRotationSpeed * 60))
                context.translateBy(x: -size.width / 2, y: -size.height / 2)
                
                // Calculate shimmer position
                let shimmerPos = (time * effectiveWaveSpeed * 100).truncatingRemainder(dividingBy: size.width + size.height + 200) - 100
                
                // Draw multiple shimmer bands based on density
                let density = borderType.density
                let bandSpacing = (size.width + size.height) / density
                
                for i in 0..<Int(density) {
                    let bandOffset = shimmerPos + CGFloat(i) * bandSpacing
                    let normalizedOffset = (bandOffset / (size.width + size.height)).truncatingRemainder(dividingBy: 1.0)
                    
                    if normalizedOffset >= -0.2 && normalizedOffset <= 1.2 {
                        // Shimmer band opacity based on position
                        let bandAlpha = (sin(normalizedOffset * .pi) * 0.5 + 0.5) * 0.7
                        context.stroke(path, with: .color(colors.1.opacity(bandAlpha)), lineWidth: borderWidth * 0.8)
                    }
                }
                
                // Highlight shimmer
                let highlightAlpha = (sin(time * effectiveWaveSpeed * 2) * 0.5 + 0.5) * borderType.shimmerIntensity * 0.6
                context.stroke(path, with: .color(colors.2.opacity(highlightAlpha)), lineWidth: borderWidth * 0.4)
            }
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        RoundedRectangle(cornerRadius: 16)
            .frame(width: 200, height: 300)
            .overlay(
                AnimatedBorderView(borderType: .gold, borderWidth: 4, cornerRadius: 16)
            )
        
        RoundedRectangle(cornerRadius: 16)
            .frame(width: 200, height: 300)
            .overlay(
                AnimatedBorderView(borderType: .silver, borderWidth: 4, cornerRadius: 16)
            )
        
        RoundedRectangle(cornerRadius: 16)
            .frame(width: 200, height: 300)
            .overlay(
                AnimatedBorderView(borderType: .bronze, borderWidth: 4, cornerRadius: 16)
            )
    }
    .padding()
    .background(Color.black)
}

