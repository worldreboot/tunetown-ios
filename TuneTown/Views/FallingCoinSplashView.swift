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
                        Self.drawCoins(in: context, size: size, elapsed: elapsed, fadesCentre: true)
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
    static let frames: [Image] = {
        guard let sheet = UIImage(named: "coin-spin")?.cgImage else { return [] }
        let cell = sheet.width / 6
        return (0..<36).compactMap { index in
            let rect = CGRect(x: index % 6 * cell, y: index / 6 * cell, width: cell, height: cell)
            return sheet.cropping(to: rect).map { Image(decorative: $0, scale: 1) }
        }
    }()

    /// The endless fall of coins. `fadesCentre` thins them across the middle band, where the
    /// splash has its wordmark.
    static func drawCoins(in context: GraphicsContext, size: CGSize, elapsed: Double, fadesCentre: Bool) {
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
            let centerFade = fadesCentre ? min(1, abs(y - size.height / 2) / (span * 0.24)) : 1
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

/// The splash's endless falling coins on their own, as a backdrop for another screen.
struct FallingCoinsBackground: View {
    /// 1 is the splash's pace; lower is slower.
    var speed: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // No scenePhase here: this is shown from a UIKit-presented screen, where SwiftUI reports the
    // scene as in the background and the coins would never move.
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { tick in
            let elapsed = reduceMotion ? 0 : max(0, tick.date.timeIntervalSince(start)) * speed
            Canvas { context, size in
                FallingCoinSplashView.drawCoins(in: context, size: size, elapsed: elapsed, fadesCentre: false)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A one-off shower of the 3D coin, for the moment coins are earned: `count` coins drop from the
/// top of the screen, speeding up as they fall, and are gone in under three seconds. Uses the same
/// baked spin of the Blender coin as the launch splash.
struct CoinShowerView: View {
    /// How many coins fall. Callers pass the coins earned; it is kept between 6 and 36.
    let count: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var finished = false

    private var coins: Int { min(36, max(6, count)) }
    /// The last coin leaves at most 0.9 s late and falls for at most 1.7 s.
    private let length = 2.7

    var body: some View {
        Group {
            if !reduceMotion, !finished {
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { tick in
                    let elapsed = max(0, tick.date.timeIntervalSince(start))
                    Canvas { context, size in
                        draw(in: context, size: size, elapsed: elapsed)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            start = Date()
            try? await Task.sleep(nanoseconds: UInt64(length * 1_000_000_000))
            finished = true
        }
    }

    private func fraction(_ index: Int, _ step: Double, _ offset: Double) -> Double {
        (Double(index) * step + offset).truncatingRemainder(dividingBy: 1)
    }

    private func draw(in context: GraphicsContext, size: CGSize, elapsed: Double) {
        let frames = FallingCoinSplashView.frames
        guard !frames.isEmpty else { return }
        let span = min(size.width, size.height)

        for index in 0..<coins {
            let delay = fraction(index, 0.414214, 0.07) * 0.9
            let duration = 1.15 + fraction(index, 0.732051, 0.31) * 0.55
            let progress = (elapsed - delay) / duration
            guard progress > 0, progress < 1 else { continue }

            // Nearer coins are bigger. Falling speeds up, like something dropped.
            let depth = fraction(index, 0.324718, 0.5)
            let diameter = span * (0.10 + 0.10 * depth)
            let lane = fraction(index, 0.618034, 0.18)
            let fall = progress * (0.35 + 0.65 * progress)
            let y = -diameter + fall * (size.height + 2 * diameter)
            let drift = sin(progress * .pi * 1.5 + Double(index)) * diameter * 0.3
            let x = diameter * 0.5 + lane * (size.width - diameter) + drift

            let spin = fraction(index, 0.27, 0) + elapsed * (0.9 + 0.12 * Double(index % 5))
            let frame = Int(spin * Double(frames.count)) % frames.count
            var coin = context
            coin.translateBy(x: x, y: y)
            coin.rotate(by: .radians(Double(index) * 1.83 + 0.3 * sin(progress * 2 * .pi)))
            let bounds = CGRect(x: -diameter / 2, y: -diameter / 2, width: diameter, height: diameter)
            coin.draw(frames[frame], in: bounds)
        }
    }
}
