import SwiftUI

/// Digging through one crate: the sleeves in a row to flip through, peek chips for the sleeve at
/// the front, and the Pull button with what it costs.
struct CrateDigSessionView: View {
    @ObservedObject var model: CrateDigViewModel

    private let sleeveSize: CGFloat = 210

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session = model.session {
                VStack(spacing: 14) {
                    header(session)
                    Spacer(minLength: 0)
                    CrateDigCarousel(count: session.sleeveCount, index: $model.centredIndex, itemSize: sleeveSize) { index, isCentred in
                        CrateDigSleeveView(
                            number: index + 1,
                            stickers: session.peeks(at: index),
                            size: sleeveSize,
                            isCentred: isCentred
                        )
                    }
                    flipControls(session)
                    Spacer(minLength: 0)
                    peekPanel(session)
                    CollectorErrorText(message: model.errorMessage)
                    pullButton(session)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: model.centredIndex) { _ in
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    private func header(_ session: DigSession) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(session.bucketLabel) crate")
                    .font(.monumentExtended(size: 20))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("Flip through, peek, then pull one.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
            if let balance = model.balance {
                CrateDigCoinBadge(amount: balance)
            }
        }
        .padding(.top, 8)
    }

    private func flipControls(_ session: DigSession) -> some View {
        HStack(spacing: 18) {
            Button {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                    model.centredIndex = max(model.centredIndex - 1, 0)
                }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .disabled(model.centredIndex == 0)
            .accessibilityLabel("Previous sleeve")

            Text("Sleeve \(model.centredIndex + 1) of \(session.sleeveCount)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.8))
                .monospacedDigit()

            Button {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                    model.centredIndex = min(model.centredIndex + 1, session.sleeveCount - 1)
                }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .disabled(model.centredIndex >= session.sleeveCount - 1)
            .accessibilityLabel("Next sleeve")
        }
        .foregroundColor(.white)
    }

    private func peekPanel(_ session: DigSession) -> some View {
        CollectorPanel(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("PEEK AT SLEEVE \(model.centredIndex + 1)")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(1.5)
                        .foregroundColor(.white.opacity(0.55))
                    Spacer(minLength: 0)
                    Text(peekCounterText(session))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(session.nextPeekCost > 0 ? CollectorStyle.gold : Color(red: 0.45, green: 0.9, blue: 0.6))
                }
                HStack(spacing: 8) {
                    ForEach(DigAttribute.allCases) { attribute in
                        peekChip(attribute, session: session)
                    }
                }
            }
        }
    }

    private func peekCounterText(_ session: DigSession) -> String {
        if session.nextPeekCost <= 0 {
            return "\(session.freePeeksLeft) of \(session.freePeeks) free peeks left"
        }
        return "\(Int(session.nextPeekCost)) coins a peek"
    }

    private func peekChip(_ attribute: DigAttribute, session: DigSession) -> some View {
        let revealed: DigPeek? = session.peek(at: model.centredIndex, attribute: attribute.rawValue)
        let isLoading: Bool = model.isBusy("peek-\(attribute.rawValue)")
        let label: String = chipLabel(attribute, revealed: revealed)
        let icon: String = revealed == nil ? attribute.systemImage : "checkmark"
        let textColor: Color = revealed == nil ? Color.white : Color.black
        let fill: Color = revealed == nil ? Color.white.opacity(0.1) : Color.white.opacity(0.85)
        let isDisabled: Bool = revealed != nil || model.busyAction != nil
        return Button {
            Task { await model.peek(attribute) }
        } label: {
            HStack(spacing: 5) {
                if isLoading {
                    ProgressView().tint(.white).scaleEffect(0.7)
                } else {
                    Image(systemName: icon).font(.system(size: 11, weight: .bold))
                }
                Text(label)
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundColor(textColor)
            .padding(.vertical, 9)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(fill))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(chipAccessibilityLabel(attribute, revealed: revealed))
        .accessibilityHint(chipAccessibilityHint(revealed: revealed, session: session))
    }

    private func chipLabel(_ attribute: DigAttribute, revealed: DigPeek?) -> String {
        guard let revealed else { return attribute.title }
        return revealed.isUnknown ? "\(attribute.title) ?" : revealed.stickerText
    }

    private func chipAccessibilityLabel(_ attribute: DigAttribute, revealed: DigPeek?) -> String {
        guard let revealed else { return "Peek at the \(attribute.title.lowercased())" }
        return "\(attribute.title): \(revealed.isUnknown ? "unknown" : revealed.stickerText)"
    }

    private func chipAccessibilityHint(revealed: DigPeek?, session: DigSession) -> String {
        if revealed != nil { return "" }
        return session.nextPeekCost > 0 ? "Costs \(Int(session.nextPeekCost)) coins" : "Free"
    }

    private func pullButton(_ session: DigSession) -> some View {
        let price = session.nextPullCost > 0 ? "\(Int(session.nextPullCost)) coins" : "free token"
        let cantAfford = session.nextPullCost > 0 && (model.balance ?? 0) < session.nextPullCost
        return VStack(spacing: 6) {
            CollectorPrimaryButton(
                title: "Pull #\(model.centredIndex + 1) · \(price)",
                systemImage: session.nextPullCost > 0 ? "dollarsign.circle.fill" : "ticket.fill",
                isLoading: model.isBusy("pull"),
                isDisabled: model.busyAction != nil || cantAfford
            ) {
                Task { await model.pull() }
            }
            if cantAfford {
                Text("Not enough coins for another pull today. Your free token comes back tomorrow.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
        }
    }
}

/// After the pull: every sleeve in the crate, face up, with the pulled card marked.
struct CrateDigFaceUpView: View {
    @ObservedObject var model: CrateDigViewModel

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        CollectorScreen(
            title: "The whole crate",
            subtitle: model.session.map { "Everything that was in the \($0.bucketLabel) crate." }
        ) {
            if let sleeves = model.session?.sleeves {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(sleeves) { sleeve in
                        VStack(spacing: 5) {
                            CardFaceView(card: sleeve.toUserCard(), cardWidth: 100, cardHeight: 155, borderWidth: 6)
                                .frame(width: 100, height: 155)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10)
                                        .stroke(sleeve.isPulled ? CollectorStyle.gold : Color.clear, lineWidth: 3)
                                )
                                .opacity(sleeve.isPulled ? 1 : 0.82)
                            Text(sleeve.isPulled ? "YOURS · #\(sleeve.index + 1)" : "#\(sleeve.index + 1)")
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundColor(sleeve.isPulled ? CollectorStyle.gold : .white.opacity(0.55))
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            "Sleeve \(sleeve.index + 1): \(sleeve.title) by \(sleeve.artistName), \(RarityColors.displayName(for: sleeve.rarity))\(sleeve.isPulled ? ", your pull" : "")"
                        )
                    }
                }
            }
            CollectorPrimaryButton(title: "Dig another crate", systemImage: "opticaldisc") {
                model.backToCrates()
            }
            .padding(.top, 6)
        }
    }
}
