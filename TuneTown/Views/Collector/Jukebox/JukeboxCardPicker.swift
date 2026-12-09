import SwiftUI

/// A sheet listing the player's cards, to pick one for a station slot. Cards already on the
/// station are dimmed and can't be picked twice.
struct JukeboxCardPicker: View {
    let takenIds: Set<Int>
    let onPick: (UserCard) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var cards: [UserCard] = []
    @State private var query = ""
    @State private var isLoading = true
    @State private var errorMessage: String?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    private var filtered: [UserCard] {
        let trimmed = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return cards }
        return cards.filter {
            $0.trackName.lowercased().contains(trimmed) || $0.artistName.lowercased().contains(trimmed)
        }
    }

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()
                if isLoading {
                    ProgressView().tint(.white)
                } else if cards.isEmpty {
                    VStack(spacing: 10) {
                        CollectorErrorText(message: errorMessage)
                        Text("Open a crate to get cards for your jukebox.")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .padding()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 14) {
                            TextField("Search your cards", text: $query)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 12).fill(CollectorStyle.panel))
                                .foregroundColor(.white)
                                .autocorrectionDisabled()
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(filtered) { card in
                                    cell(card)
                                }
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle("Pick a card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") { dismiss() }.foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
        .task { await load() }
    }

    private func cell(_ card: UserCard) -> some View {
        let taken = takenIds.contains(card.id)
        let playable = card.jukeboxTrack != nil
        return VStack(spacing: 4) {
            CardView(card: card, cardWidth: 100, cardHeight: 155, onPress: {
                guard !taken, playable else { return }
                onPick(card)
                dismiss()
            }, enableScrollAnimation: false, borderWidth: 6, animationsPaused: true)
            Text(card.trackName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .opacity(taken || !playable ? 0.35 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(card.trackName) by \(card.artistName)\(taken ? ", already on your station" : "")")
        .accessibilityAddTraits(.isButton)
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            cards = try await JukeboxService.myCards()
        } catch {
            errorMessage = "Couldn't load your cards. Please try again."
        }
    }
}
