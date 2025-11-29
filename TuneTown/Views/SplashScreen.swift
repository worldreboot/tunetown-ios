import SwiftUI
import AuthenticationServices
import Supabase
import CryptoKit

struct SplashScreen: View {
    @Binding var isAuthenticated: Bool
    @State private var activeSlide = 0
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var currentNonce: String?
    
    struct ScreenData: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let imageName: String
        let isInteractive: Bool
    }
    
    let screens: [ScreenData] = [
        ScreenData(title: "Welcome to Tune64", subtitle: "Collect, Trade, and Battle with your favorite music.", imageName: "music.note.list", isInteractive: false),
        ScreenData(title: "Collect Drops", subtitle: "Open crates to find rare songs and build your collection.", imageName: "cube.box.fill", isInteractive: false),
        ScreenData(title: "Trade with Friends", subtitle: "Complete your collection by trading duplicates with others.", imageName: "arrow.triangle.2.circlepath", isInteractive: false),
        ScreenData(title: "Interactive", subtitle: "Falling cards animation placeholder", imageName: "sparkles", isInteractive: true)
    ]
    
    var body: some View {
        ZStack {
            LinearGradient(gradient: Gradient(colors: [.black, .black]), startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            
            VStack {
                // Header
                HStack {
                    Image(systemName: "circle.circle")
                        .resizable()
                        .frame(width: 40, height: 40)
                        .foregroundColor(.white)
                    
                    Text("tune64")
                        .font(.monumentExtended(size: 32))
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .tracking(1)
                }
                .padding(.top, 60)
                
                // Carousel
                TabView(selection: $activeSlide) {
                    ForEach(0..<screens.count, id: \.self) { index in
                        VStack {
                            if screens[index].isInteractive {
                                ZStack {
                                    Color.black
                                    Text("Interactive Animation Placeholder")
                                        .foregroundColor(.gray)
                                    Image(systemName: screens[index].imageName)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 200, height: 200)
                                        .foregroundColor(.purple.opacity(0.5))
                                }
                                .frame(height: 300)
                            } else {
                                Image(systemName: screens[index].imageName)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 200, height: 200)
                                    .foregroundColor(.white)
                                    .padding(.bottom, 40)
                            }
                            
                            VStack(spacing: 16) {
                                Text(screens[index].title)
                                    .font(.system(size: 32, weight: .bold))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                
                                Text(screens[index].subtitle)
                                    .font(.system(size: 18))
                                    .foregroundColor(.white.opacity(0.9))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 32)
                            }
                            .padding(.vertical, 20)
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .automatic))
                
                // Auth Buttons
                VStack(spacing: 16) {
                    // Apple Sign In
                    SignInWithAppleButton(.signIn) { request in
                        let nonce = SupabaseManager.client.auth.randomNonce()
                        currentNonce = nonce
                        request.requestedScopes = [.fullName, .email]
                        request.nonce = sha256(nonce)
                    } onCompletion: { result in
                        handleAppleSignInResult(result)
                    }
                    .signInWithAppleButtonStyle(.whiteOutline)
                    .frame(height: 50)
                    .cornerRadius(30)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 50)
            }
            
            if isLoading {
                Color.black.opacity(0.5).ignoresSafeArea()
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            }
            
            if let error = errorMessage {
                VStack {
                    Spacer()
                    Text(error)
                        .foregroundColor(.white)
                        .padding()
                        .background(Color.red.opacity(0.8))
                        .cornerRadius(10)
                        .padding(.bottom, 20)
                }
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        errorMessage = nil
                    }
                }
            }
        }
    }
    
    func handleAppleSignInResult(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authResults):
            isLoading = true
            Task {
                do {
                    guard let credential = authResults.credential as? ASAuthorizationAppleIDCredential,
                          let idToken = credential.identityToken,
                          let idTokenString = String(data: idToken, encoding: .utf8) else {
                        throw AuthError.missingIdToken
                    }
                    
                    // Sign in with Supabase
                    if let nonce = currentNonce {
                        let _ = try await SupabaseManager.client.auth.signInWithIdToken(credentials: .init(provider: .apple, idToken: idTokenString, nonce: nonce))
                    } else {
                        let _ = try await SupabaseManager.client.auth.signInWithIdToken(credentials: .init(provider: .apple, idToken: idTokenString))
                    }
                    
                    // Identify user with Superwall for webhook mapping
                    if let user = try? await SupabaseManager.client.auth.session.user {
                        SuperwallManager.shared.identifyUser(supabaseUserId: user.id.uuidString)
                    }
                    
                    await MainActor.run {
                        isLoading = false
                        isAuthenticated = true
                    }
                } catch {
                    await MainActor.run {
                        isLoading = false
                        errorMessage = error.localizedDescription
                    }
                }
            }
        case .failure(let error):
            // Handle user cancellation gracefully
            let nsError = error as NSError
            if nsError.domain == "com.apple.AuthenticationServices.AuthorizationError" && nsError.code == 1000 {
                // User canceled - don't show error message
                isLoading = false
                return
            }
            if nsError.domain == "AKAuthenticationError" && nsError.code == -7026 {
                // User canceled or dismissed - don't show error message
                isLoading = false
                return
            }
            // For other errors, show the message
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }
    
    enum AuthError: Error {
        case missingIdToken
    }
    
    private func sha256(_ input: String) -> String {
        let inputData = Data(input.utf8)
        let hashedData = SHA256.hash(data: inputData)
        return hashedData.compactMap { String(format: "%02x", $0) }.joined()
    }
}

// Extension for nonce generation (helper)
extension AuthClient {
    func randomNonce() -> String {
        // Simple random string for example; use proper crypto in production
        let length = 32
        let letters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        return String((0..<length).map { _ in letters.randomElement()! })
    }
}

#Preview {
    SplashScreen(isAuthenticated: .constant(false))
}
