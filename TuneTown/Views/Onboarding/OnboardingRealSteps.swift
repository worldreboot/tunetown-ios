import SwiftUI
import Supabase

/// Step 5: the player's real pack, opened on the real pack-opening screen with tutorial captions.
struct OnboardingOpenPackView: View {
    @ObservedObject var onboarding: OnboardingService

    private enum Phase {
        case loading
        case ready(PurchasedCrate)
        case failed(String)
    }

    @State private var phase: Phase = .loading

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch phase {
            case .loading:
                VStack(spacing: 16) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: OnboardingStyle.accent))
                    Text("Getting your pack ready...")
                        .font(.monumentExtended(size: 14))
                        .foregroundColor(.white.opacity(0.8))
                }
            case .ready(let crate):
                NavigationView {
                    CrateDetailsView(crate: crate, onTutorialFinished: { opened in
                        if opened {
                            onboarding.go(to: .playCard)
                        } else {
                            // Closed without opening: the pack stays on Home for later.
                            onboarding.finish()
                        }
                    })
                }
                .navigationViewStyle(.stack)
            case .failed(let message):
                VStack(spacing: 18) {
                    Text(message)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    OnboardingPrimaryButton(title: "TRY AGAIN") {
                        phase = .loading
                        Task { await load() }
                    }
                    .padding(.horizontal, 40)
                    Button("Skip for now") { onboarding.finish() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.65))
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        switch await onboarding.claimCrate() {
        case .notEligible:
            // An account that already plays: nothing to teach, nothing to give.
            onboarding.finish()
        case .failed(let message):
            phase = .failed(message)
        case .granted(let purchaseId):
            do {
                let userId = try await SupabaseManager.client.auth.session.user.id.uuidString
                let crates = try await CrateService.shared.fetchPurchasedCrates(userId: userId)
                if let crate = crates.first(where: { $0.purchaseIdForOpening == purchaseId }) ?? crates.first {
                    phase = .ready(crate)
                } else {
                    // The pack was already opened on an earlier run through this step.
                    onboarding.go(to: .playCard)
                }
            } catch {
                print("⚠️ [Onboarding] Could not load the pack: \(error)")
                phase = .failed("We couldn't load your pack. Check your connection and try again.")
            }
        }
    }
}

/// Step 6: one real rhythm run on the card the player just kept.
struct OnboardingPlayCardView: View {
    @ObservedObject var onboarding: OnboardingService

    @State private var drop: OpenedDrop?
    @State private var isLoading = true
    @State private var showGame = false
    @State private var hasPlayed = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip") { onboarding.go(to: .done) }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white.opacity(0.65))
                    .frame(height: 44)
            }
            .padding(.horizontal, 20)

            Spacer()

            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: OnboardingStyle.accent))
            } else if let drop {
                VStack(spacing: 22) {
                    CachedAsyncImage(url: drop.imageUrl.flatMap(URL.init(string:))) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            OnboardingStyle.panel
                        }
                    }
                    .frame(width: 190, height: 190)
                    .cornerRadius(16)
                    .accessibilityHidden(true)

                    VStack(spacing: 6) {
                        Text(drop.trackName)
                            .font(.monumentExtended(size: 20))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                        Text(drop.artistName)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .padding(.horizontal, 24)

                    TutorialCaption(
                        step: "Step 2 of 2",
                        text: "Now play your card. Tap each lane as its note reaches the line. The coins you earn fill the bar toward your next pack."
                    )
                }
            }

            Spacer()

            if drop != nil {
                OnboardingPrimaryButton(title: hasPlayed ? "CONTINUE" : "PLAY IT") {
                    if hasPlayed {
                        onboarding.go(to: .done)
                    } else {
                        // The native rhythm renderer is portrait-only.
                        AppDelegate.setOrientationLock(.portrait)
                        showGame = true
                    }
                }
                .padding(.horizontal, 20)

                if hasPlayed {
                    Button("Play again") {
                        AppDelegate.setOrientationLock(.portrait)
                        showGame = true
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.65))
                    .padding(.top, 14)
                }
            }

            Color.clear.frame(height: 28)
        }
        .task { await loadDrop() }
        .fullScreenCover(isPresented: $showGame, onDismiss: { hasPlayed = true }) {
            if let drop {
                NavigationView {
                    RhythmGameView(drop: drop)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Close") { showGame = false }
                                    .foregroundColor(.white)
                            }
                        }
                }
            }
        }
    }

    /// The newest card the player owns: the one they just kept.
    private func loadDrop() async {
        defer { isLoading = false }
        do {
            let userId = try await SupabaseManager.client.auth.session.user.id
            let drops: [OpenedDrop] = try await SupabaseManager.client
                .from("user_drops")
                .select("""
                    id, user_id, spotify_track_id, track_name, artist_name, album_name, image_url,
                    spotify_popularity, rarity_tier, craft_number, source_data, dropped_at
                """)
                .eq("user_id", value: userId)
                .eq("is_opened", value: true)
                .order("dropped_at", ascending: false)
                .limit(1)
                .execute()
                .value
            drop = drops.first
        } catch {
            print("⚠️ [Onboarding] Could not load the kept card: \(error)")
        }
        // Nothing to play (the pack was closed before a card was kept): wrap up.
        if drop == nil { onboarding.go(to: .done) }
    }
}
