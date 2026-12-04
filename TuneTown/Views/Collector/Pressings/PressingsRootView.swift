import SwiftUI

/// Release Radar: the new releases with a live First Pressing event. Every card of the song pulled
/// before the countdown ends (from a crate or any other way) is stamped with the next number, until
/// all are pressed. Opened from Home's Play section.
struct PressingsRootView: View {
    @State private var events: [ReleaseEvent] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    /// Server clock minus device clock, so countdowns end when the server says.
    @State private var clockOffset: TimeInterval = 0

    var body: some View {
        CollectorScreen(
            title: "Release Radar",
            subtitle: "New drops from the artists everyone collects. Pull the song before the timer ends for a numbered First Pressing."
        ) {
            if isLoading && events.isEmpty {
                ProgressView()
                    .tint(.white)
                    .padding(.top, 40)
            } else if let errorMessage {
                VStack(spacing: 14) {
                    CollectorErrorText(message: errorMessage)
                    CollectorPrimaryButton(title: "Try again", systemImage: "arrow.clockwise") {
                        Task { await load() }
                    }
                    .padding(.horizontal, 40)
                }
                .padding(.top, 24)
            } else if events.isEmpty {
                emptyState
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(spacing: 14) {
                        ForEach(events) { event in
                            ReleaseEventRow(event: event, now: context.date.addingTimeInterval(clockOffset))
                        }
                    }
                }
            }

            howItWorks
        }
        .task { await load() }
        .refreshable { await load() }
    }

    private var emptyState: some View {
        CollectorPanel {
            VStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
                Text("Nothing on the radar")
                    .font(.monumentExtended(size: 16))
                    .foregroundColor(.white)
                Text("When an artist players collect releases a new single, it shows up here for its release weekend.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var howItWorks: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 8) {
                Text("HOW IT WORKS")
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.55))
                bullet("seal.fill", "Each release presses a limited run. Every copy of the song pulled during the event gets the next number, like #42/1000.")
                bullet("shippingbox.fill", "Open the artist's crate to try for it. Once all are pressed, the song still drops, just without a number.")
                bullet("music.mic", "Rare pulls can also come as a live, acoustic, demo or instrumental recording, and play that version.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func bullet(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(CollectorStyle.gold)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await ReleaseRadarService.fetchEvents()
            if let serverTime = response.serverTime.flatMap(ReleaseRadarDates.parse) {
                clockOffset = serverTime.timeIntervalSinceNow
            }
            events = response.events
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "Couldn't load Release Radar. Please try again."
        }
    }
}

/// One release: cover, song, how many are pressed, the countdown, the player's own pressings, and
/// the way to the artist's crate.
private struct ReleaseEventRow: View {
    let event: ReleaseEvent
    let now: Date

    private var secondsLeft: TimeInterval {
        (event.endsDate ?? now).timeIntervalSince(now)
    }

    var body: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    cover
                    VStack(alignment: .leading, spacing: 4) {
                        Text("FIRST PRESSING")
                            .font(.system(size: 10, weight: .heavy))
                            .tracking(1.5)
                            .foregroundColor(CollectorStyle.gold)
                        Text(event.title)
                            .font(.monumentExtended(size: 16))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Text(event.artistName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.7))
                            .lineLimit(1)
                        countdown
                    }
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: Double(min(event.minted, event.pressingSize)), total: Double(max(event.pressingSize, 1)))
                        .tint(CollectorStyle.gold)
                    HStack {
                        Text("#\(event.minted) / \(event.pressingSize) pressed")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.85))
                        Spacer()
                        if event.isSoldOut {
                            Text("ALL PRESSED")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundColor(.white.opacity(0.6))
                        } else {
                            Text("\(event.remaining) left")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white.opacity(0.6))
                        }
                    }
                }
                .accessibilityElement(children: .combine)

                if !event.myPressings.isEmpty {
                    Label {
                        Text("You hold " + event.myPressings.map { "#\($0)" }.joined(separator: ", "))
                            .font(.system(size: 13, weight: .bold))
                    } icon: {
                        Image(systemName: "seal.fill")
                    }
                    .foregroundColor(CollectorStyle.gold)
                }

                crateAction
            }
        }
    }

    private var cover: some View {
        CachedAsyncImage(url: URL(string: event.coverUrl ?? "")) { phase in
            if let image = phase.image {
                image.resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.white.opacity(0.08)
                    .overlay(Image(systemName: "opticaldisc").foregroundColor(.white.opacity(0.4)))
            }
        }
        .frame(width: 84, height: 84)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }

    private var countdown: some View {
        HStack(spacing: 5) {
            Image(systemName: "timer")
            Text(secondsLeft > 0 ? "Ends in \(ReleaseRadarDates.countdown(secondsLeft))" : "Ended")
                .monospacedDigit()
        }
        .font(.system(size: 12, weight: .bold, design: .rounded))
        .foregroundColor(secondsLeft < 6 * 3600 ? Color(red: 1, green: 0.45, blue: 0.45) : .white.opacity(0.8))
        .padding(.top, 2)
    }

    @ViewBuilder
    private var crateAction: some View {
        if let crate = event.crate {
            CollectorPrimaryButton(
                title: "Open \(crate.artistName) crate",
                systemImage: "shippingbox.fill",
                isDisabled: secondsLeft <= 0
            ) {
                NotificationCenter.default.post(name: .pressingsOpenArtistCrate, object: crate.toArtistCrate())
            }
        } else {
            Text("Search for \(event.artistName) in Get Songs to open their crate; any copy of this song you pull before the timer ends is numbered.")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
