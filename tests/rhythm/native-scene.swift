import Foundation

/// Execute actual native scene generation without a GPU; scoring remains outside
/// this renderer. Exact reference mesh parity has a separate golden fixture test.
@main
struct NativeSceneChecks {
    static var checks = 0
    struct Failure: Error, CustomStringConvertible { let description: String }
    static func require(_ value: @autoclosure () -> Bool, _ message: String) throws {
        checks += 1
        if !value() { throw Failure(description: message) }
    }
    static func config(_ notes: [PortraitRhythmChartNote], generation: Int = 1) -> PortraitRhythmConfiguration {
        PortraitRhythmConfiguration(generation: generation, chart: PortraitRhythmChart(notes: notes, bpm: 120, color: "#805CE8", title: "Scene test", artist: "Fixture", duration: 10))
    }
    static func frame(_ time: Double, states: [PortraitRhythmNoteState] = [], generation: Int = 1) -> PortraitRhythmFrame {
        PortraitRhythmFrame(generation: generation, sequence: 1, time: time, state: "running", countdownText: nil,
                      score: 0, combo: 0, maxCombo: 0, accuracy: 0, notes: states, judgments: [], held: [], eq: Array(repeating: 0, count: 8))
    }
    static func validate(_ draws: [PortraitRhythmMetalDraw], root: URL, label: String) throws {
        for (index, draw) in draws.enumerated() {
            try require(draw.vertices.count.isMultiple(of: 3), "\(label) draw \(index): incomplete triangle")
            for vertex in draw.vertices {
                let values = [vertex.position.x,vertex.position.y,vertex.position.z,vertex.position.w,
                              vertex.uv.x,vertex.uv.y,vertex.color.x,vertex.color.y,vertex.color.z,vertex.color.w,
                              vertex.normal.x,vertex.normal.y,vertex.normal.z,vertex.normal.w]
                try require(values.allSatisfy(\.isFinite), "\(label) draw \(index): nonfinite GPU input")
                try require(vertex.position.w > 0, "\(label) draw \(index): behind camera")
            }
            for texture in [draw.texture, draw.secondaryTexture].compactMap({ $0 }) {
                try require(FileManager.default.fileExists(atPath: root.appendingPathComponent(texture).path), "\(label): missing native texture \(texture)")
            }
        }
    }
    static func main() {
        do { try run() }
        catch {
            FileHandle.standardError.write(Data("Native scene check failed: \(error)\n".utf8))
            exit(1)
        }
    }
    static func run() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let geometry = try PortraitRhythmNativeGeometry(assetRoot: root)
        let taps = (0..<4).map { PortraitRhythmChartNote(id: $0, lane: $0, time: 2, end: 2, kind: "tap") }
        let holds = [PortraitRhythmChartNote(id: 4, lane: 0, time: 5, end: 8, kind: "hold"), PortraitRhythmChartNote(id: 5, lane: 3, time: 5, end: 8, kind: "hold")]
        try geometry.configure(config(taps + holds))
        for (width, height) in [(390.0,844.0),(430.0,932.0),(768.0,1024.0)] {
            let track = try geometry.projection(width: width, height: height)
            let before = frame(1.8), background = geometry.background(frame: before, track: track), highway = geometry.trackDraws(frame: before, track: track)
            try require(!background.isEmpty && !highway.isEmpty, "background and highway must draw")
            try validate(background + highway, root: root, label: "track \(width)x\(height)")
            let bodies = geometry.noteDraws(frame: before, track: track).filter { $0.shader == .matcap }
            try require(bodies.count == 4, "four simultaneous chart lanes must remain four visible notes")
            let centers = bodies.map { draw in draw.vertices.reduce(0.0) { $0 + Double($1.position.x/$1.position.w) } / Double(draw.vertices.count) }
            for index in 1..<4 { try require(centers[index] - centers[index-1] > 0.2, "adjacent lanes cannot collapse") }
            try validate(geometry.noteDraws(frame: before, track: track), root: root, label: "four taps")

            let hit = taps.map { PortraitRhythmNoteState(id: $0.id, state: "hit", hitTime: 2, completedAt: 2, result: "perfect") }
            let fading = geometry.noteDraws(frame: frame(2.05, states: hit), track: track).filter { $0.shader == .matcap }
            try require(fading.count == 4, "hit feedback keeps note geometry during the authored fade")
            try require(fading.allSatisfy { !$0.vertices.isEmpty && $0.vertices.allSatisfy { $0.color.w > 0 && $0.color.w < 1 } }, "hit feedback must use fractional alpha")
            try require(geometry.noteDraws(frame: frame(2.31, states: hit), track: track).isEmpty, "completed taps disappear after the source fade duration")
            let missed = taps.map { PortraitRhythmNoteState(id: $0.id, state: "missed", hitTime: nil, completedAt: 2, result: "miss") }
            try require(geometry.noteDraws(frame: frame(2.01, states: missed), track: track).isEmpty, "missed notes must not remain visible")

            let held = holds.map { PortraitRhythmNoteState(id: $0.id, state: "holding", hitTime: 5, completedAt: nil, result: "perfect") }
            let active = geometry.noteDraws(frame: frame(5.5, states: held), track: track)
            try require(active.filter { $0.shader == .matcap }.count == 2, "both outer-lane holds remain visible while held")
            try require(active.filter { $0.shader == .matcap }.allSatisfy { $0.material.y == 1 }, "held notes use the original solid-color state")
            try validate(active, root: root, label: "active holds")
            let released = holds.map { PortraitRhythmNoteState(id: $0.id, state: "hit", hitTime: 5, completedAt: 8, result: "perfect") }
            let tail = geometry.noteDraws(frame: frame(8.1, states: released), track: track)
            try require(tail.filter { $0.shader == .matcap }.count == 2, "hold tails show completion feedback")
            try validate(tail, root: root, label: "hold tail fade")
            try require(geometry.noteDraws(frame: frame(8.35, states: released), track: track).isEmpty, "completed hold tails expire")
        }

        let replayNotes = [PortraitRhythmChartNote(id: 99, lane: 2, time: 1, end: 1, kind: "tap")]
        try geometry.configure(config(replayNotes, generation: 2))
        let replayTrack = try geometry.projection(width: 390, height: 844)
        try require(geometry.noteDraws(frame: frame(0.9, generation: 2), track: replayTrack).filter { $0.shader == .matcap }.count == 1,
                    "reconfiguration must discard the previous note layout")

        let invalid: [[PortraitRhythmChartNote]] = [[], [taps[0],taps[0]],
            [PortraitRhythmChartNote(id: 0, lane: 4, time: 1, end: 1, kind: "tap")],
            [PortraitRhythmChartNote(id: 0, lane: -1, time: 1, end: 1, kind: "tap")],
            [PortraitRhythmChartNote(id: 0, lane: 0, time: 1, end: 1, kind: "switch-hold")],
            [PortraitRhythmChartNote(id: 0, lane: 0, time: .nan, end: 1, kind: "tap")],
            [PortraitRhythmChartNote(id: 0, lane: 0, time: -1, end: 1, kind: "tap")],
            [PortraitRhythmChartNote(id: 0, lane: 0, time: 2, end: 1, kind: "hold")]]
        for notes in invalid {
            do { try geometry.configure(config(notes)); throw Failure(description: "malformed chart accepted") }
            catch is PortraitRhythmMetalError { checks += 1 }
        }
        do { _ = try PortraitRhythmNativeGeometry(assetRoot: root.appendingPathComponent("missing-resource-test")); throw Failure(description: "missing assets accepted") }
        catch is Failure { throw Failure(description: "missing assets accepted") }
        catch { checks += 1 }
        print("Native Swift scene checks passed: \(checks) assertions; actual assets, four lanes, taps/holds, fade, replay reset, malformed chart rejection.")
    }
}
