import SwiftUI

/// Colours and buttons shared by the tutorial's screens.
enum OnboardingStyle {
    static let accent = Color(red: 127 / 255, green: 108 / 255, blue: 255 / 255)
    static let accentLight = Color(red: 1.0, green: 0.43, blue: 0.78)
    static let panel = Color(red: 42 / 255, green: 42 / 255, blue: 42 / 255)

    static var gradient: LinearGradient {
        LinearGradient(colors: [accent, accentLight], startPoint: .leading, endPoint: .trailing)
    }
}

/// The big button at the bottom of each tutorial screen.
struct OnboardingPrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.monumentExtended(size: 16))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(OnboardingStyle.gradient)
                .cornerRadius(28)
        }
        .buttonStyle(.plain)
    }
}

/// The new-player tutorial. Signed out it shows the welcome, the artist pick, a practice round
/// toward that artist's pack and the pack to claim;
/// signed in it walks through opening that pack and playing the card.
///
/// `ContentView` decides when this shows. With a preview service (the Settings test screen) nothing
/// is saved, nobody signs in and the steps that need a real pack are skipped.
struct OnboardingFlowView: View {
    @ObservedObject var onboarding: OnboardingService
    /// Set to true once the player has signed in at the claim step.
    @Binding var isAuthenticated: Bool
    /// "I already have an account": show the plain sign-in screen.
    var onHaveAccount: () -> Void = {}
    /// Leaves the test screen.
    var onClosePreview: (() -> Void)? = nil

    private var step: OnboardingStep {
        if onboarding.isPreview { return onboarding.step }
        return isAuthenticated ? onboarding.step : onboarding.signedOutStep
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            Group {
                switch step {
                case .welcome:
                    OnboardingWelcomeView(
                        onContinue: { onboarding.go(to: .pickArtist) },
                        onHaveAccount: onboarding.isPreview ? nil : onHaveAccount,
                        sampleArtist: onboarding.suggestedArtists.first
                    )
                case .pickArtist:
                    OnboardingArtistPickView(
                        onboarding: onboarding,
                        onBack: { onboarding.go(to: .welcome) }
                    )
                case .practice:
                    OnboardingRhythmDemoView(
                        onContinue: { onboarding.go(to: .claim) },
                        onBack: { onboarding.go(to: .pickArtist) },
                        sampleArtist: onboarding.chosenArtist
                    )
                case .claim:
                    OnboardingPackClaimView(
                        onboarding: onboarding,
                        onSignedIn: {
                            onboarding.go(to: .openPack)
                            isAuthenticated = true
                        }
                    )
                case .openPack:
                    OnboardingOpenPackView(onboarding: onboarding)
                case .playCard:
                    OnboardingPlayCardView(onboarding: onboarding)
                case .done:
                    OnboardingDoneView(
                        artistName: onboarding.chosenArtist?.artistName,
                        onFinish: {
                            if let onClosePreview {
                                onClosePreview()
                            } else {
                                onboarding.finish()
                            }
                        }
                    )
                }
            }
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.25), value: step)

            if let onClosePreview {
                Button("Close", action: onClosePreview)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white.opacity(0.8))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
        }
        .preferredColorScheme(.dark)
        .task { await onboarding.loadConfig() }
    }
}

/// The last screen: what the player has now, and how the loop continues.
struct OnboardingDoneView: View {
    let artistName: String?
    let onFinish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            Text("You're in")
                .font(.monumentExtended(size: 28))
                .foregroundColor(.white)
                .padding(.bottom, 28)

            VStack(alignment: .leading, spacing: 18) {
                line(icon: "music.note", text: "Play any card you own. Every run earns coins.")
                line(
                    icon: "chart.bar.fill",
                    text: "Coins fill the bar on Home. A full bar is a free \(artistName ?? "artist") pack."
                )
                line(icon: "bag.fill", text: "The Artist Shop has a pack for any artist you search for.")
                line(icon: "arrow.left.arrow.right", text: "Trade cards with other players to finish your collection.")
            }
            .padding(20)
            .background(OnboardingStyle.panel)
            .cornerRadius(16)
            .padding(.horizontal, 20)

            Spacer()

            OnboardingPrimaryButton(title: "START PLAYING", action: onFinish)
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
        }
    }

    private func line(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(OnboardingStyle.accent)
                .frame(width: 24)
            Text(text)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// The tutorial as a test screen (Settings, dev builds): the signed-out steps and the closing
/// screen, with nothing saved, no sign-in and no pack granted.
struct OnboardingPreviewScreen: View {
    let onClose: () -> Void
    @StateObject private var onboarding = OnboardingService(persists: false)

    var body: some View {
        OnboardingFlowView(
            onboarding: onboarding,
            isAuthenticated: .constant(false),
            onClosePreview: onClose
        )
    }
}
