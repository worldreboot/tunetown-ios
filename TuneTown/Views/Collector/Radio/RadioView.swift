import SwiftUI

/// A tabletop radio: an amber dial with a needle, a fine-tuning knob, a signal meter and a REC
/// ring. Sweep the dial to find a song in the static, fine-tune with the knob, and hold inside a
/// live station's band until the ring fills to record it as a card.
struct RadioView: View {
    @StateObject private var model = RadioViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            CollectorScreen(title: "Radio", subtitle: "Tune in and record a faint signal") {
                cabinet
                status
                CollectorErrorText(message: model.errorMessage)
                actions
                howTo
            }

            if let card = model.revealCard {
                CollectorRevealView(
                    card: card,
                    headline: "Recorded!",
                    detail: revealDetail,
                    onDone: { model.revealCard = nil }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.revealCard?.id)
        .onDisappear { model.leave() }
        .onChange(of: scenePhase) { phase in
            if phase != .active { model.leave() }
        }
    }

    private var revealDetail: String {
        let left = model.capturesLeft ?? 0
        let where_ = model.revealFrequency.map { String(format: "Caught on FM %.2f. ", $0) } ?? ""
        return where_ + (left == 1 ? "1 recording left today." : "\(left) recordings left today.")
    }

    // MARK: - The radio

    private var isOn: Bool { model.phase == .playing }

    private var cabinet: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                SpeakerGrille(level: isOn ? model.signal : 0)
                    .frame(width: 96, height: 92)
                VStack(alignment: .trailing, spacing: 10) {
                    FrequencyReadout(frequency: model.frequency, isOn: isOn)
                    SignalMeter(level: isOn ? model.signal : 0, rarity: model.lockRarity)
                        .frame(height: 26)
                }
            }

            TuningScale(frequency: model.frequency, isOn: isOn) { model.setFrequency($0) }
                .frame(height: 70)

            HStack(alignment: .center, spacing: 14) {
                RecRing(progress: model.lockProgress, isCapturing: model.isCapturing, isArmed: model.lockRarity != nil && model.canRecord)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(capturesText)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.9))
                    if isOn {
                        Text(timeLeftText)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundColor(.white.opacity(0.6))
                    }
                }
                Spacer(minLength: 0)
                TuningKnob(isOn: isOn) { model.tune(by: $0) }
                    .frame(width: 88, height: 88)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(
                    colors: [Color(red: 0.42, green: 0.25, blue: 0.14), Color(red: 0.22, green: 0.12, blue: 0.07)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color(red: 0.75, green: 0.55, blue: 0.3).opacity(0.5), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.6), radius: 12, y: 6)
        )
        .accessibilityElement(children: .contain)
    }

    private var capturesText: String {
        guard let left = model.capturesLeft else {
            return "\(model.capturesPerDay) recordings a day"
        }
        return "Recordings left today: \(left) of \(model.capturesPerDay)"
    }

    private var timeLeftText: String {
        let minutes = model.secondsLeft / 60
        let seconds = model.secondsLeft % 60
        return String(format: "Broadcast ends in %d:%02d", minutes, seconds)
    }

    // MARK: - Around the radio

    @ViewBuilder
    private var status: some View {
        switch model.phase {
        case .off:
            EmptyView()
        case .loading:
            HStack(spacing: 10) {
                ProgressView().tint(.white)
                Text("Warming up the valves…")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
            }
        case .playing:
            Text(signalText)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundColor(signalColor)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .animation(.easeInOut(duration: 0.2), value: signalText)
        case .ended:
            Text("That's the end of the broadcast.")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white.opacity(0.75))
        }
    }

    private var signalText: String {
        if model.isCapturing { return "Recording…" }
        if let rarity = model.lockRarity {
            let name = RarityColors.displayName(for: rarity)
            return model.canRecord ? "\(name) signal. Hold steady…" : "\(name) signal. No recordings left today."
        }
        if model.signal > 0.35 { return "Something's coming through. Keep tuning." }
        if model.signal > 0.08 { return "A faint signal…" }
        return "Static"
    }

    private var signalColor: Color {
        if let rarity = model.lockRarity { return RarityColors.swiftUIColor(for: rarity) }
        return .white.opacity(model.signal > 0.08 ? 0.85 : 0.5)
    }

    @ViewBuilder
    private var actions: some View {
        switch model.phase {
        case .off:
            CollectorPrimaryButton(title: "Switch on", systemImage: "power") {
                Task { await model.switchOn() }
            }
        case .loading:
            CollectorPrimaryButton(title: "Switch on", systemImage: "power", isLoading: true) {}
        case .ended:
            CollectorPrimaryButton(title: "Tune in again", systemImage: "dot.radiowaves.left.and.right") {
                Task { await model.switchOn() }
            }
        case .playing:
            EmptyView()
        }
    }

    private var howTo: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 8) {
                Text("HOW TO TUNE")
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.5))
                Text("Drag the dial to sweep the band and turn the knob to fine-tune. Stations drift: each plays for a few seconds, fades out and turns up somewhere else. Rarer songs have narrower signals.")
                Text("Hold the needle on a clear signal until the REC ring fills to record the song.")
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.white.opacity(0.75))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Parts

/// The amber frequency display.
private struct FrequencyReadout: View {
    let frequency: Double
    let isOn: Bool

    private static let amber = Color(red: 1.0, green: 0.72, blue: 0.25)

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("FM")
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
            Text(String(format: "%6.2f", frequency))
                .font(.system(size: 30, weight: .bold, design: .monospaced))
            Text("MHz")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
        }
        .foregroundColor(isOn ? Self.amber : Self.amber.opacity(0.25))
        .shadow(color: isOn ? Self.amber.opacity(0.7) : .clear, radius: 6)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.85)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: "Tuned to FM %.2f megahertz", frequency))
    }
}

/// Ten bars that light up with the strongest station at the dial, in the station's rarity colour
/// once the dial is inside its band.
private struct SignalMeter: View {
    let level: Double
    let rarity: String?

    var body: some View {
        let lit = Int((level * 10).rounded())
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<10, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(index < lit ? color(for: index) : Color.white.opacity(0.12))
                    .frame(width: 6, height: 8 + CGFloat(index) * 1.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .animation(.linear(duration: 0.08), value: lit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Signal strength")
        .accessibilityValue("\(lit) of 10")
    }

    private func color(for index: Int) -> Color {
        if let rarity { return RarityColors.swiftUIColor(for: rarity) }
        return index < 6 ? Color(red: 0.4, green: 0.9, blue: 0.45) : Color(red: 1.0, green: 0.72, blue: 0.25)
    }
}

/// The cloth-and-holes speaker, pulsing faintly with the signal.
private struct SpeakerGrille: View {
    let level: Double

    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 9
            let radius: CGFloat = 2.2
            var y = spacing / 2
            var row = 0
            while y < size.height {
                var x = spacing / 2 + (row.isMultiple(of: 2) ? 0 : spacing / 2)
                while x < size.width {
                    let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(.black.opacity(0.55)))
                    x += spacing
                }
                y += spacing
                row += 1
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.55, green: 0.45, blue: 0.32))
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .scaleEffect(1 + 0.02 * level)
        .accessibilityHidden(true)
    }
}

/// The lit dial across the whole FM band. Dragging moves the needle at half speed for control;
/// a tap jumps the needle to that spot.
private struct TuningScale: View {
    let frequency: Double
    let isOn: Bool
    let onChange: (Double) -> Void

    @State private var lastX: CGFloat?
    @State private var travelled: CGFloat = 0

    private static let span = RadioTuning.maxMHz - RadioTuning.minMHz
    private static let inset: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width - Self.inset * 2
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(
                        colors: isOn
                            ? [Color(red: 1.0, green: 0.85, blue: 0.55), Color(red: 0.92, green: 0.66, blue: 0.3)]
                            : [Color(red: 0.45, green: 0.4, blue: 0.32), Color(red: 0.35, green: 0.3, blue: 0.24)],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    .shadow(color: isOn ? Color.orange.opacity(0.45) : .clear, radius: 10)

                Canvas { context, size in
                    let ink = Color(red: 0.2, green: 0.12, blue: 0.06)
                    var mhz = RadioTuning.minMHz
                    while mhz <= RadioTuning.maxMHz + 0.001 {
                        let x = Self.inset + CGFloat((mhz - RadioTuning.minMHz) / Self.span) * width
                        let isMajor = abs(mhz.truncatingRemainder(dividingBy: 2)) < 0.01
                        let isMid = abs(mhz.truncatingRemainder(dividingBy: 1)) < 0.01
                        let height: CGFloat = isMajor ? 18 : (isMid ? 12 : 7)
                        var tick = Path()
                        tick.move(to: CGPoint(x: x, y: size.height - 8))
                        tick.addLine(to: CGPoint(x: x, y: size.height - 8 - height))
                        context.stroke(tick, with: .color(ink.opacity(0.8)), lineWidth: isMajor ? 1.6 : 1)
                        if isMajor {
                            context.draw(
                                Text("\(Int(mhz.rounded()))")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundColor(ink),
                                at: CGPoint(x: x, y: 13)
                            )
                        }
                        mhz += 0.5
                    }
                }

                // The needle.
                let needleX = Self.inset + CGFloat((frequency - RadioTuning.minMHz) / Self.span) * width
                Rectangle()
                    .fill(Color(red: 0.85, green: 0.1, blue: 0.1))
                    .frame(width: 2.5, height: proxy.size.height - 6)
                    .shadow(color: .red.opacity(0.6), radius: 3)
                    .offset(x: needleX - 1.25, y: 3)
            }
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard isOn else { return }
                        if let lastX {
                            let dx = value.location.x - lastX
                            travelled += abs(dx)
                            onChange(frequency + Double(dx / width) * Self.span * 0.5)
                        }
                        lastX = value.location.x
                    }
                    .onEnded { value in
                        defer { lastX = nil; travelled = 0 }
                        guard isOn, travelled < 4 else { return }
                        let fraction = Double((value.location.x - Self.inset) / width)
                        onChange(RadioTuning.minMHz + fraction * Self.span)
                    }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tuning dial")
        .accessibilityValue(String(format: "FM %.2f", frequency))
        .accessibilityAdjustableAction { direction in
            guard isOn else { return }
            switch direction {
            case .increment: onChange(frequency + 0.1)
            case .decrement: onChange(frequency - 0.1)
            @unknown default: break
            }
        }
    }
}

/// A ridged knob for fine tuning: one full turn moves the dial 1 MHz.
private struct TuningKnob: View {
    let isOn: Bool
    let onTune: (Double) -> Void

    @State private var angle: Double = 0
    @State private var lastAngle: Double?

    private static let mhzPerTurn = 1.0

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [Color(white: 0.35), Color(white: 0.12)],
                        center: .topLeading,
                        startRadius: 2,
                        endRadius: size
                    ))
                    .overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 2))
                    .shadow(color: .black.opacity(0.6), radius: 5, y: 3)
                ForEach(0..<24, id: \.self) { index in
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                        .frame(width: 2, height: size * 0.12)
                        .offset(y: -size * 0.4)
                        .rotationEffect(.degrees(Double(index) * 15))
                }
                Circle()
                    .fill(Color(red: 1.0, green: 0.72, blue: 0.25))
                    .frame(width: 7, height: 7)
                    .offset(y: -size * 0.28)
                    .opacity(isOn ? 1 : 0.35)
            }
            .rotationEffect(.radians(angle))
            .frame(width: size, height: size)
            .contentShape(Circle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard isOn else { return }
                        let centre = CGPoint(x: size / 2, y: size / 2)
                        let current = atan2(Double(value.location.y - centre.y), Double(value.location.x - centre.x))
                        if let lastAngle {
                            var delta = current - lastAngle
                            // Crossing the ±180° line would read as a whole turn backwards.
                            if delta > .pi { delta -= 2 * .pi }
                            if delta < -.pi { delta += 2 * .pi }
                            angle += delta
                            onTune(delta / (2 * .pi) * Self.mhzPerTurn)
                        }
                        lastAngle = current
                    }
                    .onEnded { _ in lastAngle = nil }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fine tuning knob")
        .accessibilityAdjustableAction { direction in
            guard isOn else { return }
            switch direction {
            case .increment: onTune(0.02)
            case .decrement: onTune(-0.02)
            @unknown default: break
            }
        }
    }
}

/// Fills while the dial holds a live station; "REC" glows red when a recording is possible.
private struct RecRing: View {
    let progress: Double
    let isCapturing: Bool
    let isArmed: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.black.opacity(0.45), lineWidth: 6)
            Circle()
                .trim(from: 0, to: isCapturing ? 1 : progress)
                .stroke(Color(red: 1.0, green: 0.2, blue: 0.2), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.05), value: progress)
            if isCapturing {
                ProgressView().tint(.white)
            } else {
                HStack(spacing: 3) {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 7, height: 7)
                        .opacity(isArmed ? 1 : 0.25)
                    Text("REC")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundColor(isArmed ? .white : .white.opacity(0.4))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recording")
        .accessibilityValue(isCapturing ? "Recording" : "\(Int(progress * 100)) percent")
    }
}
