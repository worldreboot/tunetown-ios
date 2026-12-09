import SwiftUI

/// A short instruction shown over a screen during the new-player tutorial: which step this is and
/// what to do, with a dot that pulses so it reads as "your move".
struct TutorialCaption: View {
    let step: String
    let text: String

    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let accent = Color(red: 127 / 255, green: 108 / 255, blue: 255 / 255)

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(accent)
                .frame(width: 10, height: 10)
                .scaleEffect(pulse ? 1.35 : 0.85)
                .opacity(pulse ? 1 : 0.6)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 3) {
                Text(step.uppercased())
                    .font(.monumentExtended(size: 10))
                    .tracking(1.5)
                    .foregroundColor(accent)
                Text(text)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color.black.opacity(0.78))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(accent.opacity(0.55), lineWidth: 1)
        )
        .cornerRadius(14)
        .padding(.horizontal, 16)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}
