import SwiftUI

/// The chosen artist's pack, ready to open. The player is already signed in; the pack is put on
/// their account by the next step, which opens it.
struct OnboardingPackClaimView: View {
    @ObservedObject var onboarding: OnboardingService

    @State private var drag: CGSize = .zero

    private var artistName: String { onboarding.chosenArtist?.artistName ?? "Your artist" }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: { onboarding.go(to: .pickArtist) }) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .bold))
                        Text("Pick someone else")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundColor(.white.opacity(0.8))
                    .frame(height: 44)
                }
                Spacer()
            }
            .padding(.horizontal, 16)

            SceneKitPackView(
                configuration: Pack3DConfiguration(
                    imageUrl: onboarding.chosenArtist?.imageUrl,
                    prizeImageUrl: onboarding.chosenArtist?.imageUrl,
                    title: "tune64",
                    artistName: artistName,
                    showsPackLabels: true,
                    cardPreviews: []
                ),
                phase: .idle,
                tilt: CGPoint(
                    x: max(-1, min(1, drag.width / 140)),
                    y: max(-1, min(1, drag.height / 180))
                )
            )
            .allowsHitTesting(false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag = $0.translation }
                    .onEnded { _ in
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { drag = .zero }
                    }
            )
            .accessibilityLabel("\(artistName) pack")

            VStack(spacing: 10) {
                Text("\(artistName) pack")
                    .font(.monumentExtended(size: 22))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text("It's yours, free. Open it to see which of their songs is inside.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)

            Group {
                if onboarding.isPreview {
                    OnboardingPrimaryButton(title: "CONTINUE (PREVIEW)") { onboarding.go(to: .done) }
                } else {
                    OnboardingPrimaryButton(title: "OPEN IT") { onboarding.go(to: .openPack) }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
    }
}
