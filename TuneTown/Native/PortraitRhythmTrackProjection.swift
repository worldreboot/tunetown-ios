import Foundation

/// Implements TrackGenerationTrackCreator.PopulateTrackSplineData
/// and TrackSpline.GetPointAtProgress. Four lanes share the configured
/// highway width; no lane identities are merged to fit the source's three lanes.
struct PortraitRhythmTrackProjection {
    struct Sample {
        var x: Double = 0
        var y: Double
        var z: Double
        var dy: Double
        var dz: Double
        var ny: Double
        var nz: Double
        var progress: Double
    }
    private struct Point { var y: Double; var z: Double; var distance: Double }
    let width: Double
    let height: Double
    let laneCount: Int
    let centerLane: Double
    let fullWidth: Double
    let laneWidth: Double
    let length: Double
    let perfectProgress: Double
    let timeToPerfect: Double
    let interactionHeightRatio: Double
    let fadeStartProgress: Double
    let fadeEndProgress: Double
    let divisions: Int
    private let tangent: Double
    private let aspect: Double
    private let near: Double
    private let far: Double
    private let points: [Point]
    var splineProgress: [Double] { points.map { $0.distance / length } }

    init(config: [String: Any], camera: [String: Any], width: Double, height: Double, laneCount: Int = 4) throws {
        guard width > 0, height > 0, (1...8).contains(laneCount),
              let keys = config["curve"] as? [[String: Any]], keys.count >= 2 else {
            throw PortraitRhythmMetalError.asset("Invalid source track spline or viewport")
        }
        let n = PortraitRhythmAssetJSON.number
        self.width = width; self.height = height; self.laneCount = laneCount
        centerLane = Double(laneCount - 1) / 2
        tangent = tan(n(camera, "fieldOfView", 80) * .pi / 360)
        aspect = width / height
        near = n(camera, "near", 0.3); far = n(camera, "far", 1000)
        fullWidth = 20 * tangent * aspect; laneWidth = fullWidth / Double(laneCount)
        timeToPerfect = n(config, "timeToPerfect", 2)
        interactionHeightRatio = n(config, "interactionVisualAreaHeightToWidthRatio", 1.2)
        fadeStartProgress = n(config, "fadeStartProgress", 0.25)
        fadeEndProgress = n(config, "fadeEndProgress", 0.05)
        divisions = Int(n(config, "divisions", 20))
        let startY = n(config, "startYFromBottom", 0.83), endY = n(config, "endYFromBottom", 0.106)
        let startWidth = n(config, "startWidth", 0.64), endWidth = n(config, "endWidth", 0.95)
        let bottomWidth = endWidth + endY * (endWidth - startWidth) / (startY - endY)
        let bottomDepth = 10 / bottomWidth, startDepth = 10 / startWidth
        let bottomY = -bottomDepth * tangent, topY = (2 * startY - 1) * startDepth * tangent
        let maxTime = n(keys[keys.count - 1], "time", 0), maxValue = keys.map { n($0, "value", 0) }.max() ?? 0
        guard divisions >= 2, maxTime > 0, maxValue > 0, near > 0, far > near else {
            throw PortraitRhythmMetalError.asset("Invalid configured camera/spline settings")
        }
        var built: [Point] = [], distance = 0.0
        for i in stride(from: divisions - 1, through: 0, by: -1) {
            let t = maxTime * Double(i) / Double(divisions - 1)
            let y = bottomY + (topY - bottomY) * Self.curve(keys, at: t) / maxValue
            let z = bottomDepth + (startDepth - bottomDepth) * t / maxTime - 10
            if let previous = built.last { distance += hypot(y - previous.y, z - previous.z) }
            built.append(Point(y: y, z: z, distance: distance))
        }
        points = built; length = distance
        let target = height * (1 - n(config, "perfectYFromBottom", 0.3))
        var perfect: Double?
        for i in 1..<built.count {
            let a = built[i - 1], b = built[i]
            let ay = height / 2 - a.y / (a.z + 10) / tangent * height / 2
            let by = height / 2 - b.y / (b.z + 10) / tangent * height / 2
            if ay <= target && target <= by {
                perfect = (a.distance + (b.distance - a.distance) * (target - ay) / (by - ay)) / distance
            }
        }
        guard let perfect else { throw PortraitRhythmMetalError.asset("Perfect line is outside the source spline") }
        perfectProgress = perfect
    }

    static func curve(_ keys: [[String: Any]], at time: Double) -> Double {
        let n = PortraitRhythmAssetJSON.number
        guard let first = keys.first, let last = keys.last else { return 0 }
        if time <= n(first, "time", 0) { return n(first, "value", 0) }
        if time >= n(last, "time", 0) { return n(last, "value", 0) }
        guard let i = keys.firstIndex(where: { n($0, "time", 0) > time }), i > 0 else { return 0 }
        let a = keys[i - 1], b = keys[i], dt = n(b, "time", 0) - n(a, "time", 0)
        let t = (time - n(a, "time", 0)) / dt, t2 = t * t, t3 = t2 * t
        if a["outSlope"] is NSNull || b["inSlope"] is NSNull { return n(a, "value", 0) }
        return (2 * t3 - 3 * t2 + 1) * n(a, "value", 0)
            + (t3 - 2 * t2 + t) * dt * n(a, "outSlope", 0)
            + (-2 * t3 + 3 * t2) * n(b, "value", 0)
            + (t3 - t2) * dt * n(b, "inSlope", 0)
    }

    func sample(_ progress: Double) -> Sample {
        let distance = progress * length
        var index = points.firstIndex { $0.distance >= distance } ?? (points.count - 1)
        index = max(1, index)
        let a = points[index - 1], b = points[index], span = b.distance - a.distance
        let t = (distance - a.distance) / span, dy = (b.y - a.y) / span, dz = (b.z - a.z) / span
        return Sample(y: a.y + (b.y - a.y) * t, z: a.z + (b.z - a.z) * t,
                      dy: dy, dz: dz, ny: -dz, nz: dy, progress: progress)
    }
    func sample(progress: Double) -> Sample { sample(progress) }
    func progress(songTime: Double, noteTime: Double) -> Double {
        perfectProgress + (songTime - noteTime) * perfectProgress / timeToPerfect
    }
    func point(progress: Double, lane: Double? = nil, across: Double = 0, up: Double = 0) -> SIMD3<Float> {
        let p = sample(progress)
        return SIMD3(Float(((lane ?? centerLane) - centerLane) * laneWidth + across),
                     Float(p.y + p.ny * up), Float(p.z + p.nz * up))
    }
    func clip(world: SIMD3<Float>) -> SIMD4<Float> {
        let x = Double(world.x), y = Double(world.y), z = Double(world.z), w = z + 10
        let a = (far + near) / (far - near)
        // Source camera looks along +Z. Convert GLES [-w,+w] depth to Metal [0,w].
        return SIMD4(Float(x / tangent / aspect), Float(y / tangent),
                     Float((a * z + 10 * a - 2 * far * near / (far - near) + w) / 2), Float(w))
    }
    func screen(world: SIMD3<Float>) -> SIMD2<Float> {
        let p = clip(world: world)
        return SIMD2(Float(width) * (p.x / p.w + 1) / 2, Float(height) * (1 - p.y / p.w) / 2)
    }
    func fade(world: SIMD3<Float>) -> Float {
        let a = sample(fadeStartProgress), b = sample(fadeEndProgress)
        let y = (Double(world.y) - a.y) / (b.y - a.y), z = (Double(world.z) - a.z) / (b.z - a.z)
        return Float(1 - min(1, max(0, max(y, z))))
    }
}
