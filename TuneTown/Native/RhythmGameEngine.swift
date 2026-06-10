import Foundation

enum JudgementType: Int {
    case perfect = 4
    case great = 3
    case good = 2
    case okay = 1
    case miss = 0
}

enum SwipeDirection: Int {
    case none = 0
    case up = 1
    case down = 2
    case left = 3
    case right = 4
}

struct JudgementEvent {
    let type: JudgementType
    let lane: Int
    let noteTimeSeconds: Double
    let inputTimeSeconds: Double
    let deltaSeconds: Double
    let coverage: Float
    let detectedDirection: SwipeDirection
}

enum NoteType: Int {
    case tap = 0
    case hold = 1
    case swipe = 2
}

struct ChartNote {
    let timeSeconds: Double
    let lane: Int
    let type: NoteType
    let durationSeconds: Double
    let swipeDirection: SwipeDirection
}
