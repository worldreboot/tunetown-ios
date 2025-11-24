import SwiftUI

struct RhythmGameNativeView: View {
    @StateObject private var engine: RhythmGameEngine
    @State private var accuracy: Float = 0.0
    @State private var isFinished: Bool = false
    @State private var recentEvents: [JudgementEvent] = []
    
    init(width: Int = 375, height: Int = 812) {
        print("🎮 [RhythmGameNativeView] init called with width=\(width), height=\(height)")
        _engine = StateObject(wrappedValue: RhythmGameEngine(width: width, height: height))
        print("🎮 [RhythmGameNativeView] Engine created successfully")
    }
    
    var body: some View {
        ZStack {
            // OpenGL ES rendering view
            OpenGLESView(
                engine: engine,
                onEventsReceived: { events in
                    recentEvents = events
                    // Handle judgement events (e.g., show feedback, update score)
                    for event in events {
                        print("Judgement: \(event.type), Lane: \(event.lane), Coverage: \(event.coverage)")
                    }
                },
                onAccuracyUpdate: { newAccuracy in
                    accuracy = newAccuracy
                },
                onFinished: { finished in
                    isFinished = finished
                }
            )
            .edgesIgnoringSafeArea(.all)
            
            // UI Overlay
            VStack {
                HStack {
                    VStack(alignment: .leading) {
                        Text("Accuracy: \(Int(accuracy))%")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.black.opacity(0.5))
                            .cornerRadius(8)
                        
                        if isFinished {
                            Text("Game Finished!")
                                .font(.title)
                                .foregroundColor(.white)
                                .padding()
                                .background(Color.green.opacity(0.7))
                                .cornerRadius(8)
                        }
                    }
                    Spacer()
                }
                .padding()
                
                Spacer()
                
                // Recent judgements display
                if !recentEvents.isEmpty {
                    HStack {
                        ForEach(Array(recentEvents.prefix(3).enumerated()), id: \.offset) { index, event in
                            Text(judgementText(event.type))
                                .font(.caption)
                                .foregroundColor(judgementColor(event.type))
                                .padding(8)
                                .background(Color.black.opacity(0.7))
                                .cornerRadius(4)
                        }
                    }
                    .padding()
                }
            }
        }
        .onAppear {
            print("🎮 [RhythmGameNativeView] onAppear called")
            setupDefaultChart()
            print("🎮 [RhythmGameNativeView] Chart setup complete, starting engine...")
            engine.start()
            print("🎮 [RhythmGameNativeView] Engine started")
        }
    }
    
    private func setupDefaultChart() {
        print("🎮 [RhythmGameNativeView] setupDefaultChart called")
        // Example chart - replace with your actual chart data
        let notes: [ChartNote] = [
            ChartNote(timeSeconds: 1.0, lane: 0, type: .tap, durationSeconds: 0.0, swipeDirection: .none),
            ChartNote(timeSeconds: 1.4, lane: 1, type: .tap, durationSeconds: 0.0, swipeDirection: .none),
            ChartNote(timeSeconds: 1.8, lane: 2, type: .tap, durationSeconds: 0.0, swipeDirection: .none),
            ChartNote(timeSeconds: 2.2, lane: 0, type: .hold, durationSeconds: 0.8, swipeDirection: .none),
            ChartNote(timeSeconds: 2.6, lane: 1, type: .swipe, durationSeconds: 0.0, swipeDirection: .up),
            ChartNote(timeSeconds: 3.0, lane: 2, type: .tap, durationSeconds: 0.0, swipeDirection: .none),
        ]
        print("🎮 [RhythmGameNativeView] Setting chart with \(notes.count) notes")
        engine.setChart(notes: notes)
        print("🎮 [RhythmGameNativeView] Setting options with travelTimeSeconds=2.2")
        engine.setOptions(travelTimeSeconds: 2.2)
        print("🎮 [RhythmGameNativeView] Chart and options set successfully")
    }
    
    private func judgementText(_ type: JudgementType) -> String {
        switch type {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .good: return "GOOD"
        case .okay: return "OKAY"
        case .miss: return "MISS"
        }
    }
    
    private func judgementColor(_ type: JudgementType) -> Color {
        switch type {
        case .perfect: return .yellow
        case .great: return .green
        case .good: return .blue
        case .okay: return .orange
        case .miss: return .red
        }
    }
}

struct RhythmGameNativeView_Previews: PreviewProvider {
    static var previews: some View {
        RhythmGameNativeView()
    }
}

