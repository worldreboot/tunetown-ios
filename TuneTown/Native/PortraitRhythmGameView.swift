import AVFoundation
import SwiftUI
import UIKit
import MetalKit

extension PortraitRhythmVisualJudgment {
    static func result(_ value: JudgementType) -> String {
        switch value {
        case .perfect: return "perfect"
        case .great: return "great"
        case .good, .okay: return "good"
        case .miss: return "miss"
        }
    }
}

extension PortraitRhythmFrame {
    static func state(_ value: RhythmSessionState) -> String {
        switch value {
        case .idle: return "idle"
        case .prepared: return "prepared"
        case .countdown: return "countdown"
        case .running: return "running"
        case .paused: return "paused"
        case .finished: return "finished"
        case .failed: return "failed"
        }
    }
}

enum PortraitRhythmTouchGeometry {
    static func normalizedX(_ x: CGFloat, width: CGFloat, perfectWidthFraction: CGFloat) -> Float {
        // Source perspective narrows the highway at the Perfect line. Read
        // its immutable exported width from the same configured camera settings.
        Float(min(1, max(0, (x / max(1, width) - 0.5) / perfectWidthFraction + 0.5)))
    }

    /// UITouch.timestamp and AVAudioTime host time share the system uptime
    /// clock. Preserve the event's time rather than the delivery-frame time.
    static func hostTime(timestamp: TimeInterval) -> UInt64 {
        AVAudioTime.hostTime(forSeconds: max(0, timestamp))
    }
}

struct PortraitRhythmNativeLayout: Decodable {
    let perfectWidthFraction: Double
    var isValid: Bool { perfectWidthFraction.isFinite && (0.5...1.0).contains(perfectWidthFraction) }
}

struct PortraitRhythmGameView: UIViewRepresentable {
    let session: MetalRhythmSession
    let title: String
    let artist: String
    let bpm: Double?
    let color: String?
    var onRendererReady: (Bool) -> Void
    var onRendererFailure: (String) -> Void
    var onRunCompleted: (RhythmRunSummary) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> PortraitRhythmNativeSurface {
        let surface = PortraitRhythmNativeSurface(session: session)
        context.coordinator.attach(surface)
        return surface
    }

    func updateUIView(_ uiView: PortraitRhythmNativeSurface, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ uiView: PortraitRhythmNativeSurface, coordinator: Coordinator) {
        coordinator.dispose()
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        var parent: PortraitRhythmGameView
        private weak var surface: PortraitRhythmNativeSurface?
        private var renderer: PortraitRhythmMetalRenderer?
        private var failed = false
        private var generation = -1
        private var sequence = 0
        private var acknowledgedJudgment = 0
        private var readyGeneration = -1
        private var laneEdgesSize = CGSize.zero

        init(parent: PortraitRhythmGameView) { self.parent = parent }

        func attach(_ surface: PortraitRhythmNativeSurface) {
            self.surface = surface
            guard let device = surface.metalView.device else {
                fail("This device could not start the rhythm graphics.")
                return
            }
            guard let root = Bundle.main.resourceURL?.appendingPathComponent("RhythmNative", isDirectory: true),
                  let layoutData = try? Data(contentsOf: root.appendingPathComponent("native-layout.json")),
                  let layout = try? JSONDecoder().decode(PortraitRhythmNativeLayout.self, from: layoutData), layout.isValid else {
                fail("The rhythm game files are missing. Reinstall this build and try again.")
                return
            }
            surface.configure(layout: layout)
            // Decode configured meshes/textures and compile Metal while SwiftUI
            // continues to show the preparation view. No browser or JS runtime.
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                do {
                    let renderer = try PortraitRhythmMetalRenderer(device: device, assetRoot: root)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, !self.failed, let surface = self.surface else { return }
                        self.renderer = renderer
                        surface.metalView.delegate = self
                        surface.metalView.isPaused = false
                    }
                } catch {
#if DEBUG
                    print("PortraitRhythm native preparation failed: \(error.localizedDescription)")
#endif
                    DispatchQueue.main.async { [weak self] in
                        self?.fail("The native rhythm graphics could not load. Try again.")
                    }
                }
            }
        }

        func dispose() {
            failed = true
            surface?.metalView.isPaused = true
            surface?.metalView.delegate = nil
            renderer = nil
            parent.session.stop()
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            // Projection is derived from the current drawable in draw(frame:in:).
        }

        func draw(in view: MTKView) {
            guard !failed, let renderer, view.bounds.width > 0, view.bounds.height > 0 else { return }
            let profiler = RhythmRunProfiler.shared
            let profileStart = profiler?.frameStarted(state: PortraitRhythmFrame.state(parent.session.snapshot().state), preferredFPS: view.preferredFramesPerSecond)
            do {
                if generation != parent.session.portraitRhythmGeneration {
                    generation = parent.session.portraitRhythmGeneration
                    sequence = 0
                    acknowledgedJudgment = 0
                    readyGeneration = -1
                    try renderer.configure(parent.session.portraitRhythmConfiguration(
                        title: parent.title, artist: parent.artist, bpm: parent.bpm, color: parent.color))
                }
                if view.drawableSize != laneEdgesSize, view.drawableSize.width > 0, view.drawableSize.height > 0 {
                    laneEdgesSize = view.drawableSize
                    surface?.laneEdges = try renderer.laneEdges(drawableSize: view.drawableSize)
                }
                sequence += 1
                let frame = parent.session.advancePortraitRhythmFrame(sequence: sequence, afterJudgmentID: acknowledgedJudgment)
                if case let .failed(message) = parent.session.snapshot().state {
                    fail(message)
                    return
                }
                let sessionEnd = CACurrentMediaTime()
                let drawn = try renderer.draw(frame: frame, in: view)
                if let profiler, let profileStart {
                    profiler.frameFinished(start: profileStart, sessionEnd: sessionEnd, drawn: drawn, combo: frame.combo, vertices: renderer.lastVertexCount)
                }
                guard drawn else { return }
                acknowledgedJudgment = max(acknowledgedJudgment, frame.judgments.last?.id ?? 0)
                if readyGeneration != generation {
                    readyGeneration = generation
                    let preparedGeneration = generation
                    DispatchQueue.main.async { [weak self] in
                        guard let self, !self.failed, self.generation == preparedGeneration,
                              self.parent.session.portraitRhythmGeneration == preparedGeneration else { return }
                        self.parent.onRendererReady(true)
                    }
                }
                if let summary = parent.session.pollCompletedRun() { parent.onRunCompleted(summary) }
            } catch {
#if DEBUG
                print("PortraitRhythm native draw failed: \(error.localizedDescription)")
#endif
                fail("The native rhythm renderer stopped. Try again to start a new run.")
            }
        }

        private func fail(_ message: String) {
            guard !failed else { return }
            failed = true
            surface?.metalView.isPaused = true
            parent.session.stop()
            DispatchQueue.main.async { [weak self] in
                self?.parent.onRendererReady(false)
                self?.parent.onRendererFailure(message)
            }
        }
    }
}

final class PortraitRhythmNativeSurface: UIView {
    let metalView: MTKView
    private let touchSurface: PortraitRhythmTouchSurface

    init(session: MetalRhythmSession) {
        let device = MTLCreateSystemDefaultDevice()
        metalView = MTKView(frame: .zero, device: device)
        touchSurface = PortraitRhythmTouchSurface(session: session)
        super.init(frame: .zero)
        backgroundColor = .black
        metalView.colorPixelFormat = .bgra8Unorm
        metalView.depthStencilPixelFormat = .depth32Float
        metalView.sampleCount = device?.supportsTextureSampleCount(4) == true ? 4 : 1
        metalView.clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        metalView.preferredFramesPerSecond = min(60, UIScreen.main.maximumFramesPerSecond)
        metalView.enableSetNeedsDisplay = false
        metalView.isPaused = true
        metalView.isOpaque = true
        metalView.isUserInteractionEnabled = false
        for view in [metalView, touchSurface] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
                view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor)
            ])
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func configure(layout: PortraitRhythmNativeLayout) {
        touchSurface.laneEdges = RhythmLaneEdges(perfectWidthFraction: Float(layout.perfectWidthFraction))
    }

    /// Perspective-correct highway edges once the renderer knows the drawable size.
    var laneEdges: RhythmLaneEdges {
        get { touchSurface.laneEdges }
        set { touchSurface.laneEdges = newValue }
    }
}

private final class PortraitRhythmTouchSurface: UIView {
    private weak var session: MetalRhythmSession?
    private var pointers: [UITouch: Int] = [:]
    private var nextPointer = 0
    var laneEdges = RhythmLaneEdges(perfectWidthFraction: 1)

    init(session: MetalRhythmSession) {
        self.session = session
        super.init(frame: .zero)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        accessibilityLabel = "Four rhythm lanes"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches, phase: .down) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches, phase: .move) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches, phase: .up) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { send(touches, phase: .cancel) }

    private func send(_ touches: Set<UITouch>, phase: RhythmInputPhase) {
        guard let session else { return }
        for touch in touches {
            if phase == .down { pointers[touch] = nextPointer; nextPointer += 1 }
            guard let pointer = pointers[touch] else { continue }
            let point = touch.location(in: self)
            let xFraction = Float(point.x / max(1, bounds.width)), yFraction = Float(point.y / max(1, bounds.height))
            // x is the lane coordinate across the highway at the touch's height, as 0...1.
            session.queueInput(RhythmInputEvent(phase: phase, pointerId: pointer,
                x: laneEdges.lanePosition(x: xFraction, y: yFraction) / 4,
                y: yFraction, hostTime: PortraitRhythmTouchGeometry.hostTime(timestamp: touch.timestamp)))
            if phase == .up || phase == .cancel { pointers.removeValue(forKey: touch) }
        }
    }
}
