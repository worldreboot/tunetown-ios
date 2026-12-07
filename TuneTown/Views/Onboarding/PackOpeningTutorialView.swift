import SwiftUI
import UIKit

/// Whether the "how a pack is opened" screens still have to be shown on this device.
enum PackOpeningTutorial {
    private static let seenKey = "TuneTown_PackOpeningTutorialSeen"

    static var isSeen: Bool { UserDefaults.standard.bool(forKey: seenKey) }

    static func markSeen() { UserDefaults.standard.set(true, forKey: seenKey) }

    /// An artist's catalogue id, when the stored id is a plain numeric one.
    static func catalogueId(from raw: String?) -> String? {
        guard let raw else { return nil }
        let id = raw.hasPrefix("deezer:") ? String(raw.dropFirst(7)) : raw
        return !id.isEmpty && id.allSatisfy { $0.isNumber } ? id : nil
    }
}

/// Shown once, over the pack, the first time a player goes to open one: a short screen for each
/// thing they are about to do (tear the pack, pick a card, name its song). Each screen plays by
/// itself with sample data; nothing here opens the pack or changes the account.
struct PackOpeningTutorialView: View {
    let artistName: String
    let artistImage: String?
    /// The artist's catalogue id, when known, so the cards that come out are this artist's songs.
    let catalogueArtistId: String?
    /// Whether this player's packs end with naming the song.
    let includesGuess: Bool
    /// The last screen's button: "OPEN MY PACK" before an opening, something else elsewhere.
    var doneTitle = "OPEN MY PACK"
    let onDone: () -> Void

    private enum Page { case tear, pick, guess }

    @State private var index = 0

    private var pages: [Page] { includesGuess ? [.tear, .pick, .guess] : [.tear, .pick] }
    private var page: Page { pages[min(index, pages.count - 1)] }
    private var isLast: Bool { index >= pages.count - 1 }

    private var title: String {
        switch page {
        case .tear: return "Tear it open"
        case .pick: return "Pick one card to keep"
        case .guess: return "Name that song"
        }
    }

    private var text: String {
        switch page {
        case .tear:
            return "Tap the pack, then drag your finger along the line to tear the top off."
        case .pick:
            return includesGuess
                ? "The cards come out face down. Peek at a card for a hint, like its year, then choose the one you keep. You only keep one."
                : "The cards come out face down. Peek at a card for a hint, like its year, then choose the one you keep. You only keep one, and it turns over to show your song."
        case .guess:
            return "You hear a short clip of your card's song. Find it in the search. The less you need to hear, the rarer your card. Miss every clip and you still keep it, as Common."
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                Text("Opening a pack")
                    .font(.monumentExtended(size: 20))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .trailing) {
                        if !isLast {
                            Button("Skip", action: onDone)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white.opacity(0.7))
                                .padding(.horizontal, 20)
                        }
                    }
                    .padding(.top, 18)

                HStack(spacing: 6) {
                    ForEach(pages.indices, id: \.self) { dot in
                        Capsule()
                            .fill(dot == index ? OnboardingStyle.accent : Color.white.opacity(0.2))
                            .frame(width: dot == index ? 22 : 8, height: 6)
                    }
                }
                .padding(.top, 14)
                .animation(.easeInOut(duration: 0.2), value: index)
                .accessibilityLabel("Step \(index + 1) of \(pages.count)")

                // Laid over a flexible space, so a tall visual is cut off, never the button.
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .top) {
                        switch page {
                        case .tear:
                            DoneUnpackVisual(
                                artistName: artistName,
                                imageUrl: artistImage,
                                catalogueArtistId: catalogueArtistId
                            )
                        case .pick:
                            PackPickVisual(artistName: artistName, artistImage: artistImage)
                        case .guess:
                            PackGuessVisual()
                        }
                    }
                    .clipped()
                    .id(index)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .padding(.top, 16)

                VStack(spacing: 10) {
                    Text("STEP \(index + 1) OF \(pages.count)")
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(1.5)
                        .foregroundColor(OnboardingStyle.accentLight)
                    Text(title)
                        .font(.monumentExtended(size: 20))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.8)
                    Text(text)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                .frame(height: 158, alignment: .top)

                OnboardingPrimaryButton(title: isLast ? doneTitle : "NEXT") {
                    if isLast {
                        onDone()
                    } else {
                        withAnimation(.easeInOut(duration: 0.25)) { index += 1 }
                    }
                }
                .padding(.horizontal, 20)

                Button("Back") {
                    withAnimation(.easeInOut(duration: 0.25)) { index -= 1 }
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white.opacity(0.65))
                .padding(.vertical, 14)
                .opacity(index > 0 ? 1 : 0)
                .disabled(index == 0)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Pick a card

/// Face-down cards, two a row at the real pick screen's size (the lower row runs off the foot).
/// A finger peeks at two of them (a hint sticker lands on each), then picks one: it lifts, the
/// rest dim. Then it starts over.
private struct PackPickVisual: View {
    let artistName: String
    let artistImage: String?

    @State private var dealt = false
    @State private var peeked: [Int: CratePeek] = [:]
    @State private var chosen: Int?
    @State private var finger: Int?
    @State private var pressing = false

    private let columns = 2
    private let count = 4

    var body: some View {
        GeometryReader { geometry in
            // The pick screen's own sizes: 16 points of padding, two columns, 4 around each card.
            let gap: CGFloat = 8
            let width = max(60, (geometry.size.width - 32) / 2 - 8)
            let height = width * 1.5
            let gridWidth = width * 2 + gap
            let left = (geometry.size.width - gridWidth) / 2
            let top: CGFloat = 30

            ZStack(alignment: .topLeading) {
                Text(chosen == nil ? "PEEK FOR A HINT" : "THIS ONE'S YOURS")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(1.5)
                    .foregroundColor(chosen == nil ? .white.opacity(0.6) : OnboardingStyle.accentLight)
                    .frame(width: geometry.size.width, height: 18)

                ForEach(0..<count, id: \.self) { card in
                    let x = left + CGFloat(card % columns) * (width + gap) + width / 2
                    let y = top + CGFloat(card / columns) * (height + gap) + height / 2
                    let isChosen = chosen == card

                    CardBackView(
                        artistName: artistName,
                        artistImageUrl: artistImage,
                        stickers: peeked[card].map { [$0] } ?? [],
                        width: width
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: min(28, width * 0.14))
                            .stroke(OnboardingStyle.accentLight, lineWidth: isChosen ? 3 : 0)
                    )
                    .scaleEffect(dealt ? (isChosen ? 1.05 : 1) : 0.2)
                    .opacity(dealt ? (chosen != nil && !isChosen ? 0.35 : 1) : 0)
                    .position(
                        x: dealt ? x : geometry.size.width / 2,
                        y: dealt ? y : top + height + gap / 2
                    )
                    .zIndex(isChosen ? 2 : 1)
                    .animation(
                        .spring(response: 0.5, dampingFraction: 0.78).delay(dealt && chosen == nil && peeked.isEmpty ? Double(card) * 0.07 : 0),
                        value: dealt
                    )
                    .animation(.spring(response: 0.4, dampingFraction: 0.7), value: chosen)
                }

                if let finger {
                    Image(systemName: "hand.point.up.left.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.7), radius: 6, y: 3)
                        .scaleEffect(pressing ? 0.86 : 1)
                        .position(
                            x: left + CGFloat(finger % columns) * (width + gap) + width / 2 + 14,
                            y: top + CGFloat(finger / columns) * (height + gap) + height * 0.62
                        )
                        .zIndex(5)
                        .transition(.opacity)
                }
            }
        }
        .task { await run() }
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func tap(_ card: Int) async {
        withAnimation(.easeInOut(duration: 0.45)) { finger = card }
        await pause(0.6)
        withAnimation(.easeOut(duration: 0.12)) { pressing = true }
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.5)
        await pause(0.14)
        withAnimation(.easeOut(duration: 0.16)) { pressing = false }
    }

    private func run() async {
        while !Task.isCancelled {
            dealt = false
            peeked = [:]
            chosen = nil
            finger = nil
            await pause(0.35)
            dealt = true
            await pause(1.3)
            guard !Task.isCancelled else { return }

            await tap(1)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                peeked[1] = CratePeek(index: 1, attribute: "year", value: "2016")
            }
            await pause(0.9)
            guard !Task.isCancelled else { return }

            await tap(0)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                peeked[0] = CratePeek(index: 0, attribute: "year", value: "2023")
            }
            await pause(0.9)
            guard !Task.isCancelled else { return }

            await tap(1)
            chosen = 1
            await pause(0.5)
            withAnimation(.easeOut(duration: 0.25)) { finger = nil }
            await pause(2.4)
        }
    }
}

// MARK: - Name that song

/// The guess, played by itself: the clip plays at the first stage, a wrong answer moves it to a
/// longer clip and a lower rarity, then the right answer lands and that rarity is the card's.
private struct PackGuessVisual: View {
    @State private var stage = 0
    @State private var guesses: [SoundcheckGuess] = []
    @State private var typed = ""
    @State private var won = false
    @State private var beat = false

    private let stages = DropGuessRules.stagesMs
    private let rarities = DropGuessRules.stageRarities
    private let answer = "Starboy"

    private var rarity: String { DropGuessRules.rarity(forStage: stage, rarities: rarities) }
    private var rarityColor: Color { RarityColors.swiftUIColor(for: rarity) }

    var body: some View {
        VStack(spacing: 18) {
            SoundcheckStageBar(
                stagesMs: stages,
                rarities: rarities,
                currentStage: stage,
                isPlaying: !won,
                guesses: guesses,
                accent: OnboardingStyle.accent
            )

            // The clip: bars that move while it plays.
            HStack(alignment: .center, spacing: 5) {
                ForEach(0..<22, id: \.self) { bar in
                    let tall = CGFloat(14 + (bar * 37 % 46))
                    Capsule()
                        .fill(won ? rarityColor : Color.white.opacity(0.85))
                        .frame(width: 5, height: won ? tall * 0.55 : (beat ? tall : max(8, 60 - tall)))
                        .animation(
                            won ? .easeOut(duration: 0.3)
                                : .easeInOut(duration: 0.38).repeatForever(autoreverses: true).delay(Double(bar % 5) * 0.05),
                            value: beat
                        )
                }
            }
            .frame(height: 64)

            VStack(spacing: 4) {
                Text(won ? "YOUR CARD IS" : "NAME IT NOW FOR")
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(1.5)
                    .foregroundColor(.white.opacity(0.6))
                Text(RarityColors.displayName(for: rarity).uppercased())
                    .font(.monumentExtended(size: won ? 26 : 20))
                    .foregroundColor(rarityColor)
                    .shadow(color: rarityColor.opacity(won ? 0.7 : 0), radius: 14)
                    .contentTransition(.opacity)
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.65), value: won)
            .animation(.easeInOut(duration: 0.25), value: stage)

            HStack(spacing: 8) {
                Image(systemName: won ? "checkmark.circle.fill" : "magnifyingglass")
                    .foregroundColor(won ? OnboardingStyle.accent : .white.opacity(0.5))
                Text(typed.isEmpty ? "Search this artist's songs" : typed)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(typed.isEmpty ? .white.opacity(0.4) : .white)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(Color.white.opacity(0.08))
            .cornerRadius(12)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .task { await run() }
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func type(_ text: String) async {
        typed = ""
        for character in text {
            guard !Task.isCancelled else { return }
            typed.append(character)
            await pause(0.07)
        }
    }

    private func run() async {
        beat = true
        while !Task.isCancelled {
            stage = 0
            guesses = []
            typed = ""
            won = false
            await pause(1.6)
            guard !Task.isCancelled else { return }

            // A wrong answer at the first clip: on to a longer one, for a lower rarity.
            await type("Die For You")
            await pause(0.35)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            withAnimation(.easeInOut(duration: 0.25)) {
                guesses.append(SoundcheckGuess(stage: 0, skipped: false, correct: false, title: nil, artistName: nil))
                stage = min(1, stages.count - 1)
                typed = ""
            }
            await pause(1.7)
            guard !Task.isCancelled else { return }

            // The right answer: this stage's rarity is the card's.
            await type(answer)
            await pause(0.35)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            guesses.append(SoundcheckGuess(stage: stage, skipped: false, correct: true, title: answer, artistName: nil))
            won = true
            await pause(3.0)
        }
    }
}
