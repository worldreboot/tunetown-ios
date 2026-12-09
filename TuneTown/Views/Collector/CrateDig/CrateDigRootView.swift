import SwiftUI

/// Crate digging: pick a genre crate, flip through 20 face-down vinyl sleeves, peek at a few facts
/// (year, genre, BPM), then spend a token to pull the one that sounds promising. After the reveal
/// the whole crate is turned face up, so the player sees what else was in there.
struct CrateDigRootView: View {
    @StateObject private var model = CrateDigViewModel()
    @State private var crateToSwitchTo: DigCrate?

    var body: some View {
        ZStack {
            switch model.phase {
            case .loading:
                CollectorScreen(title: "Crate Digging", subtitle: "Dig through 20 mystery sleeves") {
                    ProgressView().tint(.white).padding(.top, 60)
                }
            case .picker:
                picker
            case .digging:
                CrateDigSessionView(model: model)
            case let .revealing(card):
                CrateDigSessionView(model: model)
                CollectorRevealView(
                    card: card,
                    headline: "Pulled from the crate",
                    detail: "Sleeve #\((model.session?.pulledIndex ?? 0) + 1). Let's see what else was in there.",
                    onDone: { withAnimation { model.finishReveal() } }
                )
                .transition(.opacity)
            case .faceUp:
                CrateDigFaceUpView(model: model)
            }
        }
        .toolbar {
            if model.phase == .digging || model.phase == .faceUp {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        model.backToCrates()
                    } label: {
                        Label("Crates", systemImage: "chevron.left")
                            .labelStyle(.titleAndIcon)
                    }
                    .foregroundColor(.white)
                    .accessibilityLabel("Back to the crates")
                }
            }
        }
        .task { await model.load() }
    }

    // MARK: - Crate picker

    private var picker: some View {
        CollectorScreen(title: "Crate Digging", subtitle: "Pick a crate, flip through 20 mystery sleeves and pull the one that sounds right.") {
            tokenPanel

            if let open = model.openSession {
                CollectorPanel {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("You're halfway through the \(open.bucketLabel) crate")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Text("\(open.peeks.count) peek\(open.peeks.count == 1 ? "" : "s") so far. Your sleeves are waiting.")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.65))
                        CollectorPrimaryButton(title: "Keep digging", systemImage: "opticaldisc") {
                            model.resume()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            CollectorErrorText(message: model.errorMessage)

            if model.crates.isEmpty {
                CollectorPanel {
                    Text("The crates are being restocked. Check back soon.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .frame(maxWidth: .infinity)
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(model.crates) { crate in
                        Button {
                            choose(crate)
                        } label: {
                            CrateTile(crate: crate, isOpen: model.openSession?.bucket == crate.key, isLoading: model.isBusy("start"))
                        }
                        .buttonStyle(.plain)
                        .disabled(model.busyAction != nil)
                        .accessibilityLabel("\(crate.label) crate")
                        .accessibilityHint(model.openSession?.bucket == crate.key ? "Continue your dig" : "Start digging")
                    }
                }
            }
        }
        .confirmationDialog(
            "Leave your \(model.openSession?.bucketLabel ?? "") dig?",
            isPresented: Binding(get: { crateToSwitchTo != nil }, set: { if !$0 { crateToSwitchTo = nil } }),
            titleVisibility: .visible
        ) {
            if let crate = crateToSwitchTo {
                Button("Dig in \(crate.label) instead", role: .destructive) {
                    Task { await model.start(crate, abandonOpen: true) }
                }
            }
            Button("Keep my dig", role: .cancel) {}
        } message: {
            Text("Its sleeves go back on the shelf unseen, and your peeks are lost.")
        }
    }

    private var tokenPanel: some View {
        CollectorPanel {
            HStack(spacing: 12) {
                Image(systemName: "ticket.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(CollectorStyle.gold)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.08)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.freeTokensLeft > 0 ? "Free dig token ready" : "Today's free token is used")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text(model.freeTokensLeft > 0
                         ? "Your next pull is on the house."
                         : "Extra pulls cost \(Int(model.tokenCost)) coins. A new free token every day.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                }
                Spacer(minLength: 0)
                if let balance = model.balance {
                    CrateDigCoinBadge(amount: balance)
                }
            }
        }
    }

    private func choose(_ crate: DigCrate) {
        if let open = model.openSession, open.bucket != crate.key {
            crateToSwitchTo = crate
        } else {
            Task { await model.start(crate) }
        }
    }
}

/// A genre crate in the store: a wooden crate with record tops sticking out.
private struct CrateTile: View {
    let crate: DigCrate
    let isOpen: Bool
    let isLoading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottom) {
                HStack(spacing: 3) {
                    ForEach(0..<6) { i in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(hue: 0.07 + Double(i) * 0.012, saturation: 0.3, brightness: 0.5 + Double(i % 3) * 0.08))
                            .frame(height: 34 + CGFloat((i * 7) % 12))
                    }
                }
                .padding(.horizontal, 10)
                .offset(y: -18)
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.36, blue: 0.2), Color(red: 0.4, green: 0.25, blue: 0.13)], startPoint: .top, endPoint: .bottom))
                    .frame(height: 34)
                    .overlay(
                        Text(crate.label.uppercased())
                            .font(.system(size: 12, weight: .heavy))
                            .tracking(1.5)
                            .foregroundColor(.white.opacity(0.9))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 6)
                    )
            }
            .frame(height: 74, alignment: .bottom)

            HStack {
                Text(isOpen ? "Continue dig" : "\(crate.artistCount) artists")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(isOpen ? CollectorStyle.gold : .white.opacity(0.6))
                Spacer(minLength: 0)
                Image(systemName: isOpen ? "play.fill" : "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(CollectorStyle.panel)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(isOpen ? CollectorStyle.gold.opacity(0.6) : CollectorStyle.panelStroke, lineWidth: 1))
        )
        .opacity(isLoading ? 0.6 : 1)
    }
}

/// The player's coins, as a small capsule.
struct CrateDigCoinBadge: View {
    let amount: Double

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "dollarsign.circle.fill")
                .foregroundColor(CollectorStyle.gold)
                .accessibilityHidden(true)
            Text("\(Int(amount))")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(0.08)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(Int(amount)) coins")
    }
}
