import SwiftUI

/// The bounty board: everyone's open "looking for" posts, the ones the player can fill, and their
/// own. Filling swaps cards at once on the server; posting opens PostBountyView.
struct BountyBoardView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case canFill = "I can fill"
        case mine = "Mine"

        var id: String { rawValue }

        var serverValue: String {
            switch self {
            case .all: return "all"
            case .canFill: return "can_fill"
            case .mine: return "mine"
            }
        }
    }

    @State private var filter: Filter = .all
    @State private var bounties: [Bounty] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showPost = false
    @State private var fillTarget: Bounty?
    @State private var cancellingId: Int?
    @State private var reveal: BountyFillResult?

    var body: some View {
        VStack(spacing: 14) {
            CollectorPrimaryButton(title: "Post a bounty", systemImage: "plus") {
                showPost = true
            }

            Picker("Filter", selection: $filter) {
                ForEach(Filter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)

            CollectorErrorText(message: errorMessage)

            if isLoading && bounties.isEmpty {
                ProgressView().tint(.white).padding(.top, 20)
            } else if bounties.isEmpty {
                CollectorPanel {
                    Text(emptyText)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(bounties) { bounty in
                        BountyRow(
                            bounty: bounty,
                            isCancelling: cancellingId == bounty.id,
                            onFill: { fillTarget = bounty },
                            onCancel: { Task { await cancel(bounty) } }
                        )
                    }
                }
            }
        }
        .task(id: filter) { await load() }
        .sheet(isPresented: $showPost) {
            PostBountyView {
                showPost = false
                filter = .mine
                Task { await load() }
            }
        }
        .sheet(item: $fillTarget) { bounty in
            BountyFillView(bounty: bounty) { result in
                fillTarget = nil
                reveal = result
                Task { await load() }
            }
        }
        .fullScreenCover(item: Binding(
            get: { reveal.flatMap { result in result.receivedCards.first.map { RevealItem(card: $0, result: result) } } },
            set: { if $0 == nil { reveal = nil } }
        )) { item in
            CollectorRevealView(
                card: item.card.toGrantedCard(),
                headline: "Bounty filled",
                detail: revealDetail(item.result)
            ) {
                reveal = nil
            }
        }
    }

    private struct RevealItem: Identifiable {
        let card: StoreCard
        let result: BountyFillResult
        var id: Int { card.userDropId }
    }

    private var emptyText: String {
        switch filter {
        case .all: return "No open bounties yet. Post the first one."
        case .canFill: return "None of your cards match an open bounty right now."
        case .mine: return "You haven't posted any bounties."
        }
    }

    private func revealDetail(_ result: BountyFillResult) -> String {
        var parts: [String] = []
        let others = result.receivedCards.count - 1
        if others > 0 { parts.append("+\(others) more card\(others == 1 ? "" : "s")") }
        if result.receivedCoins > 0 { parts.append("+\(result.receivedCoins) coins") }
        return parts.isEmpty ? "It's in your collection." : parts.joined(separator: " and ") + " added to your collection."
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            bounties = try await RecordStoreService.shared.listBounties(filter: filter.serverValue)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func cancel(_ bounty: Bounty) async {
        cancellingId = bounty.id
        errorMessage = nil
        do {
            _ = try await RecordStoreService.shared.cancel(bountyId: bounty.id)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
        cancellingId = nil
    }
}

/// One bounty: who posted it, what they offer, what they want.
private struct BountyRow: View {
    let bounty: Bounty
    let isCancelling: Bool
    let onFill: () -> Void
    let onCancel: () -> Void

    var body: some View {
        CollectorPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(bounty.isMine ? "Your bounty" : "@\(bounty.username ?? "player")")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.8))
                    Spacer()
                    if !bounty.isOpen {
                        Text(bounty.status.capitalized)
                            .font(.system(size: 11, weight: .heavy))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                            .foregroundColor(.white.opacity(0.8))
                    }
                }

                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("OFFERING")
                            .font(.system(size: 10, weight: .heavy))
                            .tracking(1.5)
                            .foregroundColor(.white.opacity(0.5))
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(bounty.offeredCards) { card in
                                    CardView(card: card.toUserCard(), cardWidth: 58, cardHeight: 90, onPress: {}, enableScrollAnimation: false, borderWidth: 4, isInteractive: false)
                                        .frame(width: 58, height: 90)
                                }
                                if bounty.offeredCoins > 0 {
                                    VStack(spacing: 4) {
                                        Image(systemName: "dollarsign.circle.fill")
                                            .font(.system(size: 22))
                                            .foregroundColor(CollectorStyle.gold)
                                        Text("\(bounty.offeredCoins)")
                                            .font(.system(size: 13, weight: .bold, design: .rounded))
                                            .foregroundColor(.white)
                                    }
                                    .frame(width: 58, height: 90)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel("\(bounty.offeredCoins) coins")
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: "arrow.left.arrow.right")
                        .foregroundColor(.white.opacity(0.4))
                        .padding(.top, 40)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("WANTS")
                            .font(.system(size: 10, weight: .heavy))
                            .tracking(1.5)
                            .foregroundColor(.white.opacity(0.5))
                        HStack(spacing: 8) {
                            BountyArtwork(url: bounty.wantTrackCoverUrl ?? bounty.wantArtistImageUrl, size: 44, circle: bounty.wantTrackId == nil)
                            Text(bounty.wantSummary)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text("\(RecordStoreRarity.label(for: bounty.wantMinRarity)) or better")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(RarityColors.swiftUIColor(for: bounty.wantMinRarity))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let note = bounty.note, !note.isEmpty {
                    Text("\u{201C}\(note)\u{201D}")
                        .font(.system(size: 12, weight: .medium))
                        .italic()
                        .foregroundColor(.white.opacity(0.7))
                }

                if bounty.isMine && bounty.isOpen {
                    Button(action: onCancel) {
                        HStack {
                            if isCancelling { ProgressView().tint(.white) }
                            Text("Cancel and take back")
                                .font(.system(size: 13, weight: .bold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1))
                    }
                    .disabled(isCancelling)
                } else if bounty.isOpen && bounty.myMatchCount > 0 {
                    CollectorPrimaryButton(title: "Fill it", systemImage: "checkmark.seal.fill", action: onFill)
                }
            }
        }
    }
}

/// Square or round artwork with a music-note placeholder.
struct BountyArtwork: View {
    let url: String?
    var size: CGFloat = 44
    var circle = false

    var body: some View {
        Group {
            if let url, let parsed = URL(string: url) {
                CachedAsyncImage(url: parsed) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: circle ? size / 2 : 8))
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        ZStack {
            Color.white.opacity(0.08)
            Image(systemName: "music.note").foregroundColor(.white.opacity(0.4))
        }
    }
}

/// Picks which of the player's matching cards to trade, then fills the bounty.
struct BountyFillView: View {
    let bounty: Bounty
    let onFilled: (BountyFillResult) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var matches: [StoreCard] = []
    @State private var selected: StoreCard?
    @State private var isLoading = true
    @State private var isFilling = false
    @State private var errorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    var body: some View {
        NavigationView {
            CollectorScreen(title: "Fill bounty", subtitle: "You give one card and get \(bounty.offerSummary).") {
                CollectorPanel {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("They want").font(.system(size: 12, weight: .heavy)).foregroundColor(.white.opacity(0.5))
                        Text(bounty.wantSummary).font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if isLoading {
                    ProgressView().tint(.white)
                } else if matches.isEmpty {
                    Text("You don't have a matching card any more.")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.7))
                } else {
                    Text("Pick the card to give")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.7))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(matches) { card in
                            CardView(card: card.toUserCard(), cardWidth: 96, cardHeight: 149, onPress: { selected = card }, enableScrollAnimation: false, borderWidth: 6)
                                .frame(width: 96, height: 149)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(selected == card ? CollectorStyle.pink : Color.clear, lineWidth: 3)
                                        .allowsHitTesting(false)
                                )
                                .accessibilityAddTraits(.isButton)
                                .accessibilityLabel("\(card.title ?? "Card"), \(RarityColors.displayName(for: card.rarity))")
                            .accessibilityAddTraits(selected == card ? .isSelected : [])
                        }
                    }
                }

                CollectorErrorText(message: errorMessage)

                CollectorPrimaryButton(
                    title: selected == nil ? "Pick a card" : "Trade it",
                    systemImage: "arrow.left.arrow.right",
                    isLoading: isFilling,
                    isDisabled: selected == nil
                ) {
                    Task { await fill() }
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundColor(.white)
                }
            }
        }
        .navigationViewStyle(.stack)
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        do {
            matches = try await RecordStoreService.shared.matches(bountyId: bounty.id)
            selected = matches.count == 1 ? matches.first : nil
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func fill() async {
        guard let selected else { return }
        isFilling = true
        errorMessage = nil
        do {
            let result = try await RecordStoreService.shared.fulfill(bountyId: bounty.id, dropId: selected.userDropId)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onFilled(result)
        } catch {
            errorMessage = error.localizedDescription
        }
        isFilling = false
    }
}
