import AuthenticationServices
import CryptoKit
import Foundation
import Supabase

/// Sign in with Apple for screens other than the main sign-in screen (the onboarding tutorial's
/// "claim your pack" step). Same request and token exchange as `SplashScreen`.
enum AppleSignIn {
    enum Failure: LocalizedError {
        case missingIdToken

        var errorDescription: String? {
            "Apple did not return an identity token. Please try again."
        }
    }

    /// Fills in the request and returns the nonce to pass to `finish`.
    static func prepare(_ request: ASAuthorizationAppleIDRequest) -> String {
        let letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        let nonce = String((0..<32).map { _ in letters.randomElement()! })
        request.requestedScopes = [.fullName, .email]
        request.nonce = SHA256.hash(data: Data(nonce.utf8)).compactMap { String(format: "%02x", $0) }.joined()
        return nonce
    }

    /// True when the player closed Apple's sheet themselves: not an error worth showing.
    static func isCancellation(_ error: Error) -> Bool {
        let nsError = error as NSError
        return (nsError.domain == "com.apple.AuthenticationServices.AuthorizationError" && nsError.code == 1000)
            || (nsError.domain == "AKAuthenticationError" && nsError.code == -7026)
    }

    /// Exchanges Apple's token for a session.
    static func finish(_ authorization: ASAuthorization, nonce: String?) async throws -> Session {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let idToken = credential.identityToken,
              let idTokenString = String(data: idToken, encoding: .utf8) else {
            throw Failure.missingIdToken
        }

        let session: Session
        if let nonce {
            session = try await SupabaseManager.client.auth.signInWithIdToken(
                credentials: .init(provider: .apple, idToken: idTokenString, nonce: nonce)
            )
        } else {
            session = try await SupabaseManager.client.auth.signInWithIdToken(
                credentials: .init(provider: .apple, idToken: idTokenString)
            )
        }

        EventLogger.log("signed_in", [
            "new_account": .bool(Date().timeIntervalSince(session.user.createdAt) < 120),
            "from": .string("prompt"),
        ])

        // Same as the main sign-in screen: reset first so a previous account's id is not reused.
        SuperwallManager.shared.identifyUser(supabaseUserId: session.user.id.uuidString, resetFirst: true)
        return session
    }
}
