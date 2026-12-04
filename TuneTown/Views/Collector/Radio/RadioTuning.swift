import Foundation

/// How a station sounds at a given dial position and moment. Pure functions, so the feel of the
/// dial can be tuned (and tested) without audio.
enum RadioTuning {
    static let minMHz = 88.0
    static let maxMHz = 108.0

    /// A station fades in over this long when it comes on air, and out before it drifts away.
    static let fadeMs = 1500.0

    /// How far beyond its band a station can still be heard faintly through the static, so the
    /// player can home in on it.
    static let hearingMarginMHz = 0.9

    static func clamp(_ frequency: Double) -> Double {
        min(maxMHz, max(minMHz, frequency))
    }

    static func bandWidth(of station: RadioStation, in window: RadioWindow) -> Double {
        window.bandWidth ?? station.bandWidth
    }

    /// The window the station is on air in at `elapsedMs`, if any.
    static func activeWindow(_ station: RadioStation, at elapsedMs: Double) -> RadioWindow? {
        station.windows.first { Double($0.startMs) <= elapsedMs && elapsedMs <= Double($0.endMs) }
    }

    /// 0 off air, rising to 1 over `fadeMs` after the window opens and falling back before it ends.
    static func envelope(_ window: RadioWindow, at elapsedMs: Double) -> Double {
        let sinceStart = elapsedMs - Double(window.startMs)
        let untilEnd = Double(window.endMs) - elapsedMs
        guard sinceStart >= 0, untilEnd >= 0 else { return 0 }
        return min(1, sinceStart / fadeMs, untilEnd / fadeMs)
    }

    /// 0...1: how clearly the station comes through at `frequency`. Full at the centre, falling
    /// off through the band and faint for a little beyond it.
    static func strength(_ station: RadioStation, frequency: Double, elapsedMs: Double) -> Double {
        guard let window = activeWindow(station, at: elapsedMs) else { return 0 }
        let band = bandWidth(of: station, in: window)
        let distance = abs(frequency - window.frequency)
        let radius = band + hearingMarginMHz
        guard distance < radius else { return 0 }
        let tuning = pow(1 - distance / radius, 1.6)
        return tuning * envelope(window, at: elapsedMs)
    }

    /// True when the station is on air and the dial is inside its band: the server would accept a
    /// recording now.
    static func isLockable(_ station: RadioStation, frequency: Double, elapsedMs: Double) -> Bool {
        guard let window = activeWindow(station, at: elapsedMs) else { return false }
        return abs(frequency - window.frequency) <= bandWidth(of: station, in: window) + 1e-6
    }
}
