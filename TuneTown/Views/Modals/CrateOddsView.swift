import SwiftUI

/// Shows the chance of each rarity per drop for a crate, so players see the odds before buying.
struct CrateOddsView: View {
    /// The crate's `artistSpotifyId` (a Spotify ID, a Deezer ID or "deezer_<id>").
    let artistId: String
    /// Called with `true` once odds have loaded, `false` while loading or when they can't be shown,
    /// so the purchase screen only sells a crate whose odds the player has seen.
    var onAvailabilityChange: ((Bool) -> Void)? = nil

    @State private var odds: [CrateRarityOdds] = []
    @State private var isLoading = true
    @State private var failed = false
    /// Album-set boost to rare+ odds for this player (Record Store), 0 without one.
    @State private var boostPercent: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Drop Odds")
                .font(.monumentExtended(size: 14))
                .foregroundColor(.white)

            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .frame(maxWidth: .infinity)
            } else if failed || odds.isEmpty {
                Text("Odds aren't available for this crate right now, so it can't be bought yet. Try again in a moment.")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
                Button("Retry") {
                    Task { await load() }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
            } else {
                ForEach(RecordStoreBoost.apply(boostPercent, to: odds)) { row in
                    HStack {
                        Circle()
                            .fill(color(for: row.rarity))
                            .frame(width: 10, height: 10)
                        Text(row.rarity.capitalized)
                            .font(.monumentExtended(size: 13))
                            .foregroundColor(.white)
                        Spacer()
                        Text(percent(row.chance))
                            .font(.monumentExtended(size: 13))
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
                Text(FeatureFlagService.shared.isOn(.soundcheck)
                     ? "Chance per song drop: which songs come up and their normal rarity."
                     : "Chance per song drop.")
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
                if boostPercent > 0 {
                    Label("Your Vinyl Shelf boosts rare and epic odds by \(Int(boostPercent))% for this artist (included above).", systemImage: "opticaldisc.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(CollectorStyle.gold)
                }
            }

            if FeatureFlagService.shared.isOn(.soundcheck) {
                dropGuessSection
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06))
        .cornerRadius(12)
        .task(id: artistId) {
            await load()
        }
    }

    /// The drop guess: each card's song is random (the odds above), but its rarity is set by how
    /// fast the player names it. Stages and rarities come from the `soundcheck` flag config.
    private var dropGuessSection: some View {
        let stages = DropGuessRules.stagesMs
        let rarities = DropGuessRules.stageRarities
        return VStack(alignment: .leading, spacing: 8) {
            Divider().background(Color.white.opacity(0.15))
                .padding(.vertical, 2)
            Label("Name that song", systemImage: "waveform")
                .font(.monumentExtended(size: 13))
                .foregroundColor(.white)
            Text("The song you get is random, but its rarity is up to you: after you pick a card you hear its first second and name the song. Skip to hear more. The faster you name it, the rarer the card.")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(stages.enumerated()), id: \.offset) { index, ms in
                let rarity = DropGuessRules.rarity(forStage: index, rarities: rarities)
                HStack {
                    Circle()
                        .fill(color(for: rarity))
                        .frame(width: 10, height: 10)
                    Text("Named in \(SoundcheckShare.seconds(ms))")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text(RarityColors.displayName(for: rarity))
                        .font(.monumentExtended(size: 13))
                        .foregroundColor(color(for: rarity))
                }
            }
            Text("Miss every stage and you still keep the card, as \(RarityColors.displayName(for: "common")).")
                .font(.system(size: 11))
                .foregroundColor(.gray)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        isLoading = true
        failed = false
        onAvailabilityChange?(false)
        do {
            odds = try await CrateService.shared.fetchArtistOdds(artistId: artistId)
            if FeatureFlagService.shared.isOn(.bountiesSets) {
                boostPercent = (try? await RecordStoreService.shared.artistBoost(artistId: artistId).boostPercent) ?? 0
            }
        } catch {
            print("❌ [CrateOddsView] Failed to load odds: \(error)")
            failed = true
        }
        isLoading = false
        onAvailabilityChange?(!failed && !odds.isEmpty)
    }

    private func percent(_ chance: Double) -> String {
        let value = chance * 100
        if value > 0 && value < 0.1 { return "<0.1%" }
        return String(format: value < 10 ? "%.1f%%" : "%.0f%%", value)
    }

    private func color(for rarity: String) -> Color {
        RarityColors.swiftUIColor(for: rarity)
    }
}
