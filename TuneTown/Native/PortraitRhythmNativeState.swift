import Foundation

// Typed native presentation snapshots. Metal receives visual state only;
// audio, input timestamps, judgments and rewards remain owned by the session.
struct PortraitRhythmChartNote: Encodable {
    let id: Int
    let lane: Int
    let time: Double
    let end: Double
    let kind: String
}

struct PortraitRhythmChart: Encodable {
    let notes: [PortraitRhythmChartNote]
    let bpm: Double
    let color: String
    let title: String
    let artist: String
    let duration: Double
}

struct PortraitRhythmConfiguration: Encodable {
    let type = "configure"
    let generation: Int
    let laneCount = 4
    let nativeHUD = true
    let chart: PortraitRhythmChart
}

struct PortraitRhythmNoteState: Encodable {
    let id: Int
    let state: String
    let hitTime: Double?
    let completedAt: Double?
    let result: String?
}

struct PortraitRhythmVisualJudgment: Encodable {
    let id: Int
    let noteId: Int
    let lane: Int
    let time: Double
    let result: String
    let delta: Double

}

struct PortraitRhythmFrame: Encodable {
    let type = "frame"
    let generation: Int
    let sequence: Int
    let time: Double
    let state: String
    let countdownText: String?
    let score: Int
    let combo: Int
    let maxCombo: Int
    let accuracy: Float
    let notes: [PortraitRhythmNoteState]
    let judgments: [PortraitRhythmVisualJudgment]
    let held: [Int]
    let eq: [Double]

}
