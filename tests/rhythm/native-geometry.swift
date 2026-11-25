import Foundation

/// Executed on Linux/macOS against the same Foundation-only geometry used by
/// the app. Expected values come from the JavaScript reference.
@main
struct NativeGeometryParity {
    static var checks = 0

    static func close(_ actual: Double, _ expected: Double, _ label: String, tolerance: Double = 1e-10) throws {
        checks += 1
        guard actual.isFinite, expected.isFinite, abs(actual - expected) <= tolerance else {
            throw Failure(message: "\(label): Swift \(actual), source \(expected), tolerance \(tolerance)")
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }

    static func main() throws {
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
        let config = root["config"] as! [String: Any], camera = root["camera"] as! [String: Any]
        for (caseIndex, fixture) in (root["cases"] as! [[String: Any]]).enumerated() {
            let width = fixture["width"] as! Double, height = fixture["height"] as! Double, laneCount = fixture["laneCount"] as! Int
            let track = try PortraitRhythmTrackProjection(config: config, camera: camera, width: width, height: height, laneCount: laneCount)
            let label = "case \(caseIndex) (\(Int(width))x\(Int(height)), \(laneCount) lanes)"
            let scalars = fixture["scalars"] as! [String: Double]
            for (key, actual) in ["fullWidth":track.fullWidth,"laneWidth":track.laneWidth,"length":track.length,
                                  "perfectProgress":track.perfectProgress,"centerLane":track.centerLane,"timeToPerfect":track.timeToPerfect] {
                try close(actual, scalars[key]!, "\(label).\(key)")
            }
            for (sampleIndex, item) in (fixture["samples"] as! [[String: Any]]).enumerated() {
                let progress = item["progress"] as! Double, actual = track.sample(progress)
                let expected = item["sample"] as! [String: Double]
                for (key, value) in ["x":actual.x,"y":actual.y,"z":actual.z,"dy":actual.dy,"dz":actual.dz,"ny":actual.ny,"nz":actual.nz] {
                    try close(value, expected[key]!, "\(label).sample[\(sampleIndex)].\(key)")
                }
            }
            for (pointIndex, item) in (fixture["points"] as! [[String: Any]]).enumerated() {
                let prefix = "\(label).point[\(pointIndex)]"
                let actual = track.point(progress: item["progress"] as! Double, lane: item["lane"] as? Double,
                                         across: item["across"] as! Double, up: item["up"] as! Double)
                let world = item["world"] as! [Double]
                for i in 0..<3 { try close(Double(actual[i]), world[i], "\(prefix).world[\(i)]", tolerance: 2e-6) }
                let clip = track.clip(world: actual), expectedClip = item["clip"] as! [Double]
                for i in 0..<4 { try close(Double(clip[i]), expectedClip[i], "\(prefix).clip[\(i)]", tolerance: 4e-6) }
                let screen = track.screen(world: actual), expectedScreen = item["screen"] as! [Double]
                for i in 0..<2 { try close(Double(screen[i]), expectedScreen[i], "\(prefix).screen[\(i)]", tolerance: 2e-4) }
                try close(Double(track.fade(world: actual)), item["fade"] as! Double, "\(prefix).fade", tolerance: 2e-6)
            }
            for item in fixture["timings"] as! [[String: Double]] {
                try close(track.progress(songTime: item["songTime"]!, noteTime: item["noteTime"]!), item["progress"]!, "\(label).timing")
            }
        }

        // Stepped Unity tangent keys, exact endpoints, and invalid geometry are
        // independent edge cases beyond the authored production spline.
        let stepped: [[String: Any]] = [["time":0.0,"value":2.0,"inSlope":0.0,"outSlope":NSNull()],
                                       ["time":1.0,"value":9.0,"inSlope":0.0,"outSlope":0.0]]
        try close(PortraitRhythmTrackProjection.curve(stepped, at: -1), 2, "curve before first key")
        try close(PortraitRhythmTrackProjection.curve(stepped, at: 0.9), 2, "stepped Unity tangent")
        try close(PortraitRhythmTrackProjection.curve(stepped, at: 1), 9, "curve exact endpoint")
        for (width, height, lanes) in [(0.0,844.0,4),(390.0,0.0,4),(390.0,844.0,0),(390.0,844.0,9)] {
            do {
                _ = try PortraitRhythmTrackProjection(config: config, camera: camera, width: width, height: height, laneCount: lanes)
                throw Failure(message: "Invalid viewport/lane count was accepted")
            } catch is PortraitRhythmMetalError { checks += 1 }
        }
        print("Native Swift geometry parity passed: \(checks) scalar checks across source spline, four-lane edges, camera/depth, fade, timing, and invalid inputs.")
    }
}
