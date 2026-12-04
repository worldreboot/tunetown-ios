import SwiftUI

// Listening rewards on Home: link Last.fm, and the songs you play fill a meter toward a free crate
// from the artist you played most (see ListeningStatus).

private let lastfmRed = Color(red: 213 / 255, green: 16 / 255, blue: 7 / 255)
private let listeningAccent = Color(red: 127 / 255, green: 108 / 255, blue: 255 / 255)

struct ListeningRewardsCard: View {
    let status: ListeningStatus?
    let isWorking: Bool
    let onConnect: () -> Void
    let onRefresh: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(lastfmRed)
                Image(systemName: "headphones")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 7) {
                if let status, status.connected {
                    Text(title(for: status))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)

                    ArtistGoalProgressBar(fraction: status.fraction, height: 8)

                    Text(caption(for: status))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                } else {
                    Text("Get crates for listening")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                    Text("Link Last.fm. Every \(status?.playsPerPack ?? 25) songs you play earns a free crate.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)

            if isWorking {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    .frame(width: 44, height: 44)
            } else if let status, status.connected {
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Circle())
                }
                .accessibilityLabel("Check for new plays")
            } else {
                Button(action: onConnect) {
                    Text("Link")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(lastfmRed)
                        .clipShape(Capsule())
                }
                .accessibilityLabel("Link Last.fm")
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
        )
    }

    private func title(for status: ListeningStatus) -> String {
        if let artist = status.topArtist {
            return "Next crate: \(artist)"
        }
        return "Listening crate"
    }

    private func caption(for status: ListeningStatus) -> String {
        if status.problem == "private_profile" {
            return "Turn off \"Hide recent listening\" in your Last.fm privacy settings."
        }
        if status.reachedDailyCap {
            return "Daily limit reached. Plays count again tomorrow."
        }
        let songs = status.playsToGo == 1 ? "song" : "songs"
        return "\(status.playsToGo) more \(songs) to go."
    }
}

/// Short banner when listening just earned crates.
struct ListeningPackToast: View {
    let grants: [ListeningPackGrant]

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "gift.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
            Text(message)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Capsule().fill(listeningAccent))
        .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
    }

    private var message: String {
        if grants.count == 1, let grant = grants.first {
            return "Your listening earned a \(grant.artistName) crate!"
        }
        return "Your listening earned \(grants.count) crates!"
    }
}
