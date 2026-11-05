import Foundation

/// Where the highway's outer edges are drawn at each screen height.
///
/// The highway is drawn in perspective, so it is wider toward the bottom of the
/// screen. Mapping a touch with the width at the perfect line alone put taps made
/// above or below that line into the neighbouring lane near lane edges. This
/// table, sampled from the same projection the renderer draws with, gives the
/// lane under the finger at any height.
struct RhythmLaneEdges {
    /// x and y are fractions of the view: x from the left edge, y from the top.
    struct Row: Equatable { var y: Float; var left: Float; var right: Float }
    let rows: [Row]

    /// Previous behaviour: the perfect-line width at every height.
    init(perfectWidthFraction: Float) {
        let half = perfectWidthFraction / 2
        rows = [Row(y: 0, left: 0.5 - half, right: 0.5 + half), Row(y: 1, left: 0.5 - half, right: 0.5 + half)]
    }

    init(rows: [Row]) {
        self.rows = rows
            .filter { $0.y.isFinite && $0.left.isFinite && $0.right.isFinite && $0.right > $0.left }
            .sorted { $0.y < $1.y }
    }

    /// Samples the highway from its far end to past the perfect line.
    init(projection: PortraitRhythmTrackProjection, samples: Int = 64) {
        let laneCount = Double(projection.laneCount)
        var rows: [Row] = []
        for i in 0...max(1, samples) {
            let progress = 1.4 * Double(i) / Double(max(1, samples))
            let leftWorld = projection.point(progress: progress, lane: -0.5)
            let rightWorld = projection.point(progress: progress, lane: laneCount - 0.5)
            // Skip points at or behind the camera.
            guard projection.clip(world: leftWorld).w > 0.01, projection.clip(world: rightWorld).w > 0.01 else { continue }
            let left = projection.screen(world: leftWorld), right = projection.screen(world: rightWorld)
            rows.append(Row(y: Float(Double(left.y) / projection.height),
                            left: Float(Double(left.x) / projection.width),
                            right: Float(Double(right.x) / projection.width)))
        }
        self.init(rows: rows)
    }

    /// Lane coordinate in [0, laneCount): the integer part is the lane, the
    /// fraction is how far across that lane the touch is.
    func lanePosition(x: Float, y: Float, laneCount: Int = 4) -> Float {
        let edges = self.edges(at: y)
        let across = (x - edges.left) / max(0.0001, edges.right - edges.left)
        return min(Float(laneCount) - 0.0001, max(0, across * Float(laneCount)))
    }

    private func edges(at y: Float) -> (left: Float, right: Float) {
        guard let first = rows.first, let last = rows.last else { return (0, 1) }
        if y <= first.y { return (first.left, first.right) }
        if y >= last.y { return (last.left, last.right) }
        let j = rows.firstIndex { $0.y >= y } ?? rows.count - 1
        let a = rows[max(0, j - 1)], b = rows[j]
        let t = b.y > a.y ? (y - a.y) / (b.y - a.y) : 0
        return (a.left + (b.left - a.left) * t, a.right + (b.right - a.right) * t)
    }
}

/// Lets a tap that lands just across a lane edge count for the neighbouring lane
/// when only that lane has a note to hit. Without it the tap hit an empty lane
/// and was silently ignored.
enum RhythmLaneAssist {
    /// Distance from a lane edge, as a fraction of a lane's width, within which
    /// the neighbour across that edge is also considered.
    static let edgeTolerance: Float = 0.3

    /// The touched lane, then the neighbour across the nearer edge if the touch
    /// is within `edgeTolerance` of it.
    static func lanes(for position: Float, laneCount: Int = 4) -> [Int] {
        let lane = min(laneCount - 1, max(0, Int(position)))
        let across = position - Float(lane)
        if across < edgeTolerance, lane > 0 { return [lane, lane - 1] }
        if across > 1 - edgeTolerance, lane < laneCount - 1 { return [lane, lane + 1] }
        return [lane]
    }
}
