import AVFoundation
import Accelerate
import Foundation

/// Measured audio adapter for the configured visualizer, not a reconstruction of
/// Wwise's unavailable RTPC filters. Matches visualizer-audio.mjs: 2048 samples,
/// no temporal smoothing, eight logarithmic power bands from 40 Hz to 16 kHz
/// (or Nyquist), a -96 dB floor, then the native unclamped (dB + 48) / 48 mapping.
///
/// The session owns the mixer tap and calls consume(_:). All DSP storage is
/// allocated here once. The audio callback never waits for a lock or dispatches
/// work; contention drops a visualization update without affecting playback.
final class PortraitRhythmAudioMeter: @unchecked Sendable {
    static let fftSize = 2048
    static let bandCount = 8

    private static let log2FFTSize: vDSP_Length = 11
    private static let binCount = fftSize / 2

    private let fft: FFTSetup?
    private let workLock = NSLock()
    private let outputLock = NSLock()
    private let ring = UnsafeMutablePointer<Float>.allocate(capacity: fftSize)
    private let window = UnsafeMutablePointer<Float>.allocate(capacity: fftSize)
    private let real = UnsafeMutablePointer<Float>.allocate(capacity: binCount)
    private let imaginary = UnsafeMutablePointer<Float>.allocate(capacity: binCount)
    private let lowerBins = UnsafeMutablePointer<Int>.allocate(capacity: bandCount)
    private let upperBins = UnsafeMutablePointer<Int>.allocate(capacity: bandCount)
    private let pending = UnsafeMutablePointer<Double>.allocate(capacity: bandCount)
    private let published = UnsafeMutablePointer<Double>.allocate(capacity: bandCount)
    private var writeIndex = 0
    private var sampleRate = 0.0

    init() {
        fft = vDSP_create_fftsetup(Self.log2FFTSize, FFTRadix(kFFTRadix2))
        ring.initialize(repeating: 0, count: Self.fftSize)
        window.initialize(repeating: 0, count: Self.fftSize)
        real.initialize(repeating: 0, count: Self.binCount)
        imaginary.initialize(repeating: 0, count: Self.binCount)
        lowerBins.initialize(repeating: 1, count: Self.bandCount)
        upperBins.initialize(repeating: 1, count: Self.bandCount)
        pending.initialize(repeating: -1, count: Self.bandCount)
        published.initialize(repeating: -1, count: Self.bandCount)

        // Web Audio uses periodic Blackman (N, not N-1) with alpha 0.16.
        // https://www.w3.org/TR/webaudio-1.1/#fft-windowing-and-smoothing-over-time
        for index in 0..<Self.fftSize {
            let phase = 2 * Double.pi * Double(index) / Double(Self.fftSize)
            window[index] = Float(0.42 - 0.5 * cos(phase) + 0.08 * cos(2 * phase))
        }
    }

    deinit {
        if let fft { vDSP_destroy_fftsetup(fft) }
        ring.deallocate()
        window.deallocate()
        real.deallocate()
        imaginary.deallocate()
        lowerBins.deallocate()
        upperBins.deallocate()
        pending.deallocate()
        published.deallocate()
    }

    /// Called directly by an AVAudioEngine mainMixerNode Float32 tap. Mono and
    /// stereo downmix match the browser analyser. Additional channels, if a route
    /// supplies them, use an equal channel average rather than a Wwise layout.
    func consume(_ buffer: AVAudioPCMBuffer) {
        guard let fft, let channels = buffer.floatChannelData,
              buffer.frameLength > 0, buffer.format.channelCount > 0,
              buffer.format.sampleRate.isFinite, buffer.format.sampleRate > 80,
              workLock.try() else { return }
        defer { workLock.unlock() }

        let rate = buffer.format.sampleRate
        if sampleRate != rate {
            sampleRate = rate
            writeIndex = 0
            ring.update(repeating: 0, count: Self.fftSize)
            let binWidth = rate / Double(Self.fftSize)
            let ratio = min(16_000, rate / 2) / 40
            for band in 0..<Self.bandCount {
                lowerBins[band] = max(1, Int(floor(40 * pow(ratio, Double(band) / 8) / binWidth)))
                upperBins[band] = min(Self.binCount, Int(ceil(40 * pow(ratio, Double(band + 1) / 8) / binWidth)))
            }
        }

        let channelCount = Int(buffer.format.channelCount)
        let frameCount = Int(buffer.frameLength)
        let interleaved = buffer.format.isInterleaved
        let gain = 1 / Float(channelCount)
        // If the callback exceeds our window, only its newest samples matter.
        for frame in max(0, frameCount - Self.fftSize)..<frameCount {
            var mono: Float = 0
            for channel in 0..<channelCount {
                let value = interleaved ? channels[0][frame * channelCount + channel] : channels[channel][frame]
                mono += value.isFinite ? value * gain : 0
            }
            ring[writeIndex] = mono
            writeIndex = (writeIndex + 1) & (Self.fftSize - 1)
        }

        // vDSP's real FFT consumes even/odd input in split-complex storage.
        // writeIndex points at the oldest sample in the rolling window.
        for index in 0..<Self.binCount {
            let even = 2 * index
            real[index] = ring[(writeIndex + even) & (Self.fftSize - 1)] * window[even]
            imaginary[index] = ring[(writeIndex + even + 1) & (Self.fftSize - 1)] * window[even + 1]
        }
        var spectrum = DSPSplitComplex(realp: real, imagp: imaginary)
        vDSP_fft_zrip(fft, &spectrum, 1, Self.log2FFTSize, FFTDirection(FFT_FORWARD))

        // vDSP real-forward output is 2 * the unnormalized DFT; Web Audio's
        // analyser is DFT / N. Bin 0 packs DC/Nyquist and is intentionally skipped.
        let scale = 1 / (2 * Double(Self.fftSize))
        for band in 0..<Self.bandCount {
            let lower = lowerBins[band]
            let upper = upperBins[band]
            var power = 0.0
            if upper > lower {
                for bin in lower..<upper {
                    let re = Double(real[bin]) * scale
                    let im = Double(imaginary[bin]) * scale
                    power += re * re + im * im
                }
            }
            let meanPower = power / Double(max(1, upper - lower))
            let db = meanPower.isFinite && meanPower > 0 ? max(-96, 10 * log10(meanPower)) : -96
            pending[band] = (db + 48) / 48
        }

        if outputLock.try() {
            published.update(from: pending, count: Self.bandCount)
            outputLock.unlock()
        }
    }

    /// Snapshot for the UI/render bridge. Values deliberately remain unclamped:
    /// silence is -1; the configured GainToEQMap controls subsequent bar heights.
    func levels() -> [Double] {
        outputLock.lock()
        defer { outputLock.unlock() }
        return Array(UnsafeBufferPointer(start: published, count: Self.bandCount))
    }

    /// Call on the session/control thread when playback stops or a chart changes.
    /// Reset waits only on this small DSP operation; consume never waits on reset.
    func reset() {
        workLock.lock()
        defer { workLock.unlock() }
        ring.update(repeating: 0, count: Self.fftSize)
        writeIndex = 0
        sampleRate = 0
        outputLock.lock()
        published.update(repeating: -1, count: Self.bandCount)
        outputLock.unlock()
    }
}
