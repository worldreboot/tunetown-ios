import SwiftUI
import Supabase

// Environment key to hide tab bar
struct HideTabBarKey: EnvironmentKey {
    static let defaultValue: ((Bool) -> Void)? = nil
}

extension EnvironmentValues {
    var hideTabBar: ((Bool) -> Void)? {
        get { self[HideTabBarKey.self] }
        set { self[HideTabBarKey.self] = newValue }
    }
}

struct ContentView: View {
    @State private var isAuthenticated = false
    @State private var isLoading = true
    @State private var selectedTab = 0
    @State private var isSettingsMenuVisible = false
    @State private var shouldHideTabBar = false
    @State private var needsUsername = false
    @State private var userProfile: UserProfile?
    
    init() {
        // Customize TabBar appearance (fallback for default TabView if needed)
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(red: 0, green: 0, blue: 0, alpha: 1.0)
        
        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = UIColor(red: 68/255, green: 68/255, blue: 68/255, alpha: 1.0)
        itemAppearance.selected.iconColor = UIColor(red: 127/255, green: 108/255, blue: 255/255, alpha: 1.0)
        itemAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor(red: 68/255, green: 68/255, blue: 68/255, alpha: 1.0)]
        itemAppearance.selected.titleTextAttributes = [.foregroundColor: UIColor(red: 127/255, green: 108/255, blue: 255/255, alpha: 1.0)]
        
        appearance.stackedLayoutAppearance = itemAppearance
        appearance.inlineLayoutAppearance = itemAppearance
        appearance.compactInlineLayoutAppearance = itemAppearance
        
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
    
    var body: some View {
        Group {
            if isLoading {
                loadingView
            } else if isAuthenticated && needsUsername {
                usernameSetupView
            } else if isAuthenticated {
                authenticatedContentView
            } else {
                SplashScreen(isAuthenticated: $isAuthenticated)
            }
        }
        .onAppear {
            // Note: ATT permission is now requested after user signs in, not on app launch
            // This prevents the dialog from appearing on the sign-in page
        }
        .onChange(of: isAuthenticated) { newValue in
            handleAuthenticationChange(newValue)
        }
    }
    
    // MARK: - Subviews
    
    private var loadingView: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
        }
        .onAppear {
            Task {
                await checkSession()
            }
        }
    }
    
    private var usernameSetupView: some View {
        UsernameSetupView(isPresented: $needsUsername, onSuccess: {
            Task {
                await checkUsernameStatus()
            }
        })
    }
    
    private var authenticatedContentView: some View {
        ZStack(alignment: .bottom) {
            mainContent
            if !shouldHideTabBar {
                tabBarView
            }
            if isSettingsMenuVisible {
                settingsMenuOverlay
            }
        }
        .background(Color(red: 18/255, green: 18/255, blue: 18/255))
    }
    
    private var mainContent: some View {
        Group {
            switch selectedTab {
            case 0:
                HomeView(onSettingsPress: showSettings)
            case 1:
                LibraryView()
            case 2:
                TradeView()
            case 3:
                InboxView()
            case 4:
                ProfileView(onSettingsPress: showSettings)
            default:
                HomeView(onSettingsPress: showSettings)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.hideTabBar, { shouldHide in
            withAnimation(.easeInOut(duration: 0.25)) {
                shouldHideTabBar = shouldHide
            }
        })
    }
    
    private var tabBarView: some View {
        VStack {
            Spacer()
            CustomTabBar(selectedTab: $selectedTab)
                .ignoresSafeArea(edges: .bottom)
        }
    }
    
    private var settingsMenuOverlay: some View {
        ZStack(alignment: .trailing) {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture {
                    hideSettings()
                }
            
            SettingsMenu(
                onClose: hideSettings,
                onAccountDeleted: {
                    hideSettings()
                    Task {
                        await checkSession()
                    }
                }
            )
            .frame(width: UIScreen.main.bounds.width * 0.9)
            .background(Color(red: 26/255, green: 26/255, blue: 26/255))
            .cornerRadius(24, corners: [.topLeft, .bottomLeft])
            .shadow(color: .black.opacity(0.15), radius: 10, x: -4, y: 0)
            .transition(.move(edge: .trailing))
        }
    }
    
    // MARK: - Helper Methods
    
    private func showSettings() {
        withAnimation(.easeOut(duration: 0.25)) {
            isSettingsMenuVisible = true
        }
    }
    
    private func hideSettings() {
        withAnimation(.easeIn(duration: 0.25)) {
            isSettingsMenuVisible = false
        }
    }
    
    private func handleAuthenticationChange(_ newValue: Bool) {
        if newValue {
            Task {
                do {
                    let session = try await SupabaseManager.client.auth.session
                    let userId = session.user.id.uuidString
                    
                    print("🔍 [ContentView] User authenticated, ensuring profile exists...")
                    await ensureProfileExists(userId: userId)
                    
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    
                    print("🔍 [ContentView] Checking username status...")
                    await checkUsernameStatus()
                    
                    // Link OneSignal device to Supabase user ID (queued if OneSignal not initialized yet)
                    PushNotificationService.shared.loginUser(userId: userId)
                    
                    // Request ATT permission after user signs in (not on sign-in page)
                    AppDelegate.requestATTPermissionAfterSignIn()
                    
                    // Register device for App Attestation if no key exists (fixes bug where new users don't register on first sign-in)
                    // This ensures attestation registration happens immediately after sign-in, not just on app restart
                    if UserDefaults.standard.string(forKey: "TuneTown_Attestation_KeyID") == nil {
                        Task {
                            do {
                                try await AttestationService.shared.registerDevice(userId: userId)
                                print("✅ [ContentView] Device registered for App Attestation after sign-in")
                            } catch {
                                // Log but don't block - registration can fail on simulators
                                print("⚠️ [ContentView] Device registration failed after sign-in (OK on simulator): \(error)")
                            }
                        }
                    } else {
                        print("🔐 [ContentView] Device key exists - skipping registration after sign-in (happy path)")
                    }
                    
                    await MainActor.run {
                        print("📝 [ContentView] needsUsername after check: \(needsUsername)")
                    }
                } catch {
                    print("⚠️ [ContentView] Error in onChange auth handler: \(error)")
                    await MainActor.run {
                        needsUsername = true
                    }
                }
            }
        } else {
            Task { @MainActor in
                needsUsername = false
            }
        }
    }
    
    private func checkSession() async {
        do {
            let session = try await SupabaseManager.client.auth.session
            isAuthenticated = true
            
            // Log auth token for stress testing (check Xcode console)
            print("🔑 [ContentView] Auth Token (for stress testing):")
            print("   \(session.accessToken)")
            print("   Use: export TEST_AUTH_TOKEN='\(session.accessToken)'")
            
            // Identify user with Superwall for webhook mapping
            // Note: We don't reset here because checkSession is called on app launch for existing sessions
            // Reset is handled on actual sign-in (SplashScreen) and account deletion (SettingsMenu)
            let userId = session.user.id.uuidString
            SuperwallManager.shared.identifyUser(supabaseUserId: userId)
            
            // Link OneSignal device to Supabase user ID
            PushNotificationService.shared.loginUser(userId: userId)
            
            // Verify profile exists and create if missing (fallback for trigger failures)
            await ensureProfileExists(userId: userId)
            
            // Check username status
            await checkUsernameStatus()
            
            // Request ATT permission if user already has a session (app launch with existing session)
            AppDelegate.requestATTPermissionAfterSignIn()
            
            // Register device for App Attestation ONLY if no key exists (happy path - 99% of the time)
            // Error handling in signRequest() will catch edge cases (iCloud restore, server revocation)
            if UserDefaults.standard.string(forKey: "TuneTown_Attestation_KeyID") == nil {
                Task {
                    do {
                        try await AttestationService.shared.registerDevice(userId: userId)
                        print("✅ [ContentView] Device registered for App Attestation")
                    } catch {
                        // Log but don't block - registration can fail on simulators
                        print("⚠️ [ContentView] Device registration failed (OK on simulator): \(error)")
                    }
                }
            } else {
                print("🔐 [ContentView] Device key exists - skipping registration (happy path)")
            }
            
            // Set customer user ID for AppsFlyer (maps Supabase user ID)
            // Note: ATT permission will be requested above, and AppsFlyer will start after ATT completes
            Task {
                AppsFlyerService.shared.setCustomerUserId(userId)
                
                // Log initial user identification event
                AppsFlyerService.shared.logEvent("user_identified", withValues: [
                    "supabase_user_id": userId
                ])
                
                // Process any pending invite referrals
                // This checks if the user installed via an invite link
                InviteTrackingService.shared.processInviteReferral(currentUserId: userId) { success, referrerId in
                    if success, let referrerId = referrerId {
                        print("✅ [ContentView] Invite referral processed - Referrer: \(referrerId)")
                        // You can show a welcome message or reward here
                    }
                }
            }
        } catch {
            isAuthenticated = false
            // Logout from OneSignal when session check fails
            PushNotificationService.shared.logoutUser()
        }
        isLoading = false
    }
    
    /// Ensures profile exists, creating it if missing (fallback for database trigger failures)
    private func ensureProfileExists(userId: String) async {
        do {
            // Try to fetch profile - ProfileService will handle creation if missing
            let _ = try await ProfileService.shared.fetchUserProfile(userId: userId)
        } catch {
            // ProfileService.fetchUserProfile already handles creation, but log if it fails
            print("❌ [ContentView] Failed to ensure profile exists: \(error)")
        }
    }
    
    /// Checks if username is valid and sets needsUsername flag
    private func checkUsernameStatus() async {
        do {
            guard let session = try? await SupabaseManager.client.auth.session else {
                print("⚠️ [ContentView] No session when checking username status")
                return
            }
            let userId = session.user.id.uuidString
            
            print("🔍 [ContentView] Fetching profile for user: \(userId)")
            let profile = try await ProfileService.shared.fetchUserProfile(userId: userId)
            
            await MainActor.run {
                userProfile = profile
                
                // Check if username is valid (3-30 chars, letters, numbers, underscores only)
                if let username = profile.username, !username.isEmpty {
                    print("📝 [ContentView] Profile has username: '\(username)'")
                    let pattern = "^[a-zA-Z0-9_]{3,30}$"
                    let regex = try? NSRegularExpression(pattern: pattern)
                    let range = NSRange(location: 0, length: username.utf16.count)
                    let isValid = regex?.firstMatch(in: username, options: [], range: range) != nil
                    needsUsername = !isValid
                    print("✅ [ContentView] Username validation: isValid=\(isValid), needsUsername=\(needsUsername)")
                } else {
                    print("⚠️ [ContentView] Profile has no username or username is empty")
                    needsUsername = true
                }
                
                print("📝 [ContentView] Final needsUsername state: \(needsUsername)")
            }
        } catch {
            print("⚠️ [ContentView] Error checking username status: \(error)")
            // If we can't check, assume username is needed
            await MainActor.run {
                needsUsername = true
                print("📝 [ContentView] Set needsUsername=true due to error")
            }
        }
    }
}

// Extension for custom corner radius
extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

#Preview {
    ContentView()
}
