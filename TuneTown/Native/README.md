# Native Rhythm Game Engine Integration

This directory contains the native C++ rhythm game engine integrated into the iOS codebase.

## Files

- **RhythmGameEngine.h** - C++ header file defining the game engine interface
- **RhythmGameEngine.cpp** - C++ implementation of the rhythm game engine
- **RhythmGameEngineBridge.h** - Objective-C header for bridging C++ to Swift
- **RhythmGameEngineBridge.mm** - Objective-C++ implementation bridging C++ to Swift
- **RhythmGameEngine.swift** - Swift wrapper class for easy integration

## Usage Example

```swift
import SwiftUI

struct RhythmGameView: View {
    @StateObject private var engine = RhythmGameEngine(width: 375, height: 812)
    
    var body: some View {
        // Your game view implementation
        // Use engine to handle game logic
    }
    
    func setupChart() {
        let notes: [ChartNote] = [
            ChartNote(
                timeSeconds: 1.0,
                lane: 0,
                type: .tap,
                durationSeconds: 0.0,
                swipeDirection: .none
            ),
            // Add more notes...
        ]
        engine.setChart(notes: notes)
    }
    
    func handleTouch(_ location: CGPoint, action: Int, pointerId: Int) {
        let time = Date().timeIntervalSince1970
        engine.onInput(
            action: action,
            pointerId: pointerId,
            x: Float(location.x),
            y: Float(location.y),
            timeSeconds: time
        )
    }
    
    func updateGame(audioTime: Double) {
        engine.update(audioTimeSeconds: audioTime)
        // Access engine.events, engine.averageAccuracy, engine.isFinished
    }
}
```

## Integration Notes

- The engine uses OpenGL ES 2.0 for rendering
- You'll need to set up an OpenGL ES context (EAGLContext) to use the render() function
- Input actions: 0 = DOWN, 1 = UP, 2 = MOVE
- The engine expects normalized coordinates and handles aspect ratio internally

