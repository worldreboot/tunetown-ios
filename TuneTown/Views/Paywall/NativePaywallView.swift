import StoreKit
import SwiftUI

/// The app's own paywall, for Pro or for Boost. Lists the plans the App Store returns, buys the
/// chosen one through `SubscriptionStore`, and records each step as an analytics event.
struct NativePaywallView: View {
    let kind: PaywallKind
    /// Where it was opened from ("campaign_trigger", "first_crate_opened"...), for the events.
    let placement: String
    let onClose: () -> Void

    /// One pill on the paywall. Two pills can lead to the same product: a plan with a free trial
    /// is offered once as "Free trial" and once under its own name.
    private struct Plan: Identifiable, Equatable {
        let id: String
        /// Nil for the development build's sample plans, which can't be bought.
        let product: Product?
        /// The pill's label ("Free trial", "Monthly").
        let pill: String
        /// "$29.99/year"
        let price: String
        /// The small print under the price: trial, renewal.
        let detail: String
        let hasTrial: Bool

        static func == (a: Plan, b: Plan) -> Bool { a.id == b.id }
    }

    @ObservedObject private var store = SubscriptionStore.shared
    @State private var plans: [Plan] = []
    @State private var selectedId: String?
    @State private var isLoading = true
    @State private var isRestoring = false
    @State private var message: String?
    @State private var didPurchase = false
    @State private var floats = false
    /// Artists the player collects, whose packs float around the paywall.
    @State private var packArtists: [ArtistGoalOption] = []

    private static let termsURL = URL(string: "https://worldreboot.github.io/tune64-pages/terms.html")!
    private static let privacyURL = URL(string: "https://worldreboot.github.io/tune64-pages/privacy.html")!

    private static let cyan = Color(red: 0.16, green: 0.80, blue: 1.0)
    private static let purple = Color(red: 0.73, green: 0.30, blue: 1.0)
    private static let lavender = Color(red: 0.78, green: 0.73, blue: 1.0)
    private static let check = Color(red: 0.52, green: 0.40, blue: 1.0)
    private static var gradient: LinearGradient {
        LinearGradient(colors: [cyan, purple], startPoint: .leading, endPoint: .trailing)
    }

    private static let mascot: UIImage? = Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png")
        .flatMap { UIImage(contentsOfFile: $0.path) }

    private var selected: Plan? { plans.first { $0.id == selectedId } }
    private var isBusy: Bool { store.purchasingProductId != nil || isRestoring }

    private var productName: String {
        kind == .pro ? "Tune64 Pro" : "Coin Boost"
    }

    /// One point on the paywall, with the icon drawn for it.
    private struct Benefit: Identifiable {
        let text: String
        let icon: PaywallBenefitIcon.Kind
        var id: String { text }
    }

    private var benefits: [Benefit] {
        switch kind {
        case .pro:
            return [
                Benefit(text: "Unlimited pack openings", icon: .packs),
                Benefit(text: "Unlimited trades and battles", icon: .trades),
                Benefit(text: "2x coins from every run", icon: .coins("2x")),
                Benefit(text: "Cancel any time", icon: .cancelAnyTime),
            ]
        case .boost:
            return [
                Benefit(text: "1.5x coins from every run", icon: .coins("1.5x")),
                Benefit(text: "3x coins together with Pro", icon: .coins("3x")),
                Benefit(text: "Fill your goal bar faster", icon: .goalBar),
                Benefit(text: "Cancel any time", icon: .cancelAnyTime),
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
            // The launch screen's falling coins, slower and dimmed so the text stays readable.
            FallingCoinsBackground(speed: 0.55)
                .opacity(0.38)

            if !packArtists.isEmpty { floatingPacks }

            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 26) {
                        hero
                        planPills
                        benefitList
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                }

                footer
            }

            closeButton
        }
        .preferredColorScheme(.dark)
        .task { await load() }
        .task {
            let options = (try? await ArtistGoalService.shared.fetchOptions()) ?? []
            packArtists = Array(options.filter { !($0.artistImageUrl ?? "").isEmpty }.shuffled().prefix(12))
        }
        .onAppear {
            log("paywall_shown")
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { floats = true }
        }
    }

    private var closeButton: some View {
        VStack {
            HStack {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 24, weight: .regular))
                        .foregroundColor(Self.lavender)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Close")
                .disabled(store.purchasingProductId != nil)
                Spacer()
            }
            Spacer()
        }
        .padding(.leading, 10)
        .padding(.top, 2)
    }

    // MARK: - Top

    /// The small emoji decorations, for a player with no artists yet. With artists, their packs
    /// float behind the content instead (`floatingPacks`) and these keep only their space.
    private func sticker(_ emoji: String, size: CGFloat, tilt: Double, drift: CGFloat, slot: Int) -> some View {
        Text(emoji)
            .font(.system(size: size))
            .rotationEffect(.degrees(tilt))
            .shadow(color: Self.check.opacity(0.55), radius: 10)
            .offset(y: floats ? -drift : drift)
            .opacity(packArtists.isEmpty ? 1 : 0)
            .accessibilityHidden(true)
    }

    /// Three large packs of the player's artists, leaning in from the screen's edges behind the
    /// content. Each pops over to another artist's pack every few seconds.
    private var floatingPacks: some View {
        GeometryReader { geometry in
            let width = min(170, geometry.size.width * 0.41)
            let spots: [(x: CGFloat, y: CGFloat, tilt: Double, drift: CGFloat)] = [
                (geometry.size.width - width * 0.16, geometry.size.height * 0.17, 12, 7),
                (width * 0.14, geometry.size.height * 0.40, -11, -6),
                (geometry.size.width - width * 0.12, geometry.size.height * 0.62, 9, 6),
            ]
            ZStack {
                ForEach(spots.indices, id: \.self) { slot in
                    PaywallFloatingPack(artists: packArtists, slot: slot, width: width)
                        .rotationEffect(.degrees(spots[slot].tilt))
                        .shadow(color: Self.check.opacity(0.5), radius: 18)
                        .offset(y: floats ? -spots[slot].drift : spots[slot].drift)
                        .position(x: spots[slot].x, y: spots[slot].y)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var hero: some View {
        ZStack {
            Group {
                if let mascot = Self.mascot {
                    Image(uiImage: mascot).resizable().scaledToFit()
                } else {
                    Image(systemName: "music.note.circle.fill").resizable().scaledToFit().foregroundColor(Self.check)
                }
            }
            .frame(width: 178, height: 178)
            .shadow(color: Self.cyan.opacity(0.55), radius: 26)
            .offset(y: floats ? -4 : 4)
            .accessibilityHidden(true)

            HStack {
                Spacer()
                sticker("🎧", size: 50, tilt: 14, drift: 5, slot: 0)
                    .padding(.trailing, 14)
                    .offset(y: 34)
            }
        }
        .frame(height: 150)
    }

    // MARK: - Plans

    @ViewBuilder
    private var planPills: some View {
        ZStack {
            if isLoading {
                ProgressView()
                    .tint(.white)
                    .frame(height: 160)
            } else if plans.isEmpty {
                Text("Plans couldn't be loaded. Check your connection and try again.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 160)
                    .padding(.horizontal, 70)
            } else {
                VStack(spacing: 11) {
                    ForEach(plans) { plan in
                        pill(plan)
                    }
                }
                .padding(.horizontal, 70)
            }

            HStack {
                sticker("💿", size: 50, tilt: -10, drift: -4, slot: 1)
                Spacer()
                VStack(spacing: 22) {
                    sticker("🪙", size: 50, tilt: 8, drift: 4, slot: 2)
                    sticker("🎵", size: 40, tilt: -6, drift: -5, slot: 3)
                        .offset(y: 18)
                }
            }
            .padding(.horizontal, 6)
            .allowsHitTesting(false)
        }
    }

    private func pill(_ plan: Plan) -> some View {
        let isSelected = plan.id == selectedId
        return Button {
            selectedId = plan.id
            message = nil
        } label: {
            Text(plan.pill)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(isSelected ? .white : Self.lavender)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    Capsule().fill(
                        isSelected
                            ? Self.gradient
                            : LinearGradient(
                                colors: [Color(red: 0.17, green: 0.13, blue: 0.34), Color(red: 0.09, green: 0.07, blue: 0.20)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
                )
                .overlay(
                    Capsule().stroke(isSelected ? Color.white.opacity(0.85) : Self.lavender.opacity(0.4), lineWidth: isSelected ? 1.5 : 1)
                )
                .shadow(color: (isSelected ? Self.purple : Self.check).opacity(isSelected ? 0.7 : 0.25), radius: isSelected ? 12 : 8)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Benefits and price

    private var benefitList: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 13) {
                ForEach(benefits) { benefit in
                    HStack(spacing: 13) {
                        ZStack {
                            Circle().fill(Self.check)
                            PaywallBenefitIcon(kind: benefit.icon)
                                .frame(width: 20, height: 20)
                        }
                        .frame(width: 34, height: 34)
                        .shadow(color: Self.check.opacity(0.7), radius: 6)
                        .accessibilityHidden(true)

                        Text(benefit.text)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.leading, 78)
            .padding(.trailing, 20)
            .frame(maxWidth: .infinity, alignment: .leading)

            sticker("🎤", size: 46, tilt: -8, drift: 4, slot: 4)
                .padding(.leading, 12)
                .offset(y: -6)
        }
    }

    @ViewBuilder
    private var summary: some View {
        if let selected {
            VStack(spacing: 3) {
                Text("\(productName) — \(selected.pill)")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                // Small enough that the terms always sit above the button: a trial's line is long
                // ("7-day free trial, then $29.99 per year"), so it is kept to one line.
                Text(selected.price)
                    .font(.system(size: selected.hasTrial ? 16 : 23, weight: .heavy))
                    .foregroundColor(Self.cyan)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .shadow(color: Self.cyan.opacity(0.6), radius: 8)
                Text(selected.detail)
                    .font(.system(size: selected.hasTrial ? 9.5 : 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)
            }
            .padding(.horizontal, 24)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 12) {
            // Outside the scrolling part, so the terms are always fully visible above the button.
            summary
            if let message {
                Text(message)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(didPurchase ? Self.cyan : Color(red: 1, green: 0.6, blue: 0.6))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)
            }

            Button(action: buy) {
                ZStack {
                    if store.purchasingProductId != nil {
                        ProgressView().tint(.white)
                    } else {
                        Text(selected?.hasTrial == true ? "Try for Free" : "Continue")
                            .font(.system(size: 25, weight: .heavy))
                            .foregroundColor(.white)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 64)
                .background(Capsule().fill(Self.gradient))
                .overlay(Capsule().stroke(Color.white.opacity(0.85), lineWidth: 2))
                .shadow(color: Self.purple.opacity(0.65), radius: 16)
                .shadow(color: Self.cyan.opacity(0.35), radius: 22)
                .opacity(selected == nil ? 0.5 : 1)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(selected == nil || isBusy)
            .padding(.horizontal, 34)

            Button(isRestoring ? "Restoring..." : "Restore Purchases", action: restore)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Self.lavender)
                .disabled(isBusy)
                .padding(.top, 6)

            HStack(spacing: 26) {
                Link("Terms of Service", destination: Self.termsURL)
                Link("Privacy Policy", destination: Self.privacyURL)
            }
            .font(.system(size: 12, weight: .medium))
            .tint(Self.lavender.opacity(0.6))
            .padding(.bottom, 10)
        }
        .padding(.top, 10)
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

        var built = Self.plans(from: loaded, trialEligible: eligible, kind: kind)
        if built.isEmpty {
            log("paywall_products_missing")
            if Self.isDevelopmentBuild {
                built = Self.samplePlans(kind)
                message = "Sample plans: the development build can't load the real ones."
            }
        }
        plans = built
        // The first plan, monthly, starts selected.
        selectedId = built.first?.id
        isLoading = false
    }

    private func buy() {
        guard let plan = selected, !isBusy else { return }
        guard let product = plan.product else {
            message = "Sample plans can't be bought. Use a TestFlight or App Store build."
            return
        }
        message = nil
        log("purchase_started", product: product)
        Task {
            do {
                switch try await store.purchase(product) {
                case .purchased:
                    didPurchase = true
                    log("purchase_completed", product: product, extra: ["trial": .bool(plan.hasTrial)])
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

    // MARK: - Plans from products

    private static var isDevelopmentBuild: Bool {
        (Bundle.main.bundleIdentifier ?? "").contains("xtooldev")
    }

    /// Shortest period first, a one-off purchase last; in front of them all, the yearly plan's
    /// free trial when the player can still have it.
    private static func plans(from products: [Product], trialEligible: Set<String>, kind: PaywallKind) -> [Plan] {
        // Monthly, yearly, weekly, then anything else (a one-time purchase) by length. Each plan
        // is listed once; one with a free trial this player can still use says so in its detail
        // and turns the button into "Try for Free".
        func place(_ product: Product) -> Int {
            switch product.subscription?.subscriptionPeriod.unit {
            case .month: return 0
            case .year: return 1
            case .week: return 2
            default: return 3
            }
        }
        let sorted = products.sorted { (place($0), days($0)) < (place($1), days($1)) }
        let result: [Plan] = sorted.map { product in
            let trial = trialLength(product, eligible: trialEligible)
            // What the player is agreeing to, shown above the button: "7-day free trial, then
            // $29.99 per year", or just the price when there is no trial for them.
            let price: String
            let detail: String
            if product.subscription == nil {
                price = priceText(product)
                detail = "One payment. No subscription."
            } else if let trial {
                let length = trial.replacingOccurrences(of: " ", with: "-").trimmingSuffixS()
                price = "\(length) free trial, then \(priceText(product).replacingOccurrences(of: "/", with: " per "))"
                detail = "Renews \(renewsWord(product)) until canceled. Cancel any time before the trial ends and you won't be charged."
            } else {
                price = priceText(product)
                detail = "Renews \(renewsWord(product)) until canceled."
            }
            return Plan(id: product.id, product: product, pill: planName(product), price: price, detail: detail, hasTrial: trial != nil)
        }
        return result
    }

    /// What the development build shows in place of the plans it can't load, to judge the layout.
    private static func samplePlans(_ kind: PaywallKind) -> [Plan] {
        switch kind {
        case .pro:
            return [
                Plan(id: "sample.monthly", product: nil, pill: "Monthly", price: "3-day free trial, then $9.49 per month", detail: "Renews monthly until canceled. Cancel any time before the trial ends and you won't be charged.", hasTrial: true),
                Plan(id: "sample.yearly", product: nil, pill: "Yearly", price: "7-day free trial, then $29.99 per year", detail: "Renews yearly until canceled. Cancel any time before the trial ends and you won't be charged.", hasTrial: true),
                Plan(id: "sample.weekly", product: nil, pill: "Weekly", price: "3-day free trial, then $3.99 per week", detail: "Renews weekly until canceled. Cancel any time before the trial ends and you won't be charged.", hasTrial: true),
            ]
        case .boost:
            return [
                Plan(id: "sample.weekly", product: nil, pill: "Weekly", price: "$1.99/week", detail: "Renews weekly until canceled.", hasTrial: false),
                Plan(id: "sample.monthly", product: nil, pill: "Monthly", price: "$4.99/month", detail: "Renews monthly until canceled.", hasTrial: false),
            ]
        }
    }

    // MARK: - Wording

    /// "7 days", when this product has a free trial the player can still take.
    private static func trialLength(_ product: Product, eligible: Set<String>) -> String? {
        guard eligible.contains(product.id), let offer = product.subscription?.introductoryOffer else { return nil }
        return periodLength(offer.period)
    }

    private static func days(_ product: Product) -> Int {
        guard let period = product.subscription?.subscriptionPeriod else { return .max }
        switch period.unit {
        case .day: return period.value
        case .week: return period.value * 7
        case .month: return period.value * 30
        case .year: return period.value * 365
        @unknown default: return .max - 1
        }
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

    /// "yearly", "monthly"... for "Renews yearly until canceled."
    private static func renewsWord(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else { return "" }
        let single = period.value == 1 || (period.unit == .day && period.value == 7)
        guard single else { return "every \(periodLength(period))" }
        switch period.unit {
        case .year: return "yearly"
        case .month: return "monthly"
        case .week, .day: return "weekly"
        @unknown default: return "automatically"
        }
    }

    private static func priceText(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else { return "\(product.displayPrice) once" }
        return "\(product.displayPrice)/\(periodUnit(period))"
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
}

/// A small 3D pack beside the paywall's content. Every few seconds it shrinks away and pops back
/// as another artist's pack; each slot starts on a different artist and keeps its own time.
private struct PaywallFloatingPack: View {
    let artists: [ArtistGoalOption]
    let slot: Int
    let width: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @State private var isShown = false

    private var artist: ArtistGoalOption { artists[(slot + step) % artists.count] }

    var body: some View {
        SceneKitPackView(
            configuration: Pack3DConfiguration(
                imageUrl: artist.artistImageUrl,
                prizeImageUrl: artist.artistImageUrl,
                title: "tune64",
                artistName: artist.artistName,
                showsPackLabels: true,
                cardPreviews: []
            ),
            phase: .idle,
            tilt: CGPoint(x: -0.12, y: 0.08),
            isThumbnail: true
        )
        .frame(width: width, height: width * 1.37)
        .scaleEffect(isShown ? 1 : 0.01)
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(false)
        .task {
            // Staggered, so the packs don't all pop at once.
            // Typed values: mixing literals into this arithmetic is slow for Xcode's type checker.
            let slotSeconds: Double = Double(slot)
            let startDelay: Double = 0.15 * slotSeconds
            let swapDelay: Double = 3.4 + 0.65 * slotSeconds
            try? await Task.sleep(nanoseconds: UInt64(startDelay * 1e9))
            withAnimation(.spring(response: 0.36, dampingFraction: 0.55)) { isShown = true }
            guard artists.count > 1, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(swapDelay * 1e9))
                if Task.isCancelled { return }
                withAnimation(.easeIn(duration: 0.18)) { isShown = false }
                try? await Task.sleep(nanoseconds: 240_000_000)
                step += 1
                // A moment for the next artist's picture to be on the pack before it shows.
                try? await Task.sleep(nanoseconds: 260_000_000)
                withAnimation(.spring(response: 0.36, dampingFraction: 0.55)) { isShown = true }
            }
        }
    }
}

private extension String {
    /// "7-days" -> "7-day", for "a 7-day free trial".
    func trimmingSuffixS() -> String {
        hasSuffix("s") ? String(dropLast()) : self
    }
}

// MARK: - Benefit icons

/// The small white icon beside each point on the paywall, drawn here instead of taken from SF
/// Symbols so each point has a picture of the thing it promises.
struct PaywallBenefitIcon: View {
    enum Kind {
        /// A sealed pack with a second one behind it.
        case packs
        /// Two cards changing hands.
        case trades
        /// A coin stamped with its multiplier ("2x").
        case coins(String)
        /// The goal bar, filling, with a lightning bolt.
        case goalBar
        /// An open padlock: nothing holds the subscription shut.
        case cancelAnyTime
    }

    let kind: Kind

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                switch kind {
                case .packs: packs(side)
                case .trades: trades(side)
                case .coins(let label): coin(side, label: label)
                case .goalBar: goalBar(side)
                case .cancelAnyTime: openLock(side)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundColor(.white)
    }

    /// A point in the icon's square, from 0...1 coordinates.
    private func point(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat) -> CGPoint {
        CGPoint(x: x * side, y: y * side)
    }

    // A foil pack: crimped top and bottom edges, with a star on the front. A second pack peeks
    // out behind it.
    private func packs(_ side: CGFloat) -> some View {
        ZStack {
            packOutline(side, left: 0.36, right: 0.92, top: 0.08, bottom: 0.80)
                .fill(Color.white.opacity(0.45))
            packOutline(side, left: 0.10, right: 0.68, top: 0.20, bottom: 0.94)
                .fill(Color.white)
            star(center: point(0.39, 0.57, side), radius: side * 0.14)
                .fill(Color(red: 0.52, green: 0.40, blue: 1.0))
        }
    }

    private func packOutline(_ side: CGFloat, left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) -> Path {
        var path = Path()
        let teeth = 4
        let tooth = (right - left) / CGFloat(teeth)
        let depth: CGFloat = 0.07
        path.move(to: point(left, top + depth, side))
        for index in 0..<teeth {
            let x = left + tooth * CGFloat(index)
            path.addLine(to: point(x + tooth / 2, top, side))
            path.addLine(to: point(x + tooth, top + depth, side))
        }
        path.addLine(to: point(right, bottom - depth, side))
        for index in 0..<teeth {
            let x = right - tooth * CGFloat(index)
            path.addLine(to: point(x - tooth / 2, bottom, side))
            path.addLine(to: point(x - tooth, bottom - depth, side))
        }
        path.closeSubpath()
        return path
    }

    private func star(center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        for index in 0..<10 {
            let angle = -CGFloat.pi / 2 + CGFloat(index) * .pi / 5
            let reach = index.isMultiple(of: 2) ? radius : radius * 0.45
            let spot = CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach)
            if index == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
        }
        path.closeSubpath()
        return path
    }

    // Two cards, tilted apart, with an arrow passing each way between them.
    private func trades(_ side: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.07)
                .fill(Color.white)
                .frame(width: side * 0.34, height: side * 0.50)
                .rotationEffect(.degrees(-12))
                .position(point(0.20, 0.50, side))
            RoundedRectangle(cornerRadius: side * 0.07)
                .fill(Color.white)
                .frame(width: side * 0.34, height: side * 0.50)
                .rotationEffect(.degrees(12))
                .position(point(0.80, 0.50, side))
            arrow(from: point(0.36, 0.12, side), to: point(0.70, 0.12, side), head: side * 0.11)
                .stroke(Color.white, style: StrokeStyle(lineWidth: side * 0.09, lineCap: .round, lineJoin: .round))
            arrow(from: point(0.64, 0.88, side), to: point(0.30, 0.88, side), head: side * 0.11)
                .stroke(Color.white, style: StrokeStyle(lineWidth: side * 0.09, lineCap: .round, lineJoin: .round))
        }
    }

    private func arrow(from start: CGPoint, to end: CGPoint, head: CGFloat) -> Path {
        var path = Path()
        let direction: CGFloat = end.x > start.x ? 1 : -1
        path.move(to: start)
        path.addLine(to: end)
        path.move(to: CGPoint(x: end.x - direction * head, y: end.y - head))
        path.addLine(to: end)
        path.addLine(to: CGPoint(x: end.x - direction * head, y: end.y + head))
        return path
    }

    // A coin seen face on: a rim, and the multiplier stamped in the middle.
    private func coin(_ side: CGFloat, label: String) -> some View {
        ZStack {
            Circle()
                .fill(Color.white)
            Circle()
                .stroke(Color(red: 0.52, green: 0.40, blue: 1.0), lineWidth: side * 0.05)
                .padding(side * 0.09)
            Text(label)
                .font(.system(size: side * (label.count > 2 ? 0.36 : 0.46), weight: .black, design: .rounded))
                .foregroundColor(Color(red: 0.36, green: 0.24, blue: 0.86))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
    }

    // The goal bar two thirds full, with a bolt above it for speed.
    private func goalBar(_ side: CGFloat) -> some View {
        ZStack {
            Capsule()
                .stroke(Color.white, lineWidth: side * 0.07)
                .frame(width: side * 0.92, height: side * 0.26)
                .position(point(0.50, 0.78, side))
            Capsule()
                .fill(Color.white)
                .frame(width: side * 0.52, height: side * 0.13)
                .position(point(0.36, 0.78, side))
            bolt(side)
                .fill(Color.white)
        }
    }

    private func bolt(_ side: CGFloat) -> Path {
        var path = Path()
        path.move(to: point(0.60, 0.00, side))
        path.addLine(to: point(0.30, 0.34, side))
        path.addLine(to: point(0.48, 0.34, side))
        path.addLine(to: point(0.40, 0.58, side))
        path.addLine(to: point(0.72, 0.22, side))
        path.addLine(to: point(0.54, 0.22, side))
        path.closeSubpath()
        return path
    }

    // A padlock with its shackle swung open.
    private func openLock(_ side: CGFloat) -> some View {
        ZStack {
            Path { path in
                // The shackle: fixed in the body on the right, lifted clear of it on the left.
                path.move(to: point(0.66, 0.50, side))
                path.addLine(to: point(0.66, 0.30, side))
                path.addArc(
                    center: point(0.44, 0.30, side),
                    radius: side * 0.22,
                    startAngle: .degrees(0),
                    endAngle: .degrees(180),
                    clockwise: true
                )
                path.addLine(to: point(0.22, 0.36, side))
            }
            .stroke(Color.white, style: StrokeStyle(lineWidth: side * 0.10, lineCap: .round, lineJoin: .round))

            RoundedRectangle(cornerRadius: side * 0.10)
                .fill(Color.white)
                .frame(width: side * 0.66, height: side * 0.46)
                .position(point(0.55, 0.74, side))
            Circle()
                .fill(Color(red: 0.52, green: 0.40, blue: 1.0))
                .frame(width: side * 0.14, height: side * 0.14)
                .position(point(0.55, 0.72, side))
        }
    }
}
