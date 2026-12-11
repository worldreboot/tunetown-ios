import SwiftUI
import Supabase

/// The settings panel's backing: the flat dark sheet, or a pane of Liquid Glass in the glass theme.
private struct SettingsPanelChrome: ViewModifier {
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue

    func body(content: Content) -> some View {
        if AppTheme.resolve(themeRaw) == .liquidGlass {
            content.themedChromeBackground(
                in: UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 24, style: .continuous),
                classicColor: Color(red: 26/255, green: 26/255, blue: 26/255),
                ignoresSafeArea: true
            )
        } else {
            content
                .background(Color(red: 26/255, green: 26/255, blue: 26/255))
                .cornerRadius(24, corners: [.topLeft, .bottomLeft])
        }
    }
}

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
    @State private var currentUserId: String?
    @State private var hasCompletedPreUsernameOnboarding = true
    @State private var isResolvingPostAuthRoute = false
    @State private var hasStartedInitialSessionCheck = false
    @State private var showingLaunchIntro = true
    /// The new-player tutorial: shown to signed-out players when its server flag is on.
    @ObservedObject private var onboarding = OnboardingService.shared
    /// "I already have an account" in the tutorial: show the plain sign-in screen instead.
    @State private var showPlainSignIn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue

    /// Liquid Glass theme (iOS 26+ only): Apple's TabView draws the tab bar. Otherwise CustomTabBar.
    private var usesNativeTabs: Bool { AppTheme.resolve(themeRaw) == .liquidGlass }
    
    init() {
        // Where the glass TabView can appear, leave the system tab bar alone: an opaque
        // appearance would paint over its glass.
        guard !AppTheme.isLiquidGlassSupported else { return }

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
        ZStack {
            routedContent
                .accessibilityHidden(showsCoinSplash)
                .allowsHitTesting(!showsCoinSplash)
            if showsCoinSplash {
                FallingCoinSplashView()
            }
        }
        .task {
            // Give a fast local session check one short beat while routing runs underneath.
            if !reduceMotion {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
            }
            showingLaunchIntro = false
        }
        .onChange(of: isLoading) { newValue in
            debugRoute("isLoading changed to \(newValue)")
        }
        .onChange(of: isAuthenticated) { newValue in
            debugRoute("isAuthenticated changed to \(newValue)")
        }
        .onChange(of: isResolvingPostAuthRoute) { newValue in
            debugRoute("isResolvingPostAuthRoute changed to \(newValue)")
        }
        .onChange(of: needsUsername) { newValue in
            debugRoute("needsUsername changed to \(newValue)")
        }
        .onChange(of: hasCompletedPreUsernameOnboarding) { newValue in
            debugRoute("hasCompletedPreUsernameOnboarding changed to \(newValue)")
        }
    }

    private var showsCoinSplash: Bool {
        (showingLaunchIntro && !reduceMotion) || isLoading || (isAuthenticated && isResolvingPostAuthRoute)
            || (!isAuthenticated && !onboarding.hasLoadedConfig)
    }

    @ViewBuilder private var routedContent: some View {
        if isLoading {
            loadingView
        } else if isAuthenticated && isResolvingPostAuthRoute {
            postAuthResolvingView
        } else if isAuthenticated && needsUsername && !hasCompletedPreUsernameOnboarding && !onboarding.showsSignedInSteps {
            // The tutorial replaces this intro for players who came in through it.
            preUsernameOnboardingView
        } else if isAuthenticated && needsUsername {
            usernameSetupView
        } else if isAuthenticated && onboarding.showsSignedInSteps {
            onboardingView
        } else if isAuthenticated {
            authenticatedContentView
                .onAppear { onboarding.markExistingPlayer() }
        } else if !onboarding.hasLoadedConfig {
            // Find out whether the tutorial is on before choosing the first screen.
            Color.black.ignoresSafeArea()
                .task { await onboarding.loadConfig() }
        } else if onboarding.showsSignedOutSteps && !showPlainSignIn {
            onboardingView
        } else {
            splashScreenView
                .overlay(alignment: .topLeading) {
                    if onboarding.showsSignedOutSteps {
                        Button(action: { showPlainSignIn = false }) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                                .background(Color.black.opacity(0.4))
                                .clipShape(Circle())
                        }
                        .accessibilityLabel("Back to the tutorial")
                        .padding(.leading, 12)
                        .padding(.top, 8)
                    }
                }
        }
    }

    private var onboardingView: some View {
        OnboardingFlowView(
            onboarding: onboarding,
            isAuthenticated: Binding(
                get: { isAuthenticated },
                set: { newValue in
                    debugRoute("Onboarding binding set isAuthenticated=\(newValue)")
                    handleAuthenticationChange(newValue)
                }
            ),
            onHaveAccount: { showPlainSignIn = true }
        )
    }
    
    // MARK: - Subviews
    
    private var loadingView: some View {
        Color.clear
            .onAppear {
                debugRoute("loadingView appeared")
                guard !hasStartedInitialSessionCheck else { return }
                hasStartedInitialSessionCheck = true

                debugRoute("starting initial session check and watchdog")
                Task {
                    await forceExitInitialLoadingIfNeeded(after: 8)
                }

                Task {
                    await checkSession()
                }
            }
    }

    private var postAuthResolvingView: some View {
        Color.clear
            .onAppear {
                debugRoute("postAuthResolvingView appeared; starting watchdog")
                Task {
                    await forceExitPostAuthLoadingIfNeeded(after: 8)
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

    private var preUsernameOnboardingView: some View {
        NewUserOnboardingView(onContinue: completePreUsernameOnboarding)
            .onAppear {
                debugRoute("preUsernameOnboardingView appeared")
            }
    }

    private var splashScreenView: some View {
        SplashScreen(isAuthenticated: Binding(
            get: { isAuthenticated },
            set: { newValue in
                debugRoute("SplashScreen binding set isAuthenticated=\(newValue)")
                handleAuthenticationChange(newValue)
            }
        ))
        .onAppear {
            debugRoute("splashScreenView appeared")
        }
    }
    
    private var authenticatedContentView: some View {
        ZStack(alignment: .bottom) {
            mainContent
            if !usesNativeTabs && !shouldHideTabBar {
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
            if usesNativeTabs {
                nativeGlassTabs
            } else {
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: selectedTab) { tab in
            let names = ["home", "library", "trade", "inbox", "profile"]
            EventLogger.log("tab_viewed", ["tab": .string(names.indices.contains(tab) ? names[tab] : "home")])
        }
        .environment(\.hideTabBar, { shouldHide in
            withAnimation(.easeInOut(duration: 0.25)) {
                shouldHideTabBar = shouldHide
            }
        })
    }
    
    /// The glass theme's tabs. Empty where Liquid Glass doesn't exist, which `usesNativeTabs`
    /// already rules out.
    @ViewBuilder
    private var nativeGlassTabs: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            NativeGlassTabs(
                selectedTab: $selectedTab,
                isTabBarHidden: shouldHideTabBar,
                onSettingsPress: showSettings
            )
        }
        #endif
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
            .modifier(SettingsPanelChrome())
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
        debugRoute("handleAuthenticationChange(\(newValue)) entered")
        if newValue {
            isAuthenticated = true
            isResolvingPostAuthRoute = true

            Task {
                do {
                    debugRoute("post-sign-in auth session fetch starting")
                    let session = try await authSessionWithTimeout(seconds: 8)
                    let userId = session.user.id.uuidString
                    debugRoute("post-sign-in auth session fetched userId=\(userId)")
                    await preparePreUsernameOnboarding(for: userId)
                    
                    print("🔍 [ContentView] User authenticated, ensuring profile exists...")
                    await resolvePostAuthRoute(userId: userId)
                    await maybeShowStartupPaywallIfEligible()
                    
                    // Link OneSignal device to Supabase user ID (queued if OneSignal not initialized yet)
                    PushNotificationService.shared.loginUser(userId: userId)
                    
                    // Request ATT permission after user signs in (not on sign-in page)
                    AppDelegate.requestATTPermissionAfterSignIn()

                    // Unlock any Pro/Boost subscription this Apple ID already owns.
                    Task { await SubscriptionSyncService.shared.sync(force: true) }
                    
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
                        isResolvingPostAuthRoute = false
                    }
                }
            }
        } else {
            debugRoute("clearing authenticated route state")
            isAuthenticated = false
            needsUsername = false
            currentUserId = nil
            hasCompletedPreUsernameOnboarding = true
            isResolvingPostAuthRoute = false
            showPlainSignIn = false
        }
    }
    
    private func checkSession() async {
        do {
            debugRoute("initial auth session fetch starting")
            let session = try await authSessionWithTimeout(seconds: 8)
            debugRoute("initial auth session fetch succeeded")
            await MainActor.run {
                isAuthenticated = true
            }
            
            #if DEBUG
            print("🔑 [ContentView] Auth Token (for stress testing):")
            print("   \(session.accessToken)")
            print("   Use: export TEST_AUTH_TOKEN='\(session.accessToken)'")
            #endif
            
            // Identify user with Superwall for webhook mapping
            // Note: We don't reset here because checkSession is called on app launch for existing sessions
            // Reset is handled on actual sign-in (SplashScreen) and account deletion (SettingsMenu)
            let userId = session.user.id.uuidString
            debugRoute("initial session userId=\(userId)")
            await preparePreUsernameOnboarding(for: userId)
            await MainActor.run {
                isResolvingPostAuthRoute = true
                isLoading = false
            }
            SuperwallManager.shared.identifyUser(supabaseUserId: userId)
            
            // Link OneSignal device to Supabase user ID
            PushNotificationService.shared.loginUser(userId: userId)
            
            // Verify profile exists and create if missing (fallback for trigger failures)
            await resolvePostAuthRoute(userId: userId)
            await maybeShowStartupPaywallIfEligible()
            
            // Request ATT permission if user already has a session (app launch with existing session)
            AppDelegate.requestATTPermissionAfterSignIn()

            // Re-check subscriptions on launch, in case a purchase or renewal was missed.
            Task { await SubscriptionSyncService.shared.sync(force: true) }
            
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
            print("⚠️ [ContentView] Session check failed or timed out: \(error)")
            await MainActor.run {
                isAuthenticated = false
                isLoading = false
                isResolvingPostAuthRoute = false
            }
            // Logout from OneSignal when session check fails
            PushNotificationService.shared.logoutUser()
        }
    }

    @MainActor
    private func forceExitInitialLoadingIfNeeded(after seconds: UInt64) async {
        debugRoute("initial loading watchdog sleeping \(seconds)s")
        try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)

        guard isLoading else { return }
        print("⚠️ [ContentView] Force exiting initial loading watchdog")
        isLoading = false
        isResolvingPostAuthRoute = false
        isAuthenticated = false
    }

    @MainActor
    private func forceExitPostAuthLoadingIfNeeded(after seconds: UInt64) async {
        debugRoute("post-auth route watchdog sleeping \(seconds)s")
        try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)

        guard isAuthenticated && isResolvingPostAuthRoute else { return }
        print("⚠️ [ContentView] Force exiting post-auth loading watchdog")
        needsUsername = true
        isResolvingPostAuthRoute = false
    }

    private func resolvePostAuthRoute(userId: String) async {
        do {
            debugRoute("resolvePostAuthRoute starting userId=\(userId)")
            try await withTimeout(seconds: 8) {
                debugRoute("ensureProfileExists starting userId=\(userId)")
                await ensureProfileExists(userId: userId)
                debugRoute("ensureProfileExists finished userId=\(userId)")

                try? await Task.sleep(nanoseconds: 500_000_000)

                print("🔍 [ContentView] Checking username status...")
                debugRoute("checkUsernameStatus starting userId=\(userId)")
                await checkUsernameStatus(userId: userId)
                debugRoute("checkUsernameStatus finished userId=\(userId)")
            }
        } catch {
            print("⚠️ [ContentView] Timed out resolving username route: \(error)")
            await MainActor.run {
                needsUsername = true
            }
        }

        await MainActor.run {
            debugRoute("resolvePostAuthRoute finished; clearing resolver")
            isResolvingPostAuthRoute = false
        }
    }

    @MainActor
    private func maybeShowStartupPaywallIfEligible() {
        // Not while the player is still being set up (choosing a username, or in the tutorial).
        // hasCompletedPreUsernameOnboarding is deliberately not checked: it is only ever set by
        // the screen shown before choosing a username, so an existing player signing in on a new
        // install never has it, and never got this paywall.
        guard isAuthenticated,
              !isResolvingPostAuthRoute,
              !needsUsername,
              !onboarding.showsSignedInSteps else {
            return
        }

        SuperwallManager.shared.maybePresentStartupPaywall()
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
        guard let currentUserId else {
            print("⚠️ [ContentView] No current user id when checking username status")
            return
        }

        await checkUsernameStatus(userId: currentUserId)
    }

    /// Checks if username is valid and sets needsUsername flag.
    private func checkUsernameStatus(userId: String) async {
        do {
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

            // An account with no username yet is brand new: after the username screen it gets
            // the tutorial. Only here, where the profile was actually read: a failed check also
            // asks for a username, but says nothing about whether the account is new.
            if await MainActor.run(body: { needsUsername }) {
                await onboarding.loadConfig()
                await MainActor.run { onboarding.beginForNewAccount() }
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

    @MainActor
    private func preparePreUsernameOnboarding(for userId: String) {
        currentUserId = userId
        hasCompletedPreUsernameOnboarding = UserDefaults.standard.bool(forKey: preUsernameOnboardingKey(for: userId))
        debugRoute("prepared onboarding for userId=\(userId), completed=\(hasCompletedPreUsernameOnboarding)")
    }

    private func completePreUsernameOnboarding() {
        debugRoute("completePreUsernameOnboarding tapped")
        if let currentUserId {
            UserDefaults.standard.set(true, forKey: preUsernameOnboardingKey(for: currentUserId))
        }

        withAnimation(.easeInOut(duration: 0.25)) {
            hasCompletedPreUsernameOnboarding = true
        }
    }

    private func preUsernameOnboardingKey(for userId: String) -> String {
        "TuneTown_PreUsernameOnboardingCompleted_\(userId)"
    }

    private func authSessionWithTimeout(seconds: Double) async throws -> Session {
        debugRoute("authSessionWithTimeout started seconds=\(seconds)")
        return try await raceTimeout(seconds: seconds) {
            try await SupabaseManager.client.auth.session
        }
    }

    private func withTimeout(
        seconds: Double,
        operation: @escaping () async -> Void
    ) async throws {
        debugRoute("withTimeout started seconds=\(seconds)")
        try await raceTimeout(seconds: seconds) {
            await operation()
        }
    }

    private func raceTimeout<Value>(
        seconds: Double,
        operation: @escaping () async throws -> Value
    ) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            let gate = TimeoutContinuationGate<Value>()

            let operationTask = Task {
                do {
                    let value = try await operation()
                    gate.resume(continuation, with: .success(value))
                } catch {
                    gate.resume(continuation, with: .failure(error))
                }
            }

            Task {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                operationTask.cancel()
                debugRoute("raceTimeout fired after \(seconds)s")
                gate.resume(continuation, with: .failure(TimeoutError()))
            }
        }
    }

    @MainActor
    private func currentRouteName() -> String {
        if isLoading {
            return "initialLoading"
        } else if isAuthenticated && isResolvingPostAuthRoute {
            return "postAuthResolving"
        } else if isAuthenticated && needsUsername && !hasCompletedPreUsernameOnboarding {
            return "preUsernameOnboarding"
        } else if isAuthenticated && needsUsername {
            return "usernameSetup"
        } else if isAuthenticated {
            return "authenticatedContent"
        } else {
            return "splash"
        }
    }

    private func debugRoute(_ message: String) {
        Task { @MainActor in
            print("🧭 [ContentView] \(message) | route=\(currentRouteName()) isLoading=\(isLoading) isAuthenticated=\(isAuthenticated) isResolvingPostAuthRoute=\(isResolvingPostAuthRoute) needsUsername=\(needsUsername) onboardingCompleted=\(hasCompletedPreUsernameOnboarding) currentUserId=\(currentUserId ?? "nil")")
        }
    }

    private struct TimeoutError: Error {}
}

private final class TimeoutContinuationGate<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var hasResumed = false

    func resume(
        _ continuation: CheckedContinuation<Value, Error>,
        with result: Result<Value, Error>
    ) {
        lock.lock()
        guard !hasResumed else {
            lock.unlock()
            return
        }
        hasResumed = true
        lock.unlock()

        switch result {
        case .success(let value):
            continuation.resume(returning: value)
        case .failure(let error):
            continuation.resume(throwing: error)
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
