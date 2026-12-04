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
                Text("Chance per song drop.")
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
                if boostPercent > 0 {
                    Label("Your Vinyl Shelf boosts rare and epic odds by \(Int(boostPercent))% for this artist (included above).", systemImage: "opticaldisc.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(CollectorStyle.gold)
                }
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
