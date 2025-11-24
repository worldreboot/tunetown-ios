import SwiftUI
import OpenGLES
import GLKit
import UIKit

class OpenGLESViewController: UIViewController {
    private var context: EAGLContext?
    private var displayLink: CADisplayLink?
    private var engine: RhythmGameEngineBridge?
    private var audioTime: Double = 0.0
    private var lastFrameTime: CFTimeInterval = 0.0
    
    var onEventsReceived: (([JudgementEvent]) -> Void)?
    var onAccuracyUpdate: ((Float) -> Void)?
    var onFinished: ((Bool) -> Void)?
    
    func setEngine(_ engine: RhythmGameEngineBridge) {
        self.engine = engine
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupOpenGL()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startDisplayLink()
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopDisplayLink()
    }
    
    func updateAudioTime(_ time: Double) {
        audioTime = time
    }
    
    private func setupOpenGL() {
        context = EAGLContext(api: .openGLES2)
        
        guard let context = context else {
            print("Failed to create OpenGL ES context")
            return
        }
        
        EAGLContext.setCurrent(context)
        
        guard let view = self.view as? GLKView else {
            return
        }
        
        view.context = context
        view.drawableDepthFormat = .format24
        view.enableSetNeedsDisplay = false
    }
    
    private func startDisplayLink() {
        displayLink = CADisplayLink(target: self, selector: #selector(update))
        displayLink?.add(to: .main, forMode: .common)
        lastFrameTime = CACurrentMediaTime()
    }
    
    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }
    
    @objc private func update() {
        guard let view = self.view as? GLKView,
              let context = context,
              EAGLContext.setCurrent(context) else {
            return
        }
        
        // Ensure OpenGL context is current before any GL operations
        EAGLContext.setCurrent(context)
        
        let currentTime = CACurrentMediaTime()
        let deltaTime = currentTime - lastFrameTime
        lastFrameTime = currentTime
        
        // Update audio time (you should replace this with actual audio playback time)
        audioTime += deltaTime
        
        // Update and render
        engine?.update(withAudioTimeSeconds: audioTime)
        engine?.render()
        
        // Poll events and update callbacks
        if let events = engine?.pollEvents(), !events.isEmpty {
            let swiftEvents = events.map { bridgeEvent in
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
            onEventsReceived?(swiftEvents)
        }
        
        if let accuracy = engine?.getAverageAccuracy() {
            onAccuracyUpdate?(accuracy)
        }
        
        if let finished = engine?.isFinished() {
            onFinished?(finished)
        }
        
        view.display()
    }
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches, action: 0)
    }
    
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches, action: 2)
    }
    
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches, action: 1)
    }
    
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches, action: 1)
    }
    
    private func handleTouches(_ touches: Set<UITouch>, action: Int) {
        guard let view = self.view, let engine = engine else { return }
        let time = CACurrentMediaTime()
        
        for touch in touches {
            let location = touch.location(in: view)
            let pointerId = touch.hash
            engine.onInput(
                withAction: Int32(action),
                pointerId: Int32(pointerId),
                x: Float(location.x * UIScreen.main.scale),
                y: Float(location.y * UIScreen.main.scale),
                timeSeconds: time
            )
        }
    }
    
    deinit {
        stopDisplayLink()
        EAGLContext.setCurrent(nil)
    }
}

struct OpenGLESView: UIViewControllerRepresentable {
    @ObservedObject var engine: RhythmGameEngine
    var onEventsReceived: (([JudgementEvent]) -> Void)?
    var onAccuracyUpdate: ((Float) -> Void)?
    var onFinished: ((Bool) -> Void)?
    
    func makeUIViewController(context: Context) -> OpenGLESViewController {
        let viewController = OpenGLESViewController()
        viewController.view = GLKView(frame: .zero)
        
        // Set the engine bridge
        viewController.setEngine(engine.bridge)
        
        // Set up callbacks
        viewController.onEventsReceived = { events in
            onEventsReceived?(events)
            // Also update the engine's events
            DispatchQueue.main.async {
                engine.events = events
            }
        }
        viewController.onAccuracyUpdate = { accuracy in
            onAccuracyUpdate?(accuracy)
            DispatchQueue.main.async {
                engine.averageAccuracy = accuracy
            }
        }
        viewController.onFinished = { finished in
            onFinished?(finished)
            DispatchQueue.main.async {
                engine.isFinished = finished
            }
        }
        
        return viewController
    }
    
    func updateUIViewController(_ uiViewController: OpenGLESViewController, context: Context) {
        // Update the engine reference if needed
        uiViewController.setEngine(engine.bridge)
    }
}

