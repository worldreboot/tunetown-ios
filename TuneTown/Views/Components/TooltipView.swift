import SwiftUI

struct TooltipView: View {
    let text: String
    let color: Color
    @Binding var isDismissed: Bool
    var arrowDirection: ArrowDirection = .down
    var fontSize: CGFloat = 14
    var verticalPadding: CGFloat = 12
    var horizontalPadding: CGFloat = 16
    var cornerRadius: CGFloat = 12
    @State private var animationOffset: CGFloat = 0
    
    enum ArrowDirection {
        case up
        case down
    }
    
    var body: some View {
        if !isDismissed {
            VStack(spacing: 0) {
                if arrowDirection == .up {
                    // Arrow pointing up
                    TriangleUp()
                        .fill(color.opacity(0.95))
                        .frame(width: 16, height: 8)
                        .offset(y: 1)
                }
                
                Text(text)
                    .font(.monumentExtended(size: fontSize))
                    .fontWeight(.semibold)
                    .foregroundColor(color == Color(red: 1.0, green: 0.84, blue: 0.0) ? .black : .white)
                    .padding(.vertical, verticalPadding)
                    .padding(.horizontal, horizontalPadding)
                    .background(color.opacity(0.95))
                    .cornerRadius(cornerRadius)
                    .shadow(color: color.opacity(0.3), radius: 8, x: 0, y: 4)
                
                if arrowDirection == .down {
                    // Arrow pointing down
                    Triangle()
                        .fill(color.opacity(0.95))
                        .frame(width: 16, height: 8)
                        .offset(y: -1)
                }
            }
            .offset(y: animationOffset)
            .onTapGesture {
                withAnimation {
                    isDismissed = true
                }
            }
            .onAppear {
                withAnimation(Animation.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                    animationOffset = -8
                }
            }
        }
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

struct TriangleUp: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

#Preview {
    VStack {
        TooltipView(text: "Play drops to earn coins!", color: Color(red: 1.0, green: 0.84, blue: 0.0), isDismissed: .constant(false))
        TooltipView(text: "Purchase an artist crate!", color: Color(red: 127/255, green: 108/255, blue: 255/255), isDismissed: .constant(false))
    }
    .padding()
    .background(Color.black)
}

