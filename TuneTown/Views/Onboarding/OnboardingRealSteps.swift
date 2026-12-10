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
                            // The practice round already showed how playing earns coins.
                            onboarding.go(to: .done)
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
                    onboarding.go(to: .done)
                }
            } catch {
                print("⚠️ [Onboarding] Could not load the pack: \(error)")
                phase = .failed("We couldn't load your pack. Check your connection and try again.")
            }
        }
    }
}
