import AuthenticationServices
import SwiftUI

/// The chosen artist's pack, and the sign-in that makes it the player's.
struct OnboardingPackClaimView: View {
    @ObservedObject var onboarding: OnboardingService
    /// Called once the player has a session.
    let onSignedIn: () -> Void

    @State private var drag: CGSize = .zero
    @State private var nonce: String?
    @State private var isSigningIn = false
    @State private var errorMessage: String?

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
                .disabled(isSigningIn)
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
                Text("It's yours. Sign in so it's saved to you, then open it.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.red.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
            }

            Group {
                if onboarding.isPreview {
                    OnboardingPrimaryButton(title: "CONTINUE (PREVIEW)") { onboarding.go(to: .done) }
                } else if isSigningIn {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .frame(height: 50)
                } else {
                    SignInWithAppleButton(.signIn) { request in
                        nonce = AppleSignIn.prepare(request)
                    } onCompletion: { result in
                        handle(result)
                    }
                    .signInWithAppleButtonStyle(.white)
                    .frame(height: 50)
                    .cornerRadius(30)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            isSigningIn = true
            errorMessage = nil
            Task {
                do {
                    _ = try await AppleSignIn.finish(authorization, nonce: nonce)
                    isSigningIn = false
                    onSignedIn()
                } catch {
                    isSigningIn = false
                    errorMessage = error.localizedDescription
                }
            }
        case .failure(let error):
            if !AppleSignIn.isCancellation(error) {
                errorMessage = error.localizedDescription
            }
        }
    }
}
