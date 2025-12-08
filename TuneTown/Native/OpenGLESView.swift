import SwiftUI
import OpenGLES
import GLKit
import UIKit

// MARK: - Weak Proxy for CADisplayLink (prevents retain cycle)
private class DisplayLinkProxy {
    weak var parent: OpenGLESViewController?
    
    init(_ parent: OpenGLESViewController) {
        self.parent = parent
    }
    
    @objc func onTick() {
        parent?.update()
    }
}

class OpenGLESViewController: UIViewController {
    private var context: EAGLContext?
    private var displayLink: CADisplayLink?
    private var displayLinkProxy: DisplayLinkProxy?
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
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        // Handle resizing in the correct lifecycle method
        // This is called when the view's bounds change (rotation, layout updates, etc.)
        guard let view = self.view else { return }
        
        // Use view.contentScaleFactor instead of UIScreen.main.scale
        // This properly handles iPad multitasking and external displays
        let scale = view.contentScaleFactor
        let width = Int(view.bounds.width * scale)
        let height = Int(view.bounds.height * scale)
        
        if width > 0 && height > 0 && (lastEngineSize.width != width || lastEngineSize.height != height) {
            print("🎮 [OpenGLESViewController] Resizing engine to \(width)x\(height)")
            engine?.resize(withWidth: Int32(width), height: Int32(height))
            lastEngineSize = (width, height)
        }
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
        stopDisplayLink() // Safety check - ensure previous link is invalidated
        
        // Use WeakProxy to prevent retain cycle
        let proxy = DisplayLinkProxy(self)
        displayLinkProxy = proxy // Retain the proxy
        
        displayLink = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.onTick))
        displayLink?.add(to: .main, forMode: .common)
        
        // Support 120Hz on ProMotion devices (iPad Pro, iPhone Pro)
        displayLink?.preferredFramesPerSecond = 120
        
        lastFrameTime = CACurrentMediaTime()
    }
    
    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        displayLinkProxy = nil // Release the proxy
    }
    
    @objc func update() {
        guard let view = self.view as? GLKView,
              let context = context else {
            if frameCount == 0 {
                print("⚠️ [OpenGLESViewController] update() called but context not ready (frame #\(frameCount))")
            }
            return
        }
        
        // Optimization: Only set context if it's not already current
        // This avoids unnecessary context switching overhead (60-120 times per second)
        if EAGLContext.current() != context {
            guard EAGLContext.setCurrent(context) else {
                if frameCount == 0 {
                    print("⚠️ [OpenGLESViewController] Failed to set context (frame #\(frameCount))")
                }
                return
            }
        }
        
        if frameCount == 0 {
            print("🎮 [OpenGLESViewController] First frame - context is ready, engine: \(engine != nil ? "set" : "nil")")
        }
        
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
            // Use a map to track touches and assign sequential IDs
            let pointerId: Int32
            if action == 0 { // ACTION_DOWN - assign new ID
                // Find an available ID by checking if it's in use
                var candidateId = nextPointerId
                while touchPointerIdMap.values.contains(candidateId) && candidateId < Int32.max {
                    candidateId = (candidateId + 1) % Int32.max
                }
                pointerId = candidateId
                touchPointerIdMap[touch] = pointerId
                nextPointerId = (candidateId + 1) % Int32.max
            } else {
                // For ACTION_UP or ACTION_MOVE, use existing ID or fallback
                pointerId = touchPointerIdMap[touch] ?? 0
            }
            
            // Clean up on ACTION_UP
            if action == 1 { // ACTION_UP
                touchPointerIdMap.removeValue(forKey: touch)
            }
            
            // Note: The C++ engine expects UIKit coordinates (0,0 = top-left)
            // and handles the conversion to OpenGL coordinates internally
            // See RhythmGameEngine.cpp line 723-724 for the conversion
            // Use view.contentScaleFactor instead of UIScreen.main.scale for proper multi-screen support
            let scale = view.contentScaleFactor
            engine.onInput(
                withAction: Int32(action),
                pointerId: pointerId,
                x: Float(location.x * scale),
                y: Float(location.y * scale),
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
        
        // MARK: - Callbacks
        // CADisplayLink runs on Main Thread, so we can update @Published properties directly.
        // No need for DispatchQueue.main.async - it would introduce 1-frame latency for no benefit.
        
        viewController.onEventsReceived = { events in
            // Call the external callback immediately (for score submission, etc.)
            onEventsReceived?(events)
            
            // Direct update - we're already on main thread via CADisplayLink
            // Events array can be large and change frequently, but this is necessary for UI updates
            engine.events = events
        }
        
        viewController.onAccuracyUpdate = { accuracy in
            onAccuracyUpdate?(accuracy)
            // Threshold check prevents trivial UI redraws
            // Direct update - we're already on main thread
            if abs(engine.averageAccuracy - accuracy) > 0.01 {
                engine.averageAccuracy = accuracy
            }
        }
        
        viewController.onFinished = { finished in
            onFinished?(finished)
            // Direct update - we're already on main thread
            if engine.isFinished != finished {
                engine.isFinished = finished
            }
        }
        
        return viewController
    }
    
    func updateUIViewController(_ uiViewController: OpenGLESViewController, context: Context) {
        // Ensure view is loaded and OpenGL is set up
        if uiViewController.view.superview == nil {
            _ = uiViewController.view // Force view to load
        }
        
        // Update the engine reference if needed (only logs if it actually changes)
        uiViewController.setEngine(engine.bridge)
        
        // Update the shouldUpdateEngine flag
        uiViewController.shouldUpdateEngine = shouldUpdateEngine
        
        // Update audio time provider
        uiViewController.audioTimeProvider = audioTimeProvider
        
        // Note: Resize logic has been moved to viewDidLayoutSubviews in OpenGLESViewController
        // This ensures resizing happens at the correct lifecycle point (rotation, layout changes)
        // and is not dependent on SwiftUI's updateUIViewController timing
    }
}

