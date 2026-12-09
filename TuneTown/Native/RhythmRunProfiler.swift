import Foundation
import os
import QuartzCore
import UIKit

/// Frame-timing profiler for rhythm runs, on only in the xtool development build
/// (bundle id contains "xtooldev"). Writes to the unified log, category
/// "RhythmPerf", so a run can be profiled from a connected computer:
///
///     idevicesyslog -m RhythmPerf
///
/// Every 2 seconds it logs a window summary; when the run ends it logs the run
/// report (percentiles over every frame of the run).
final class RhythmRunProfiler {
    static let shared: RhythmRunProfiler? =
        (Bundle.main.bundleIdentifier ?? "").contains("xtooldev") ? RhythmRunProfiler() : nil

    private let log = Logger(subsystem: "TuneTown", category: "RhythmPerf")
    private let gpuLock = NSLock()
    private var gpuPending: [Double] = []

    private struct Frame { var interval: Double; var session: Double; var render: Double; var drawn: Bool; var combo: Int }
    private var running = false
    private var runFrames: [Frame] = [], windowFrames: [Frame] = []
    private var runGPU: [Double] = [], windowGPU: [Double] = []
    private var runInput: [Double] = [], windowInput: [Double] = []
    private var lastFrameStart: CFTimeInterval?
    private var windowStart: CFTimeInterval = 0, runStart: CFTimeInterval = 0
    private var maxVertices = 0, windowMaxVertices = 0
    private var startThermal = ProcessInfo.ThermalState.nominal
    private var targetInterval = 1.0 / 60

    private init() {}

    // MARK: Recording (main thread except recordGPU)

    func frameStarted(state: String, preferredFPS: Int) -> CFTimeInterval {
        let now = CACurrentMediaTime()
        if state == "running" {
            if !running { begin(now: now, preferredFPS: preferredFPS) }
        } else {
            if running && state != "paused" { end(now: now, reason: state) }
            lastFrameStart = nil // paused or between runs: don't count the gap as a frame
        }
        return now
    }

    func frameFinished(start: CFTimeInterval, sessionEnd: CFTimeInterval, drawn: Bool, combo: Int, vertices: Int) {
        guard running else { return }
        let end = CACurrentMediaTime()
        let interval = lastFrameStart.map { start - $0 } ?? targetInterval
        lastFrameStart = start
        let frame = Frame(interval: interval * 1000, session: (sessionEnd - start) * 1000, render: (end - sessionEnd) * 1000, drawn: drawn, combo: combo)
        runFrames.append(frame); windowFrames.append(frame)
        maxVertices = max(maxVertices, vertices); windowMaxVertices = max(windowMaxVertices, vertices)
        drainGPU()
        if end - windowStart >= 2 { logWindow(now: end) }
    }

    /// Called from Metal's completion handler thread.
    func recordGPU(milliseconds: Double) {
        guard milliseconds.isFinite, milliseconds >= 0 else { return }
        gpuLock.lock(); gpuPending.append(milliseconds); gpuLock.unlock()
    }

    /// Time from the touch's own timestamp to the frame that processed it.
    func recordInput(milliseconds: Double) {
        guard running, milliseconds.isFinite else { return }
        runInput.append(milliseconds); windowInput.append(milliseconds)
    }

    // MARK: Reporting

    private func begin(now: CFTimeInterval, preferredFPS: Int) {
        running = true
        runFrames.removeAll(keepingCapacity: true); windowFrames.removeAll(keepingCapacity: true)
        runGPU.removeAll(keepingCapacity: true); windowGPU.removeAll(keepingCapacity: true)
        runInput.removeAll(keepingCapacity: true); windowInput.removeAll(keepingCapacity: true)
        gpuLock.lock(); gpuPending.removeAll(); gpuLock.unlock()
        maxVertices = 0; windowMaxVertices = 0
        lastFrameStart = nil; windowStart = now; runStart = now
        targetInterval = 1.0 / Double(max(1, preferredFPS))
        startThermal = ProcessInfo.processInfo.thermalState
        let device = UIDevice.current
        log.notice("[RhythmPerf] run start device=\(Self.model(), privacy: .public) iOS=\(device.systemVersion, privacy: .public) screenMaxFPS=\(UIScreen.main.maximumFramesPerSecond) targetFPS=\(preferredFPS) thermal=\(Self.name(self.startThermal), privacy: .public) lowPower=\(ProcessInfo.processInfo.isLowPowerModeEnabled) memMB=\(Self.memoryMB(), format: .fixed(precision: 0))")
    }

    private func end(now: CFTimeInterval, reason: String) {
        drainGPU()
        if !windowFrames.isEmpty { logWindow(now: now) }
        running = false
        let s = Self.summary(runFrames, gpu: runGPU, input: runInput, target: targetInterval * 1000)
        log.notice("[RhythmPerf] RUN \(reason, privacy: .public) seconds=\(now - self.runStart, format: .fixed(precision: 1)) frames=\(self.runFrames.count) \(s, privacy: .public) maxVerts=\(self.maxVertices) thermal=\(Self.name(self.startThermal), privacy: .public)->\(Self.name(ProcessInfo.processInfo.thermalState), privacy: .public) memMB=\(Self.memoryMB(), format: .fixed(precision: 0))")
        // Hitches: the longest frames and what the combo was, to correlate with VFX tiers.
        let worst = runFrames.enumerated().sorted { $0.element.interval > $1.element.interval }.prefix(8)
            .map { String(format: "%.1fms@%.1fs(c%d,cpu%.1f+%.1f)", $0.element.interval, Double($0.offset) * self.targetInterval, $0.element.combo, $0.element.session, $0.element.render) }
        log.notice("[RhythmPerf] RUN worst frames: \(worst.joined(separator: " "), privacy: .public)")
    }

    private func logWindow(now: CFTimeInterval) {
        let seconds = now - windowStart
        let s = Self.summary(windowFrames, gpu: windowGPU, input: windowInput, target: targetInterval * 1000)
        let combo = windowFrames.last?.combo ?? 0
        log.notice("[RhythmPerf] t=\(now - self.runStart, format: .fixed(precision: 1)) fps=\(Double(self.windowFrames.count) / max(0.001, seconds), format: .fixed(precision: 1)) combo=\(combo) \(s, privacy: .public) verts=\(self.windowMaxVertices) thermal=\(Self.name(ProcessInfo.processInfo.thermalState), privacy: .public)")
        windowFrames.removeAll(keepingCapacity: true); windowGPU.removeAll(keepingCapacity: true); windowInput.removeAll(keepingCapacity: true)
        windowMaxVertices = 0; windowStart = now
    }

    private func drainGPU() {
        gpuLock.lock(); let pending = gpuPending; gpuPending.removeAll(keepingCapacity: true); gpuLock.unlock()
        runGPU += pending; windowGPU += pending
    }

    private static func summary(_ frames: [Frame], gpu: [Double], input: [Double], target: Double) -> String {
        let intervals = frames.map(\.interval), cpu = frames.map { $0.session + $0.render }
        let late = intervals.filter { $0 > target * 1.5 }.count, skipped = frames.filter { !$0.drawn }.count
        return String(format: "interval p50=%.1f p95=%.1f p99=%.1f max=%.1f late=%d skipped=%d | cpu p50=%.2f p95=%.2f max=%.2f (session p95=%.2f render p95=%.2f) | gpu p50=%.2f p95=%.2f max=%.2f | input n=%d p50=%.1f p95=%.1f max=%.1f",
                      pct(intervals, 50), pct(intervals, 95), pct(intervals, 99), intervals.max() ?? 0, late, skipped,
                      pct(cpu, 50), pct(cpu, 95), cpu.max() ?? 0, pct(frames.map(\.session), 95), pct(frames.map(\.render), 95),
                      pct(gpu, 50), pct(gpu, 95), gpu.max() ?? 0,
                      input.count, pct(input, 50), pct(input, 95), input.max() ?? 0)
    }

    private static func pct(_ values: [Double], _ p: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, Int((p / 100) * Double(sorted.count - 1) + 0.5))]
    }

    private static func name(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }

    private static func model() -> String {
        var info = utsname(); uname(&info)
        return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
    }

    private static func memoryMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }
}
