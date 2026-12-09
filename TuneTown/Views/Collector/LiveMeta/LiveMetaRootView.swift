import SwiftUI

/// Entry screen for Live Meta ("Chart Movers"), opened from Home's Play section: the songs going
/// Viral in the real world right now, how much they rose, and whether the player owns them, plus
/// what Viral and Legacy do to cards.
struct LiveMetaRootView: View {
    @State private var response: ChartMoversResponse?
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var mineOnly = false

    var body: some View {
        CollectorScreen(title: "Chart Movers", subtitle: HomeGame.liveMeta.tagline) {
            explainer

            Picker("Show", selection: $mineOnly) {
                Text("Everyone").tag(false)
                Text("In my collection").tag(true)
            }
            .pickerStyle(.segmented)

            if let response {
                if response.movers.isEmpty {
                    CollectorPanel {
                        Text(mineOnly
                             ? "None of your songs are Viral right now. Keep collecting: the next breakout could already be in your crates."
                             : "Nothing is Viral right now. Check back after tomorrow's chart update.")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(response.movers.enumerated()), id: \.element.id) { index, mover in
                            ChartMoverRow(rank: index + 1, mover: mover)
                        }
                    }
                }
                legacyPanel(year: response.legacyBeforeYear)
            } else if isLoading {
                ProgressView().tint(.white).padding(.top, 40)
            } else {
                VStack(spacing: 12) {
                    CollectorErrorText(message: loadError ?? "Couldn't load the chart.")
                    CollectorPrimaryButton(title: "Try again", systemImage: "arrow.clockwise") {
                        Task { await load() }
                    }
                }
                .padding(.top, 30)
            }
        }
        .task { if response == nil { await load() } }
        .refreshable {
            LiveStatusStore.shared.invalidate()
            await load()
        }
        .onChange(of: mineOnly) { _ in Task { await load() } }
    }

    private var explainer: some View {
        let gain = response?.viralGain ?? Int(FeatureFlagService.shared.number(.liveMeta, "viral_gain", fallback: 15))
        let days = response?.viralDays ?? Int(FeatureFlagService.shared.number(.liveMeta, "viral_days", fallback: 7))
        let energy = response?.viralEnergyBoost ?? 10
        return CollectorPanel {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(LiveMetaStyle.viral)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Viral Boost")
                        .font(.monumentExtended(size: 14))
                        .foregroundColor(.white)
                    Text("When a song's Spotify popularity jumps \(gain)+ in \(days) days, or it hits the Last.fm chart, its cards go Viral for \(days) days: Pop up by the jump and Energy +\(energy) in battles like Mixtapes. Spot them early.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func legacyPanel(year: Int) -> some View {
        CollectorPanel {
            HStack(alignment: .top, spacing: 12) {
                Text("LEGACY")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(LiveMetaStyle.legacy)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .overlay(Capsule().stroke(LiveMetaStyle.legacy, lineWidth: 1))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Classics never fade")
                        .font(.monumentExtended(size: 14))
                        .foregroundColor(.white)
                    Text("Songs released before \(String(year)) are Legacy cards: their popularity never drops below the best we've recorded. Steady picks when the charts move.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            response = try await LiveMetaService.chartMovers(mineOnly: mineOnly)
        } catch {
            response = nil
            loadError = "Couldn't load the chart. Check your connection and try again."
            print("⚠️ [LiveMeta] get_chart_movers failed: \(error)")
        }
    }
}

/// One Viral song: rank, cover, title, why it's Viral, the gain and a popularity sparkline.
private struct ChartMoverRow: View {
    let rank: Int
    let mover: ChartMover

    var body: some View {
        CollectorPanel(padding: 12) {
            HStack(spacing: 12) {
                Text("\(rank)")
                    .font(.monumentExtended(size: 14))
                    .foregroundColor(.white.opacity(0.5))
                    .frame(width: 22)

                CachedAsyncImage(url: mover.coverUrl.flatMap(URL.init(string:))) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08))
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(LiveMetaStyle.viral.opacity(0.8), lineWidth: 1.5)
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(mover.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(mover.artist)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: LiveMetaReason.icon(mover.reason))
                            .accessibilityHidden(true)
                        Text(LiveMetaReason.label(mover.reason))
                            .lineLimit(1)
                        if let until = mover.viralUntilDate {
                            Text("· \(LiveMetaDates.remaining(until: until))")
                                .lineLimit(1)
                        }
                    }
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(LiveMetaStyle.viral.opacity(0.9))
                    HStack(spacing: 4) {
                        if mover.owned { tag("IN YOUR COLLECTION", color: CollectorStyle.gold) }
                        if mover.legacy { tag("LEGACY", color: LiveMetaStyle.legacy) }
                    }
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 4) {
                    Text("▲ \(mover.gain)")
                        .font(.monumentExtended(size: 15))
                        .foregroundColor(LiveMetaStyle.viral)
                    if mover.history.count >= 2 {
                        PopularitySparkline(points: mover.history.map(\.popularity))
                            .frame(width: 64, height: 22)
                            .accessibilityHidden(true)
                    }
                    Text("Pop \(mover.popularity)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(rank). \(mover.title) by \(mover.artist). \(LiveMetaReason.label(mover.reason)), popularity up \(mover.gain)\(mover.owned ? ", in your collection" : "")")
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .heavy, design: .rounded))
            .foregroundColor(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.15)))
    }
}

/// A tiny line chart of daily popularity, scaled to its own min and max.
struct PopularitySparkline: View {
    let points: [Int]

    var body: some View {
        GeometryReader { geo in
            let low = Double(points.min() ?? 0)
            let high = Double(points.max() ?? 0)
            let span = max(1, high - low)
            let step = points.count > 1 ? geo.size.width / CGFloat(points.count - 1) : 0
            let location = { (index: Int) -> CGPoint in
                let y = 1 - (Double(points[index]) - low) / span
                return CGPoint(x: CGFloat(index) * step, y: CGFloat(y) * geo.size.height)
            }
            Path { path in
                guard !points.isEmpty else { return }
                path.move(to: location(0))
                for index in points.indices.dropFirst() {
                    path.addLine(to: location(index))
                }
            }
            .stroke(LiveMetaStyle.viral, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
    }
}
