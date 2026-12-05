import CoreMotion
import SwiftUI
import UIKit

/// How the phone is being tilted, for light that moves across large cards. One shared reader for
/// the whole app, running only while a card that uses it is on screen.
///
/// `x` and `y` run from -1 to 1 and are measured from how the phone was being held a few seconds
/// ago, so any comfortable holding angle counts as "level" and the light settles back to rest.
@MainActor
final class CardTilt: ObservableObject {
    static let shared = CardTilt()

    @Published private(set) var x: Double = 0
    @Published private(set) var y: Double = 0

    private let motion = CMMotionManager()
    private var watchers = 0
    private var hasBaseline = false
    private var baselineX = 0.0
    private var baselineY = 0.0

    private init() {}

    /// A card started showing tilt lighting. Balanced by `end()`.
    func begin() {
        watchers += 1
        if watchers == 1 { start() }
    }

    func end() {
        watchers = max(0, watchers - 1)
        if watchers == 0 { stop() }
    }

    private func start() {
        // With Reduce Motion on the light stays where it is.
        guard motion.isDeviceMotionAvailable, !UIAccessibility.isReduceMotionEnabled else { return }
        hasBaseline = false
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let gravity = data?.gravity else { return }
            let gx = gravity.x
            let gy = gravity.y
            Task { @MainActor [weak self] in self?.take(gx, gy) }
        }
    }

    private func stop() {
        motion.stopDeviceMotionUpdates()
        x = 0
        y = 0
    }

    private func take(_ gx: Double, _ gy: Double) {
        guard watchers > 0 else { return }
        if !hasBaseline {
            baselineX = gx
            baselineY = gy
            hasBaseline = true
        }
        // The resting angle follows the phone slowly (about three seconds to catch up).
        baselineX += (gx - baselineX) * 0.01
        baselineY += (gy - baselineY) * 0.01

        let targetX = min(1, max(-1, (gx - baselineX) * 3.2))
        let targetY = min(1, max(-1, (gy - baselineY) * 3.2))
        let nextX = x + (targetX - x) * 0.35
        let nextY = y + (targetY - y) * 0.35
        // A phone lying still shouldn't redraw the card.
        if abs(nextX - x) > 0.003 || abs(nextY - y) > 0.003 {
            x = nextX
            y = nextY
        }
    }
}

/// The light on a large card's face: a soft highlight that slides as the phone tilts and, on the
/// metallic rarities, a foil pattern that only shows where that light falls.
///
/// Only for large cards (card details, the reveal). Grid cards are drawn once and don't have it.
struct CardFoilOverlay: View {
    /// A normalized rarity: "common", "uncommon", "rare" or "epic".
    let rarity: String
    let size: CGSize
    let cornerRadius: CGFloat
    /// False while the card is covered by another screen: the light stays where it was.
    let isActive: Bool

    @ObservedObject private var tilt = CardTilt.shared
    /// Multipliers from the Card Effects test screen; both 1 otherwise.
    @ObservedObject private var tuning = CardFoilTuning.shared
    @State private var isWatching = false

    private var lightStrength: Double {
        let base: Double
        switch rarity {
        case "epic": base = 0.30
        case "rare": base = 0.26
        case "uncommon": base = 0.20
        default: base = 0.13
        }
        return min(0.5, base * tuning.light)
    }

    private var foilStrength: Double {
        let base: Double
        switch rarity {
        case "epic": base = 0.55
        case "rare": base = 0.42
        case "uncommon": base = 0.20
        default: base = 0
        }
        return min(1, base * tuning.foil)
    }

    private var foilColors: [Color] {
        switch rarity {
        case "epic":
            return [
                Color(red: 1.0, green: 0.42, blue: 0.78),
                Color(red: 0.62, green: 0.50, blue: 1.0),
                Color(red: 0.35, green: 0.85, blue: 1.0),
                Color(red: 0.55, green: 1.0, blue: 0.72),
                Color(red: 1.0, green: 0.90, blue: 0.50),
                Color(red: 1.0, green: 0.42, blue: 0.78)
            ]
        case "rare":
            return [
                Color(red: 1.0, green: 0.80, blue: 0.36),
                Color(red: 1.0, green: 0.95, blue: 0.74),
                Color(red: 0.95, green: 0.66, blue: 0.22),
                Color(red: 1.0, green: 0.90, blue: 0.58)
            ]
        default:
            return [
                Color(red: 0.78, green: 0.86, blue: 0.96),
                Color.white,
                Color(red: 0.70, green: 0.78, blue: 0.90)
            ]
        }
    }

    var body: some View {
        // Where the light falls on the card, as a fraction of its width and height.
        let lightX = 0.5 + tilt.x * 0.6
        let lightY = 0.38 - tilt.y * 0.6

        ZStack {
            if foilStrength > 0 {
                // The foil's colours slide a little with the tilt too, like real foil.
                LinearGradient(
                    colors: foilColors,
                    startPoint: UnitPoint(x: -0.4 + tilt.x * 0.5, y: 0 - tilt.y * 0.3),
                    endPoint: UnitPoint(x: 1.4 + tilt.x * 0.5, y: 1 - tilt.y * 0.3)
                )
                .mask(
                    Image(uiImage: FoilTexture.tile)
                        .resizable(resizingMode: .tile)
                )
                .mask(
                    RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: .white, location: 0),
                            .init(color: .white.opacity(0.55), location: 0.45),
                            .init(color: .clear, location: 1)
                        ]),
                        center: UnitPoint(x: lightX, y: lightY),
                        startRadius: 0,
                        endRadius: size.height * 0.62
                    )
                )
                .opacity(foilStrength)
                .blendMode(.plusLighter)
            }

            // The highlight itself: a wide soft band with a thin bright line through it.
            LinearGradient(
                gradient: Gradient(stops: [
                    .init(color: .clear, location: 0.30),
                    .init(color: .white.opacity(lightStrength), location: 0.47),
                    .init(color: .white.opacity(lightStrength * 1.9), location: 0.50),
                    .init(color: .white.opacity(lightStrength), location: 0.53),
                    .init(color: .clear, location: 0.70)
                ]),
                startPoint: UnitPoint(x: lightX - 0.75, y: lightY - 0.55),
                endPoint: UnitPoint(x: lightX + 0.75, y: lightY + 0.55)
            )
            .blendMode(.plusLighter)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { setWatching(isActive) }
        .onDisappear { setWatching(false) }
        .onChange(of: isActive) { active in setWatching(active) }
    }

    private func setWatching(_ watching: Bool) {
        guard watching != isWatching else { return }
        isWatching = watching
        if watching {
            tilt.begin()
        } else {
            tilt.end()
        }
    }
}

/// The light across a metallic title. It follows the phone's tilt, in step with the card's foil.
struct TiltTitleLight: View {
    let width: CGFloat

    @ObservedObject private var tilt = CardTilt.shared

    var body: some View {
        LinearGradient(
            gradient: Gradient(colors: [.clear, .white.opacity(0.45), .clear]),
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: width * 0.6)
        .offset(x: tilt.x * width * 0.8)
        .blendMode(.overlay)
    }
}

/// The foil pattern: fine crossed lines with scattered glints, drawn once as a small tile that
/// repeats seamlessly. Only its transparency is used (it masks the foil's colours).
enum FoilTexture {
    static let tile: UIImage = {
        let side: CGFloat = 64
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        return renderer.image { context in
            let cg = context.cgContext
            // A faint body so the foil isn't only lines.
            cg.setFillColor(UIColor.white.withAlphaComponent(0.10).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: side, height: side))

            // Fine lines one way, wider-spaced lines the other: a diamond weave. Both spacings
            // divide the tile's side, so the edges line up when it repeats.
            cg.setLineWidth(0.5)
            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.55).cgColor)
            var offset = -side
            while offset <= side {
                cg.move(to: CGPoint(x: offset, y: 0))
                cg.addLine(to: CGPoint(x: offset + side, y: side))
                offset += 4
            }
            cg.strokePath()

            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.32).cgColor)
            offset = 0
            while offset <= side * 2 {
                cg.move(to: CGPoint(x: offset, y: 0))
                cg.addLine(to: CGPoint(x: offset - side, y: side))
                offset += 8
            }
            cg.strokePath()

            // Glints, placed by a fixed sequence so the tile is the same every launch.
            var seed: UInt32 = 0x64C0FFEE
            func next() -> CGFloat {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                return CGFloat(seed >> 8) / CGFloat(1 << 24)
            }
            for _ in 0..<46 {
                let radius = 0.35 + next() * 0.85
                let x = radius + next() * (side - radius * 2)
                let y = radius + next() * (side - radius * 2)
                cg.setFillColor(UIColor.white.withAlphaComponent(0.45 + next() * 0.55).cgColor)
                cg.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
        }
    }()
}
