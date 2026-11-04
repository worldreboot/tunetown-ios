import SwiftUI

/// Shows the chance of each rarity per drop for a crate, so players see the odds before buying.
struct CrateOddsView: View {
    let crateId: Int

    @State private var odds: [CrateRarityOdds] = []
    @State private var isLoading = true
    @State private var failed = false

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
                Text("Odds aren't available for this crate right now.")
                    .font(.system(size: 12))
                    .foregroundColor(.gray)
            } else {
                ForEach(odds) { row in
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
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06))
        .cornerRadius(12)
        .task(id: crateId) {
            await load()
        }
    }

    private func load() async {
        isLoading = true
        failed = false
        do {
            odds = try await CrateService.shared.fetchCrateOdds(crateId: crateId)
        } catch {
            print("❌ [CrateOddsView] Failed to load odds: \(error)")
            failed = true
        }
        isLoading = false
    }

    private func percent(_ chance: Double) -> String {
        let value = chance * 100
        if value > 0 && value < 0.1 { return "<0.1%" }
        return String(format: value < 10 ? "%.1f%%" : "%.0f%%", value)
    }

    private func color(for rarity: String) -> Color {
        switch normalizeRarity(rarity) {
        case "epic": return Color(red: 1.0, green: 0.84, blue: 0.0)
        case "rare": return Color(red: 0.29, green: 0.56, blue: 0.89)
        case "uncommon": return Color(red: 0.11, green: 0.73, blue: 0.33)
        default: return Color(red: 0.66, green: 0.66, blue: 0.66)
        }
    }
}
