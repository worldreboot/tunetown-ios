import StoreKit
import SwiftUI

/// The app's own paywall, for Pro or for Boost. Lists the plans the App Store returns, buys the
/// chosen one through `SubscriptionStore`, and records each step as an analytics event.
struct NativePaywallView: View {
    let kind: PaywallKind
    /// Where it was opened from ("campaign_trigger", "first_crate_opened"...), for the events.
    let placement: String
    let onClose: () -> Void

    @ObservedObject private var store = SubscriptionStore.shared
    @State private var products: [Product] = []
    @State private var trialEligible: Set<String> = []
    @State private var selectedId: String?
    @State private var isLoading = true
    @State private var isRestoring = false
    @State private var message: String?
    @State private var didPurchase = false

    private static let termsURL = URL(string: "https://worldreboot.github.io/tune64-pages/terms.html")!
    private static let privacyURL = URL(string: "https://worldreboot.github.io/tune64-pages/privacy.html")!

    private var selected: Product? { products.first { $0.id == selectedId } }
    private var isBusy: Bool { store.purchasingProductId != nil || isRestoring }

    private var title: String {
        kind == .pro ? "tune64 Pro" : "Coin Boost"
    }

    private var subtitle: String {
        kind == .pro ? "Open as many packs as you like, and earn coins twice as fast." : "Earn more coins from every song you play."
    }

    private var benefits: [(icon: String, title: String, text: String)] {
        switch kind {
        case .pro:
            return [
                ("shippingbox.fill", "No daily pack limit", "Free players open 5 packs a day. Pro has no limit."),
                ("bitcoinsign.circle.fill", "2x coins", "Every rhythm run pays double."),
                ("bolt.fill", "3x with Boost", "Pro and Boost together pay triple."),
            ]
        case .boost:
            return [
                ("bolt.fill", "1.5x coins", "Every rhythm run pays half as much again."),
                ("bitcoinsign.circle.fill", "3x with Pro", "Boost and Pro together pay triple."),
                ("shippingbox.fill", "More packs, sooner", "More coins fill your goal bar faster."),
            ]
        }
    }

    private var eventProps: [String: EventLogger.Value] {
        [
            "provider": .string("native"),
            "paywall": .string(kind.rawValue),
            "placement": .string(placement),
            "variant": .string(NativePaywalls.variant),
        ]
    }

    private func log(_ name: String, product: Product? = nil, extra: [String: EventLogger.Value] = [:]) {
        var props = eventProps
        if let product { props["product"] = .string(product.id) }
        for (key, value) in extra { props[key] = value }
        EventLogger.log(name, props)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            LinearGradient(
                colors: [OnboardingStyle.accent.opacity(0.45), .clear],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.55)
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white.opacity(0.75))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Close")
                    .disabled(store.purchasingProductId != nil)
                }
                .padding(.horizontal, 8)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        VStack(spacing: 8) {
                            Text(title)
                                .font(.monumentExtended(size: 28))
                                .foregroundColor(.white)
                            Text(subtitle)
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white.opacity(0.75))
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 24)

                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(benefits, id: \.title) { benefit in
                                HStack(alignment: .top, spacing: 14) {
                                    Image(systemName: benefit.icon)
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundColor(OnboardingStyle.accentLight)
                                        .frame(width: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(benefit.title)
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundColor(.white)
                                        Text(benefit.text)
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundColor(.white.opacity(0.65))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .padding(.horizontal, 28)

                        plans
                            .padding(.horizontal, 20)
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                }

                footer
            }
        }
        .preferredColorScheme(.dark)
        .task { await load() }
        .onAppear { log("paywall_shown") }
    }

    // MARK: - Plans

    @ViewBuilder
    private var plans: some View {
        if isLoading {
            ProgressView()
                .tint(.white)
                .frame(height: 120)
        } else if products.isEmpty {
            Text("Plans couldn't be loaded. Check your connection and try again.")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            VStack(spacing: 10) {
                ForEach(products, id: \.id) { product in
                    planRow(product)
                }
            }
        }
    }

    private func planRow(_ product: Product) -> some View {
        let isSelected = product.id == selectedId
        return Button {
            selectedId = product.id
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 20))
                    .foregroundColor(isSelected ? OnboardingStyle.accentLight : .white.opacity(0.4))

                VStack(alignment: .leading, spacing: 3) {
                    Text(Self.planName(product))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                    if let trial = trialText(product) {
                        Text(trial)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(OnboardingStyle.accentLight)
                    }
                }

                Spacer(minLength: 8)

                Text(Self.priceText(product))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 62)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white.opacity(isSelected ? 0.12 : 0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(isSelected ? OnboardingStyle.accentLight : Color.white.opacity(0.12), lineWidth: isSelected ? 2 : 1)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 10) {
            if let message {
                Text(message)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(didPurchase ? OnboardingStyle.accentLight : Color(red: 1, green: 0.55, blue: 0.55))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
            }

            Button(action: buy) {
                ZStack {
                    if store.purchasingProductId != nil {
                        ProgressView().tint(.white)
                    } else {
                        Text(buttonTitle)
                            .font(.monumentExtended(size: 16))
                            .foregroundColor(.white)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(OnboardingStyle.gradient)
                .cornerRadius(28)
                .opacity(selected == nil ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            .disabled(selected == nil || isBusy)
            .padding(.horizontal, 20)

            if let selected {
                Text(Self.renewalText(selected, trial: trialText(selected)))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
            }

            HStack(spacing: 18) {
                Button(isRestoring ? "Restoring..." : "Restore Purchases", action: restore)
                    .disabled(isBusy)
                Link("Terms", destination: Self.termsURL)
                Link("Privacy", destination: Self.privacyURL)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.white.opacity(0.65))
            .tint(.white.opacity(0.65))
            .padding(.bottom, 10)
        }
        .padding(.top, 10)
    }

    private var buttonTitle: String {
        guard let selected else { return "CONTINUE" }
        if trialText(selected) != nil { return "START FREE TRIAL" }
        return selected.type == .autoRenewable ? "SUBSCRIBE" : "BUY"
    }

    // MARK: - Actions

    private func load() async {
        let loaded = await store.products(for: NativePaywalls.productIds(for: kind))
        var eligible: Set<String> = []
        for product in loaded {
            guard let subscription = product.subscription,
                  subscription.introductoryOffer?.paymentMode == .freeTrial else { continue }
            if await subscription.isEligibleForIntroOffer { eligible.insert(product.id) }
        }
        products = loaded
        trialEligible = eligible
        selectedId = loaded.first?.id
        isLoading = false
        if loaded.isEmpty { log("paywall_products_missing") }
    }

    private func buy() {
        guard let product = selected, !isBusy else { return }
        message = nil
        log("purchase_started", product: product)
        Task {
            do {
                switch try await store.purchase(product) {
                case .purchased:
                    didPurchase = true
                    log("purchase_completed", product: product, extra: ["trial": .bool(trialEligible.contains(product.id))])
                    message = kind == .pro ? "You're Pro. Enjoy!" : "Boost is on. Enjoy!"
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    onClose()
                case .awaitingServer:
                    didPurchase = true
                    log("purchase_completed", product: product, extra: ["confirmed": .bool(false)])
                    message = "Thanks! Your purchase went through. It will switch on in a moment."
                    try? await Task.sleep(nanoseconds: 1_800_000_000)
                    onClose()
                case .pending:
                    log("purchase_pending", product: product)
                    message = "Your purchase is waiting for approval. It will switch on by itself once approved."
                case .cancelled:
                    log("purchase_cancelled", product: product)
                case .refused(let reason):
                    log("purchase_failed", product: product, extra: ["reason": .string(reason)])
                    message = reason == "other_account"
                        ? "This Apple ID's plan is already linked to another tune64 account."
                        : "We couldn't switch this on (\(reason)). You have not lost your purchase: contact support and we'll sort it out."
                }
            } catch {
                log("purchase_failed", product: product, extra: ["reason": .string("store_error")])
                message = "The purchase didn't go through. You have not been charged."
            }
        }
    }

    private func restore() {
        guard !isBusy else { return }
        isRestoring = true
        message = nil
        Task {
            await store.restore()
            let hasIt: Bool
            switch kind {
            case .pro: hasIt = (try? await EntitlementService.shared.hasProAccess()) ?? false
            case .boost: hasIt = (try? await EntitlementService.shared.hasActiveBoost()) ?? false
            }
            isRestoring = false
            log("purchase_restored", extra: ["found": .bool(hasIt)])
            if hasIt {
                didPurchase = true
                message = "Restored. Welcome back!"
                try? await Task.sleep(nanoseconds: 900_000_000)
                onClose()
            } else {
                message = "No \(kind == .pro ? "Pro" : "Boost") purchase was found on this Apple ID."
            }
        }
    }

    private func close() {
        if !didPurchase { log("paywall_dismissed") }
        onClose()
    }

    // MARK: - Wording

    private func trialText(_ product: Product) -> String? {
        guard trialEligible.contains(product.id), let offer = product.subscription?.introductoryOffer else { return nil }
        return "\(Self.periodLength(offer.period)) free"
    }

    private static func planName(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else { return "Lifetime" }
        switch period.unit {
        case .year: return "Yearly"
        case .month: return period.value == 1 ? "Monthly" : "Every \(period.value) months"
        case .week: return period.value == 1 ? "Weekly" : "Every \(period.value) weeks"
        case .day: return period.value == 7 ? "Weekly" : "Every \(period.value) days"
        @unknown default: return product.displayName
        }
    }

    private static func priceText(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else { return "\(product.displayPrice) once" }
        return "\(product.displayPrice) / \(periodUnit(period))"
    }

    private static func periodUnit(_ period: Product.SubscriptionPeriod) -> String {
        let unit: String
        switch period.unit {
        case .year: unit = "year"
        case .month: unit = "month"
        case .week: unit = "week"
        case .day: unit = period.value == 7 ? "week" : "day"
        @unknown default: unit = "period"
        }
        if period.value == 1 || (period.unit == .day && period.value == 7) { return unit }
        return "\(period.value) \(unit)s"
    }

    private static func periodLength(_ period: Product.SubscriptionPeriod) -> String {
        let (value, unit): (Int, String)
        switch period.unit {
        case .year: (value, unit) = (period.value, "year")
        case .month: (value, unit) = (period.value, "month")
        case .week: (value, unit) = (period.value, "week")
        case .day: (value, unit) = period.value % 7 == 0 ? (period.value / 7, "week") : (period.value, "day")
        @unknown default: (value, unit) = (period.value, "period")
        }
        return value == 1 ? "1 \(unit)" : "\(value) \(unit)s"
    }

    /// The wording Apple requires next to a subscription's buy button.
    private static func renewalText(_ product: Product, trial: String?) -> String {
        guard product.subscription != nil else {
            return "One payment of \(product.displayPrice). No subscription."
        }
        let price = priceText(product)
        let start = trial.map { "\($0), then \(price)." } ?? "\(price)."
        return "\(start) Renews automatically until cancelled. Cancel any time in your App Store account settings, at least 24 hours before the period ends."
    }
}
