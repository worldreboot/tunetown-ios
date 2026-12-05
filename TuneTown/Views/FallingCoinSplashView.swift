import SwiftUI
import UIKit

struct FallingCoinSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var start = Date()

    var body: some View {
        GeometryReader { geometry in
            let span = min(geometry.size.width, geometry.size.height)
            ZStack {
                LinearGradient(colors: [
                    Color(red: 0.065, green: 0.055, blue: 0.13),
                    Color(red: 0.025, green: 0.022, blue: 0.055),
                    Color(red: 0.055, green: 0.032, blue: 0.095)
                ], startPoint: .topLeading, endPoint: .bottomTrailing)

                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || scenePhase != .active)) { tick in
                    let elapsed = reduceMotion ? 0 : max(0, tick.date.timeIntervalSince(start))
                    Canvas { context, size in
                        drawCoins(in: context, size: size, elapsed: elapsed)
                    }
                }

                Text(verbatim: "tune64")
                    .font(.monumentExtended(size: min(54, span * 0.13), weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 8)
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Tune64")
    }

    // A full rotation of the Blender coin, baked into a 6 × 6 sheet in row order.
    private static let frames: [Image] = {
        guard let sheet = UIImage(named: "coin-spin")?.cgImage else { return [] }
        let cell = sheet.width / 6
        return (0..<36).compactMap { index in
            let rect = CGRect(x: index % 6 * cell, y: index / 6 * cell, width: cell, height: cell)
            return sheet.cropping(to: rect).map { Image(decorative: $0, scale: 1) }
        }
    }()

    private func drawCoins(in context: GraphicsContext, size: CGSize, elapsed: Double) {
        let frames = Self.frames
        guard !frames.isEmpty else { return }
        let span = min(size.width, size.height)

        // Draw the small, distant coins first. Staggered phases fill the sky from frame one.
        for index in 0..<22 {
            let depth = Double(index) / 21
            let diameter = span * (0.052 + 0.245 * depth * depth)
            let lane = (Double(index) * 0.618034 + 0.18).truncatingRemainder(dividingBy: 1)
            let phase = (Double(index) * 0.414214 + 0.63 + elapsed / (5.1 - 2.7 * depth))
                .truncatingRemainder(dividingBy: 1)
            let fall = phase * (0.74 + 0.26 * phase)
            let y = -diameter + fall * (size.height + 2 * diameter)
            let drift = sin(phase * .pi * 2 + Double(index)) * diameter * 0.28
            let x = lane * (size.width + diameter * 0.6) - diameter * 0.3 + drift

            let spin = 1 + 0.18 * sin(Double(index) * 2.4) + elapsed * (0.48 + 0.07 * Double(index % 5))
            let frame = Int(spin * Double(frames.count)) % frames.count
            var coin = context
            // Keep the wordmark legible as foreground coins pass through its band.
            let centerFade = min(1, abs(y - size.height / 2) / (span * 0.24))
            coin.opacity = (0.32 + 0.68 * depth) * (0.24 + 0.76 * centerFade)
            coin.translateBy(x: x, y: y)
            coin.rotate(by: .radians(Double(index) * 1.83 + 0.22 * sin(phase * 2 * .pi)))
            let bounds = CGRect(x: -diameter / 2, y: -diameter / 2, width: diameter, height: diameter)
            coin.draw(frames[frame], in: bounds)
        }
    }
}

#Preview {
    FallingCoinSplashView()
}
