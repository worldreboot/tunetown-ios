import Foundation
import SwiftUI
import ObjectiveC.runtime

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

class RhythmGameEngine: ObservableObject {
    let bridge: RhythmGameEngineBridge
    
    @Published var averageAccuracy: Float = 0.0
    @Published var isFinished: Bool = false
    @Published var events: [JudgementEvent] = []
    
    init(width: Int, height: Int) {
        print("🎮 [RhythmGameEngine-Swift] init called with width=\(width), height=\(height)")
        self.bridge = RhythmGameEngineBridge(width: Int32(width), height: Int32(height))
        print("🎮 [RhythmGameEngine-Swift] Bridge created successfully")
    }
    
    func resize(width: Int, height: Int) {
        bridge.resize(withWidth: Int32(width), height: Int32(height))
    }
    
    func setChart(notes: [ChartNote]) {
        let times = notes.map { NSNumber(value: $0.timeSeconds) }
        let lanes = notes.map { NSNumber(value: $0.lane) }
        let types = notes.map { NSNumber(value: $0.type.rawValue) }
        let durations = notes.map { NSNumber(value: $0.durationSeconds) }
        let directions = notes.map { NSNumber(value: $0.swipeDirection.rawValue) }
        
        // Call using Objective-C runtime directly
        let selector = NSSelectorFromString("setChartWithTimes:lanes:types:durations:directions:")
        if bridge.responds(to: selector) {
            let method = class_getInstanceMethod(type(of: bridge), selector)!
            typealias SetChartFunc = @convention(c) (AnyObject, Selector, NSArray, NSArray, NSArray, NSArray, NSArray) -> Void
            let implementation = method_getImplementation(method)
            let function = unsafeBitCast(implementation, to: SetChartFunc.self)
            function(bridge, selector, times as NSArray, lanes as NSArray, types as NSArray, durations as NSArray, directions as NSArray)
        }
    }
    
    func setOptions(travelTimeSeconds: Float) {
        let selector = NSSelectorFromString("setOptionsWithTravelTimeSeconds:")
        if bridge.responds(to: selector) {
            let method = class_getInstanceMethod(type(of: bridge), selector)!
            typealias SetOptionsFunc = @convention(c) (AnyObject, Selector, Float) -> Void
            let implementation = method_getImplementation(method)
            let function = unsafeBitCast(implementation, to: SetOptionsFunc.self)
            function(bridge, selector, travelTimeSeconds)
        }
    }
    
    func start() {
        print("🎮 [RhythmGameEngine-Swift] start() called")
        bridge.start()
        print("🎮 [RhythmGameEngine-Swift] start() completed")
    }
    
    func stop() {
        bridge.stop()
    }
    
    func restart() {
        bridge.restart()
    }
    
    func update(audioTimeSeconds: Double) {
        bridge.update(withAudioTimeSeconds: audioTimeSeconds)
        updateState()
    }
    
    func render() {
        bridge.render()
    }
    
    func onInput(action: Int, pointerId: Int, x: Float, y: Float, timeSeconds: Double) {
        bridge.onInput(withAction: Int32(action), pointerId: Int32(pointerId), x: x, y: y, timeSeconds: timeSeconds)
    }
    
    private func updateState() {
        averageAccuracy = bridge.getAverageAccuracy()
        isFinished = bridge.isFinished()
        
        let bridgeEvents = bridge.pollEvents()
        events = bridgeEvents.map { bridgeEvent in
            JudgementEvent(
                type: JudgementType(rawValue: bridgeEvent.type.rawValue) ?? .miss,
                lane: bridgeEvent.lane,
                noteTimeSeconds: bridgeEvent.noteTimeSeconds,
                inputTimeSeconds: bridgeEvent.inputTimeSeconds,
                deltaSeconds: bridgeEvent.deltaSeconds,
                coverage: bridgeEvent.coverage,
                detectedDirection: SwipeDirection(rawValue: bridgeEvent.detectedDirection.rawValue) ?? .none
            )
        }
    }
}

