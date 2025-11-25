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
    var lastEngineSize: (width: Int, height: Int) = (0, 0)
    var shouldUpdateEngine: Bool = false // Flag to control when engine updates
    
    var onEventsReceived: (([JudgementEvent]) -> Void)?
    var onAccuracyUpdate: ((Float) -> Void)?
    var onFinished: ((Bool) -> Void)?
    var audioTimeProvider: (() -> Double)? = nil // Optional closure to get current audio playback time
    
    func setEngine(_ engine: RhythmGameEngineBridge) {
        // Only log if engine is actually changing
        if self.engine !== engine {
            print("🎮 [OpenGLESViewController] setEngine called - engine reference changed")
            self.engine = engine
        }
        // Don't log every time - this gets called frequently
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
            if frameCount == 0 {
                print("⚠️ [OpenGLESViewController] update() called but context not ready (frame #\(frameCount))")
            }
            return
        }
        
        if frameCount == 0 {
            print("🎮 [OpenGLESViewController] First frame - context is ready, engine: \(engine != nil ? "set" : "nil")")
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
        
        // Only update audio time and engine if game has started
        if shouldUpdateEngine {
            // Use audio time provider if available (actual playback), otherwise simulate
            if let provider = audioTimeProvider {
                let currentAudioTime = provider()
                audioTime = currentAudioTime
            } else {
                // Fallback: simulate audio time (for testing or when no audio is available)
                audioTime += deltaTime
            }
            
            // Update and render
            if frameCount == 1 {
                print("🎮 [OpenGLESViewController] First render - calling engine.update() and engine.render()")
            }
            engine?.update(withAudioTimeSeconds: audioTime)
        } else {
            // Reset audio time when game hasn't started yet
            audioTime = 0.0
        }
        
        // Always render (to show static frame during countdown)
        engine?.render()
        
        // Log periodically
        if frameCount <= 10 || frameCount % 300 == 0 {
            print("🎮 [OpenGLESViewController] Frame #\(frameCount), audioTime=\(String(format: "%.2f", audioTime)), engine: \(engine != nil ? "present" : "nil")")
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
    var shouldUpdateEngine: Bool = false
    var onEventsReceived: (([JudgementEvent]) -> Void)?
    var onAccuracyUpdate: ((Float) -> Void)?
    var onFinished: ((Bool) -> Void)?
    var audioTimeProvider: (() -> Double)? = nil // Optional closure to get current audio playback time
    
    func makeUIViewController(context: Context) -> OpenGLESViewController {
        print("🎮 [OpenGLESView] makeUIViewController called")
        let viewController = OpenGLESViewController()
        
        // Don't set the view manually - let the view controller create it in viewDidLoad
        // This ensures viewDidLoad is called properly
        print("🎮 [OpenGLESView] ViewController created, view will be created in viewDidLoad")
        
        // Set the engine bridge
        print("🎮 [OpenGLESView] Setting engine bridge...")
        viewController.setEngine(engine.bridge)
        viewController.shouldUpdateEngine = shouldUpdateEngine
        viewController.audioTimeProvider = audioTimeProvider
        print("🎮 [OpenGLESView] Engine bridge set")
        
        // Set up callbacks
        // Note: We update @Published properties here, which can trigger SwiftUI updates
        // This is intentional for UI updates, but may cause updateUIViewController to be called
        viewController.onEventsReceived = { events in
            onEventsReceived?(events)
            // Update engine's events - this triggers SwiftUI update
            DispatchQueue.main.async {
                engine.events = events
            }
        }
        viewController.onAccuracyUpdate = { accuracy in
            onAccuracyUpdate?(accuracy)
            // Only update if value actually changed to reduce unnecessary updates
            DispatchQueue.main.async {
                if abs(engine.averageAccuracy - accuracy) > 0.1 {
                    engine.averageAccuracy = accuracy
                }
            }
        }
        viewController.onFinished = { finished in
            onFinished?(finished)
            // Only update if value actually changed
            DispatchQueue.main.async {
                if engine.isFinished != finished {
                    engine.isFinished = finished
                }
            }
        }
        
        return viewController
    }
    
    func updateUIViewController(_ uiViewController: OpenGLESViewController, context: Context) {
        // This gets called frequently by SwiftUI - don't log every time
        // Only log on first few calls or when something actually changes
        
        // Ensure view is loaded and OpenGL is set up
        if uiViewController.view.superview == nil {
            print("🎮 [OpenGLESView] View not yet in hierarchy, ensuring setup...")
            _ = uiViewController.view // Force view to load
        }
        
        // Update the engine reference if needed (only logs if it actually changes)
        uiViewController.setEngine(engine.bridge)
        
        // Update the shouldUpdateEngine flag
        uiViewController.shouldUpdateEngine = shouldUpdateEngine
        
        // Update audio time provider
        uiViewController.audioTimeProvider = audioTimeProvider
        
        // Update view size if needed - only if size actually changed
        if let glkView = uiViewController.view as? GLKView {
            let width = Int(glkView.bounds.width * UIScreen.main.scale)
            let height = Int(glkView.bounds.height * UIScreen.main.scale)
            if width > 0 && height > 0 {
                // Only resize if size actually changed
                if uiViewController.lastEngineSize.width != width || uiViewController.lastEngineSize.height != height {
                    print("🎮 [OpenGLESView] Resizing engine to \(width)x\(height)")
                    engine.resize(width: width, height: height)
                    uiViewController.lastEngineSize = (width, height)
                }
            }
        }
    }
}

