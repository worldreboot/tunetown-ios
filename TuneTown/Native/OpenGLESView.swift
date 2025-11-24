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
    private var frameCount: Int = 0
    private var touchPointerIdMap: [UITouch: Int32] = [:]
    private var nextPointerId: Int32 = 0
    
    var onEventsReceived: (([JudgementEvent]) -> Void)?
    var onAccuracyUpdate: ((Float) -> Void)?
    var onFinished: ((Bool) -> Void)?
    
    func setEngine(_ engine: RhythmGameEngineBridge) {
        print("🎮 [OpenGLESViewController] setEngine called")
        self.engine = engine
        print("🎮 [OpenGLESViewController] Engine set successfully")
    }
    
    override func loadView() {
        print("🎮 [OpenGLESViewController] loadView() called")
        self.view = GLKView(frame: .zero)
        print("🎮 [OpenGLESViewController] GLKView created in loadView()")
    }
    
    override func viewDidLoad() {
        print("🎮 [OpenGLESViewController] viewDidLoad called")
        super.viewDidLoad()
        setupOpenGL()
        print("🎮 [OpenGLESViewController] viewDidLoad completed")
    }
    
    override func viewWillAppear(_ animated: Bool) {
        print("🎮 [OpenGLESViewController] viewWillAppear called (animated=\(animated))")
        super.viewWillAppear(animated)
        startDisplayLink()
        print("🎮 [OpenGLESViewController] viewWillAppear completed, display link started")
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopDisplayLink()
    }
    
    func updateAudioTime(_ time: Double) {
        audioTime = time
    }
    
    private func setupOpenGL() {
        print("🎮 [OpenGLESViewController] setupOpenGL called")
        context = EAGLContext(api: .openGLES2)
        
        guard let context = context else {
            print("❌ [OpenGLESViewController] ERROR: Failed to create OpenGL ES context")
            return
        }
        
        print("🎮 [OpenGLESViewController] OpenGL ES context created successfully")
        EAGLContext.setCurrent(context)
        print("🎮 [OpenGLESViewController] OpenGL ES context set as current")
        
        guard let view = self.view as? GLKView else {
            print("❌ [OpenGLESViewController] ERROR: View is not a GLKView")
            return
        }
        
        print("🎮 [OpenGLESViewController] GLKView found, configuring...")
        view.context = context
        view.drawableDepthFormat = .format24
        view.enableSetNeedsDisplay = false
        print("🎮 [OpenGLESViewController] GLKView configured successfully")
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
            if lastFrameTime == 0 {
                print("⚠️ [OpenGLESViewController] update() called but context not ready (first frame)")
            }
            return
        }
        
        // Ensure OpenGL context is current before any GL operations
        EAGLContext.setCurrent(context)
        
        let currentTime = CACurrentMediaTime()
        let deltaTime = currentTime - lastFrameTime
        lastFrameTime = currentTime
        
        // Log first few frames
        frameCount += 1
        if frameCount <= 3 {
            print("🎮 [OpenGLESViewController] Frame #\(frameCount), deltaTime=\(String(format: "%.4f", deltaTime))")
        }
        
        // Update audio time (you should replace this with actual audio playback time)
        audioTime += deltaTime
        
        // Update and render
        engine?.update(withAudioTimeSeconds: audioTime)
        engine?.render()
        
        // Log periodically
        if frameCount <= 10 || frameCount % 300 == 0 {
            print("🎮 [OpenGLESViewController] Frame #\(frameCount), audioTime=\(String(format: "%.2f", audioTime))")
        }
        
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
            
            // Get or assign a stable pointer ID for this touch
            // Use a map to track touches and assign sequential IDs to avoid Int32 overflow
            let pointerId: Int32
            if action == 0 { // ACTION_DOWN - assign new ID
                pointerId = nextPointerId
                touchPointerIdMap[touch] = pointerId
                nextPointerId = (nextPointerId + 1) % Int32.max // Wrap around to avoid overflow
            } else {
                // For ACTION_UP or ACTION_MOVE, use existing ID or fallback
                pointerId = touchPointerIdMap[touch] ?? 0
            }
            
            // Clean up on ACTION_UP
            if action == 1 { // ACTION_UP
                touchPointerIdMap.removeValue(forKey: touch)
            }
            
            engine.onInput(
                withAction: Int32(action),
                pointerId: pointerId,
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
        print("🎮 [OpenGLESView] makeUIViewController called")
        let viewController = OpenGLESViewController()
        
        // Don't set the view manually - let the view controller create it in viewDidLoad
        // This ensures viewDidLoad is called properly
        print("🎮 [OpenGLESView] ViewController created, view will be created in viewDidLoad")
        
        // Set the engine bridge
        print("🎮 [OpenGLESView] Setting engine bridge...")
        viewController.setEngine(engine.bridge)
        print("🎮 [OpenGLESView] Engine bridge set")
        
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
        print("🎮 [OpenGLESView] updateUIViewController called")
        
        // Ensure view is loaded and OpenGL is set up
        if uiViewController.view.superview == nil {
            print("🎮 [OpenGLESView] View not yet in hierarchy, ensuring setup...")
            _ = uiViewController.view // Force view to load
        }
        
        // Update the engine reference if needed
        uiViewController.setEngine(engine.bridge)
        print("🎮 [OpenGLESView] Engine bridge updated")
        
        // Update view size if needed
        if let glkView = uiViewController.view as? GLKView {
            let width = Int(glkView.bounds.width * UIScreen.main.scale)
            let height = Int(glkView.bounds.height * UIScreen.main.scale)
            if width > 0 && height > 0 {
                print("🎮 [OpenGLESView] Resizing engine to \(width)x\(height)")
                engine.resize(width: width, height: height)
            }
        }
    }
}

