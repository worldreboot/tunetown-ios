import SwiftUI

struct CircularArtistText: View {
    let text: String
    let radius: CGFloat
    let fontSize: CGFloat
    let duration: Double
    let direction: RotationDirection
    
    @State private var rotation: Double = 0
    
    enum RotationDirection {
        case normal
        case reverse
    }
    
    init(
        text: String,
        radius: CGFloat,
        fontSize: CGFloat,
        duration: Double = 18.0,
        direction: RotationDirection = .normal
    ) {
        self.text = text
        self.radius = radius
        self.fontSize = fontSize
        self.duration = duration
        self.direction = direction
    }
    
    var body: some View {
        ZStack {
            // Characters positioned around the circle
            ForEach(Array(text.uppercased().enumerated()), id: \.offset) { index, character in
                let charIndex = Double(index)
                let charCount = Double(text.count)
                let angle = charIndex * (360.0 / charCount)
                let radians = angle * .pi / 180.0
                let x = cos(radians) * radius
                let y = sin(radians) * radius
                
                Text(String(character))
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
                    .offset(x: x, y: y)
                    .rotationEffect(.degrees(angle + 90)) // Tangent mode
            }
        }
        .rotationEffect(.degrees(rotation))
        .onAppear {
            withAnimation(
                .linear(duration: duration)
                .repeatForever(autoreverses: false)
            ) {
                rotation = direction == .normal ? 360 : -360
            }
        }
    }
}

#Preview {
    CircularArtistText(
        text: "ARTIST NAME • ",
        radius: 30,
        fontSize: 10,
        duration: 18,
        direction: .normal
    )
    .frame(width: 100, height: 100)
    .background(Color.black)
}

