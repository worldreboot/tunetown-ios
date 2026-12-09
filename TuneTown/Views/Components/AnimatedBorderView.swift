import SwiftUI

struct AnimatedBorderView: View {
    let borderType: BorderType
    let borderWidth: CGFloat
    let cornerRadius: CGFloat
    var customBorderColor: String? = nil // Backend-provided border color
    
    // Optional uneven corner radii
    var topLeadingRadius: CGFloat? = nil
    var topTrailingRadius: CGFloat? = nil
    var bottomLeadingRadius: CGFloat? = nil
    var bottomTrailingRadius: CGFloat? = nil
    
    // New prop to create an open U-shaped border (no top edge)
    var isOpenTop: Bool = false
    
    // When true, renders a single static frame instead of running the 60Hz
    // TimelineView loop. Used to stop background work while covered by other
    // screens (e.g. while the rhythm game is being played).
    var isPaused: Bool = false
    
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
                // Epic styling (Bright White/Silver)
                return (
                    Color(red: 0.9, green: 0.9, blue: 0.9),   // #E6E6E6 (Base)
                    Color(red: 0.96, green: 0.96, blue: 0.96), // #F5F5F5 (Mid)
                    Color(red: 1.0, green: 1.0, blue: 1.0)     // #FFFFFF (Highlight)
                )
            }
        }
        
        // Get base colors, optionally using custom border color
        func baseColorsWithCustom(customColor: String?, animated: Bool = false) -> (Color, Color, Color) {
            guard let customHex = customColor,
                  let customColorObj = Color(hex: customHex) else {
                return baseColors
            }

            // While the shimmer runs, the bands need to be a little lighter than the base or
            // they can't be seen. Only a little: the bands cover the whole border and stack, so
            // anything stronger turned the border whitish instead of making it shimmer.
            // Still (paused) borders keep the plain color below, so grid cards look as before.
            if animated {
                return (
                    customColorObj,
                    Self.lightened(customColorObj, by: 0.07),
                    Self.lightened(customColorObj, by: 0.16)
                )
            }
            
            // Use custom color from backend as base
            // Create shimmer colors using brightness adjustments
            return (
                customColorObj, // Base color from backend
                customColorObj.opacity(0.9), // Slightly transparent for shimmer mid
                customColorObj.opacity(0.85) // More transparent for highlight shimmer
            )
        }
        
        
        /// Mixes a color toward white by `amount` (0 leaves it unchanged, 1 is white).
        static func lightened(_ color: Color, by amount: CGFloat) -> Color {
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
                return color
            }
            return Color(
                .sRGB,
                red: Double(red + (1 - red) * amount),
                green: Double(green + (1 - green) * amount),
                blue: Double(blue + (1 - blue) * amount),
                opacity: Double(alpha)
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
        if isPaused {
            // Single static draw; no per-frame invalidation while paused
            Canvas { context, size in
                drawBorder(context: context, size: size, time: 0)
            }
        } else {
            TimelineView(.periodic(from: .now, by: 0.016)) { timeline in
                Canvas { context, size in
                    drawBorder(context: context, size: size, time: timeline.date.timeIntervalSince1970)
                }
            }
        }
    }
    
    private func drawBorder(context: GraphicsContext, size: CGSize, time: TimeInterval) {
                
                // Calculate wave position based on time
                let effectiveWaveSpeed = borderType.waveSpeed
                // Create gradient colors for shimmer (use custom color if provided)
                let colors = borderType.baseColorsWithCustom(customColor: customBorderColor, animated: !isPaused)
                
                // Draw border with animated shimmer
                let rect = CGRect(origin: .zero, size: size)
                
                // Create path with uneven corner radii if provided, otherwise use uniform
                let path: Path
                if isOpenTop {
                    // Create U-shaped path (no top edge)
                    path = createOpenTopPath(
                        rect: rect,
                        bottomLeading: bottomLeadingRadius ?? cornerRadius,
                        bottomTrailing: bottomTrailingRadius ?? cornerRadius
                    )
                    
                    // Use .butt line cap to avoid rounded ends protruding at the top
                    let strokeStyle = StrokeStyle(lineWidth: borderWidth, lineCap: .butt, lineJoin: .round)
                    
                    // Base border
                    context.stroke(path, with: .color(colors.0), style: strokeStyle)
                    
                    // ... (shimmer logic needs to follow path)
                    // For open paths, we can't easily stroke with the same complex shimmer logic 
                    // that relies on a closed shape unless we rewrite it.
                    // BUT, we can just stroke the path normally.
                    
                    // Re-implement shimmer for open path
                    let totalSize = size.width + size.height + 200.0
                    let shimmerPos = (time * effectiveWaveSpeed * 100).truncatingRemainder(dividingBy: totalSize) - 100
                    let density = borderType.density
                    let bandSpacing = (size.width + size.height) / density
                    
                    for i in 0..<Int(density) {
                        let bandOffset = shimmerPos + CGFloat(i) * bandSpacing
                        let normalizedOffset = (bandOffset / (size.width + size.height)).truncatingRemainder(dividingBy: 1.0)
                        
                        if normalizedOffset >= -0.2 && normalizedOffset <= 1.2 {
                            let bandAlpha = (sin(normalizedOffset * .pi) * 0.5 + 0.5) * 0.7
                            context.stroke(path, with: .color(colors.1.opacity(bandAlpha)), style: strokeStyle)
                        }
                    }
                    
                    let highlightAlpha = (sin(time * effectiveWaveSpeed * 2) * 0.5 + 0.5) * borderType.shimmerIntensity * 0.6
                    context.stroke(path, with: .color(colors.2.opacity(highlightAlpha)), style: StrokeStyle(lineWidth: borderWidth * 0.4, lineCap: .butt))
                    
                    return // Exit early for open top
                } else if let topLeading = topLeadingRadius,
                   let topTrailing = topTrailingRadius,
                   let bottomLeading = bottomLeadingRadius,
                   let bottomTrailing = bottomTrailingRadius {
                    // Create path with uneven corner radii
                    path = createUnevenRoundedRectPath(
                        rect: rect,
                        topLeading: topLeading,
                        topTrailing: topTrailing,
                        bottomLeading: bottomLeading,
                        bottomTrailing: bottomTrailing
                    )
                } else {
                    // Use uniform corner radius
                    path = Path(roundedRect: rect, cornerRadius: cornerRadius)
                }
                
                // Base border
                context.stroke(path, with: .color(colors.0), lineWidth: borderWidth)
                
                // Calculate shimmer position
                let totalSize = size.width + size.height + 200.0
                let shimmerPos = (time * effectiveWaveSpeed * 100).truncatingRemainder(dividingBy: totalSize) - 100
                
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
    
    // Helper function to create an open U-shaped path (no top edge)
    private func createOpenTopPath(
        rect: CGRect,
        bottomLeading: CGFloat,
        bottomTrailing: CGFloat
    ) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        
        // Start at top-left
        path.move(to: CGPoint(x: 0, y: 0))
        
        // Left edge down to bottom-left corner start
        path.addLine(to: CGPoint(x: 0, y: height - bottomLeading))
        
        // Bottom-left corner
        if bottomLeading > 0 {
            path.addRelativeArc(
                center: CGPoint(x: bottomLeading, y: height - bottomLeading),
                radius: bottomLeading,
                startAngle: .degrees(180),
                delta: .degrees(-90)
            )
        } else {
            path.addLine(to: CGPoint(x: 0, y: height))
        }
        
        // Bottom edge
        path.addLine(to: CGPoint(x: width - bottomTrailing, y: height))
        
        // Bottom-right corner
        if bottomTrailing > 0 {
            path.addRelativeArc(
                center: CGPoint(x: width - bottomTrailing, y: height - bottomTrailing),
                radius: bottomTrailing,
                startAngle: .degrees(90),
                delta: .degrees(-90)
            )
        } else {
            path.addLine(to: CGPoint(x: width, y: height))
        }
        
        // Right edge up to top-right
        path.addLine(to: CGPoint(x: width, y: 0))
        
        return path
    }

    // Helper function to create a path with uneven corner radii
    private func createUnevenRoundedRectPath(
        rect: CGRect,
        topLeading: CGFloat,
        topTrailing: CGFloat,
        bottomLeading: CGFloat,
        bottomTrailing: CGFloat
    ) -> Path {
        var path = Path()
        
        let width = rect.width
        let height = rect.height
        
        // Start from top-left, accounting for corner radius
        if topLeading > 0 {
            path.move(to: CGPoint(x: topLeading, y: 0))
        } else {
            path.move(to: CGPoint(x: 0, y: 0))
        }
        
        // Top edge
        if topTrailing > 0 {
            path.addLine(to: CGPoint(x: width - topTrailing, y: 0))
        } else {
            path.addLine(to: CGPoint(x: width, y: 0))
        }
        
        // Top-right corner (topTrailing)
        if topTrailing > 0 {
            path.addArc(
                center: CGPoint(x: width - topTrailing, y: topTrailing),
                radius: topTrailing,
                startAngle: .degrees(-90),
                endAngle: .degrees(0),
                clockwise: false
            )
        }
        
        // Right edge
        if bottomTrailing > 0 {
            path.addLine(to: CGPoint(x: width, y: height - bottomTrailing))
        } else {
            path.addLine(to: CGPoint(x: width, y: height))
        }
        
        // Bottom-right corner (bottomTrailing)
        if bottomTrailing > 0 {
            path.addArc(
                center: CGPoint(x: width - bottomTrailing, y: height - bottomTrailing),
                radius: bottomTrailing,
                startAngle: .degrees(0),
                endAngle: .degrees(90),
                clockwise: false
            )
        }
        
        // Bottom edge
        if bottomLeading > 0 {
            path.addLine(to: CGPoint(x: bottomLeading, y: height))
        } else {
            path.addLine(to: CGPoint(x: 0, y: height))
        }
        
        // Bottom-left corner (bottomLeading)
        if bottomLeading > 0 {
            path.addArc(
                center: CGPoint(x: bottomLeading, y: height - bottomLeading),
                radius: bottomLeading,
                startAngle: .degrees(90),
                endAngle: .degrees(180),
                clockwise: false
            )
        }
        
        // Left edge
        if topLeading > 0 {
            path.addLine(to: CGPoint(x: 0, y: topLeading))
        } else {
            path.addLine(to: CGPoint(x: 0, y: 0))
        }
        
        // Top-left corner (topLeading)
        if topLeading > 0 {
            path.addArc(
                center: CGPoint(x: topLeading, y: topLeading),
                radius: topLeading,
                startAngle: .degrees(180),
                endAngle: .degrees(270),
                clockwise: false
            )
        }
        
        path.closeSubpath()
        return path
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
