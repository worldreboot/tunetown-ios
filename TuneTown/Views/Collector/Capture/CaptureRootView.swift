import SwiftUI

/// Entry screen for rhythm captures, opened from Home's Play section. A ticket finds a rare or
/// legendary song; the player keeps it only by surviving its chorus in the rhythm game.
struct CaptureRootView: View {
    @StateObject private var model = CaptureViewModel()
    @State private var showFight = false
    @State private var fightContext: CaptureFightContext?

    var body: some View {
        ZStack {
            CollectorScreen(title: "Capture", subtitle: "Rare songs don't come quietly. Survive the chorus to keep one.") {
                if model.isLoading {
                    ProgressView().tint(.white).padding(.top, 40)
                } else if let encounter = model.encounter {
                    encounterView(encounter)
                } else {
                    ticketsPanel
                    rulesPanel
                }
                CollectorErrorText(message: model.errorMessage)
            }

            if let result = model.result {
                resultView(result)
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: model.result)
        .task { await model.load() }
        .fullScreenCover(isPresented: $showFight, onDismiss: {
            // Leaving a fight early still used an attempt; show what is left.
            if model.result == nil { Task { await model.load() } }
        }) {
            if let fightContext {
                NavigationView {
                    RhythmGameView(capture: fightContext) { result in
                        showFight = false
                        model.finishFight(result)
                    }
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Close") { showFight = false }
                                .foregroundColor(.white)
                                .accessibilityHint("Leaving the fight uses up this attempt")
                        }
                    }
                }
                .navigationViewStyle(.stack)
            }
        }
    }

    // MARK: - Tickets

    private var ticketsPanel: some View {
        CollectorPanel {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "ticket.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(CollectorStyle.gold)
                    Text(model.tickets == 1 ? "1 capture ticket" : "\(model.tickets) capture tickets")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Spacer()
                }
                .accessibilityElement(children: .combine)

                if model.freeAvailable {
                    CollectorPrimaryButton(
                        title: "Claim free ticket",
                        systemImage: "gift.fill",
                        isLoading: model.isWorking
                    ) {
                        Task { await model.claimTicket() }
                    }
                } else {
                    Text("Your next free ticket arrives tomorrow.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                CollectorPrimaryButton(
                    title: "Find an encounter",
                    systemImage: "bolt.fill",
                    isLoading: model.isWorking,
                    isDisabled: model.tickets == 0
                ) {
                    Task { await model.startEncounter() }
                }
            }
        }
    }

    private var rulesPanel: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 8) {
                Text("HOW IT WORKS")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(2)
                    .foregroundColor(.white.opacity(0.55))
                rule("sparkles", "A ticket finds a rare or legendary song from your artist goal or the artists you collect.")
                rule("waveform", "Fight it through the chorus in the rhythm game.")
                rule("checkmark.seal.fill", "Hit \(model.fullAccuracy)% to capture it. From \(model.partialAccuracy)% it's yours a tier lower. Below that, it escapes.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func rule(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(CollectorStyle.pink)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Encounter

    private func encounterView(_ encounter: CaptureEncounter) -> some View {
        let rarityColor = RarityColors.swiftUIColor(for: encounter.rolledRarity)
        return VStack(spacing: 16) {
            Text("ENCOUNTER")
                .font(.system(size: 12, weight: .heavy))
                .tracking(3)
                .foregroundColor(.white.opacity(0.6))

            ZStack {
                RarityRevealGlow(rarityTier: encounter.rolledRarity, isActive: true, diameter: 340)
                CachedAsyncImage(url: encounter.coverUrl.flatMap(URL.init(string:))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Color.white.opacity(0.08)
                            .overlay(Image(systemName: "music.note").font(.system(size: 40)).foregroundColor(.white.opacity(0.4)))
                    }
                }
                .frame(width: 190, height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(rarityColor, lineWidth: 3))
                .shadow(color: rarityColor.opacity(0.6), radius: 20)
                .accessibilityHidden(true)
            }
            .frame(height: 260)

            VStack(spacing: 6) {
                Text("A WILD \(RarityColors.displayName(for: encounter.rolledRarity).uppercased()) APPEARS")
                    .font(.system(size: 13, weight: .heavy))
                    .tracking(2)
                    .foregroundColor(rarityColor)
                Text(encounter.title ?? "Unknown song")
                    .font(.monumentExtended(size: 20))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Text(encounter.artistName ?? "")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.7))
            }
            .accessibilityElement(children: .combine)

            CollectorPanel {
                VStack(spacing: 8) {
                    Text("Survive \(encounter.windowSeconds) seconds of the chorus")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                    Text("\(model.fullAccuracy)% captures it. \(model.partialAccuracy)% and it slips a tier. Less, and it escapes.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                    if encounter.attempts > 0 {
                        Text(encounter.attemptsLeft == 1 ? "1 attempt left" : "\(encounter.attemptsLeft) attempts left")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(CollectorStyle.gold)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            CollectorPrimaryButton(title: "Fight", systemImage: "bolt.fill", isDisabled: encounter.attemptsLeft == 0) {
                // The native rhythm renderer is portrait-only.
                AppDelegate.setOrientationLock(.portrait)
                fightContext = encounter.fightContext
                showFight = true
            }
        }
    }

    // MARK: - Result

    @ViewBuilder
    private func resultView(_ result: CaptureFightResult) -> some View {
        let rolledName = RarityColors.displayName(for: result.rolledRarity)
        if let card = result.card, result.outcome == "captured" {
            CollectorRevealView(
                card: card,
                headline: "Captured!",
                detail: "\(result.accuracyPercent)% accuracy. The \(rolledName.lowercased()) is yours."
            ) { model.result = nil }
        } else if let card = result.card {
            CollectorRevealView(
                card: card,
                headline: "Caught, barely",
                detail: "\(result.accuracyPercent)% accuracy. It slipped from \(rolledName) to \(RarityColors.displayName(for: card.rarity)) as you caught it."
            ) { model.result = nil }
        } else {
            ZStack {
                Color.black.opacity(0.94).ignoresSafeArea()
                VStack(spacing: 16) {
                    Image(systemName: "wind")
                        .font(.system(size: 54, weight: .bold))
                        .foregroundColor(.white.opacity(0.8))
                        .accessibilityHidden(true)
                    Text("It escaped")
                        .font(.monumentExtended(size: 24))
                        .foregroundColor(.white)
                    Text("\(result.accuracyPercent)% accuracy. You needed \(model.partialAccuracy)% to hold on to it.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    CollectorPrimaryButton(title: "OK") { model.result = nil }
                        .padding(.horizontal, 40)
                }
            }
        }
    }
}
