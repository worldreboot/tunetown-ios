# TuneTown Rhythm Game Code Bundle

Generated from the local repository for a focused engineering review.

Runtime path:

1. HomeView opens RhythmGameSelectionView.
2. RhythmGameSelectionView fetches a chart through RhythmGameService.getBeatChart.
3. RhythmGameView prepares audio, chart notes, HUD, tutorial, calibration, and results.
4. MetalRhythmGameView / MetalRhythmSession render, time, judge, score, and record replay events.
5. RhythmGameService.submitRun sends counts, replay data, and optional App Attestation to the backend.
6. Supabase edge functions verify, score, reward, persist, and update leaderboard data.

Notes:

- Active iOS gameplay uses MetalRhythmGameView.swift.
- OpenGLESView.swift and RhythmGameNativeView.swift are excluded by project.yml and are listed as legacy/reference only.
- Binary image/audio/font assets are not inlined.
- The sample JSON chart is included after source code because it is data, not implementation.

## Table of Contents

- Project wiring and app entry points
- Active iOS rhythm game implementation
- Backend chart, scoring, reward, verification, and leaderboard implementation
- Sample chart data
- Legacy/reference implementations

# Project Wiring And Entry Points

## EXCERPT: project.yml

Shows source inclusion and explicit rhythm-native exclusions.

```yaml
name: TuneTown
options:
  bundleIdPrefix: com.liglius
  deploymentTarget:
    iOS: "16.4"
  developmentLanguage: en
  xcodeVersion: "15.0"

targets:
  TuneTown:
    type: application
    platform: iOS
    deploymentTarget: "16.4"
    sources:
      - path: TuneTown
        excludes:
          - "**/*.md"
          - "Fonts/**"
          - "Native/OpenGLESView.swift"
          - "Views/RhythmGameNativeView.swift"
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.liglius.tunetown
        PRODUCT_NAME: TuneTown
        SWIFT_VERSION: "5.9"
        INFOPLIST_FILE: TuneTown/Info.plist
        CODE_SIGN_STYLE: Manual
        CODE_SIGN_ENTITLEMENTS: TuneTown/TuneTown.entitlements
        DEVELOPMENT_TEAM: "5X83WQBKD2"
        TARGETED_DEVICE_FAMILY: "1"
        SWIFT_DEBUG_DYLIB_ENABLED: NO
        ENABLE_DEBUG_DYLIB: NO
        ENABLE_PREVIEWS: NO
        CLANG_CXX_LANGUAGE_STANDARD: "c++17"
        CLANG_CXX_LIBRARY: "libc++"
        OTHER_CPLUSPLUSFLAGS: "$(OTHER_CFLAGS) -fmodules"
        SWIFT_OBJC_BRIDGING_HEADER: "TuneTown/Native/TuneTown-Bridging-Header.h"
        HEADER_SEARCH_PATHS: "$(SRCROOT)/TuneTown/Native"
      configs:
        Debug:
          CODE_SIGN_IDENTITY: "iPhone Developer: Created via API (75HPDDF23T)"
          PROVISIONING_PROFILE_SPECIFIER: "Tune64 Development 1783195598"
        Release:
          CODE_SIGN_IDENTITY: "Apple Distribution"
          PROVISIONING_PROFILE_SPECIFIER: "Tune64"
    frameworks:
      - OpenGLES
    dependencies:
      - target: OneSignalNotificationServiceExtension
        embed: true
      - package: supabase-swift
        product: Supabase
      - package: superwall-ios
        product: SuperwallKit
      - package: appsflyer-framework

```

## EXCERPT: TuneTown/Views/HomeView.swift

Shows the state and first visible entry points for opening rhythm game selection.

```swift
import SwiftUI
import Supabase

struct HomeView: View {
    var onSettingsPress: (() -> Void)? = nil
    private let isAlbumdleEnabled = false

    @StateObject private var viewModel = HomeViewModel()
    @State private var currentUserId: String?
    @State private var hoverAnimationY: CGFloat = 0
    @State private var wallWidth: CGFloat = UIScreen.main.bounds.width - 30
    @State private var wallHeight: CGFloat = 500
    @State private var showRhythmGameSelection: Bool = false
    @State private var showSongdle: Bool = false
    @State private var showInviteShareOptions: Bool = false
    @State private var referralInvitePreviews: [ReferralInvitePreview] = []

    var body: some View {
        NavigationView {
            ZStack {
                Color.black.ignoresSafeArea()

                GeometryReader { geometry in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 20) {
                        // App Title
                        Text("tune64")
                            .font(.monumentExtended(size: min(UIScreen.main.bounds.width * 0.22, 80)))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .padding(.top, 20)
                            .padding(.bottom, 12)

                        // App Icons & Tooltips
                        VStack(spacing: 0) {
                            ZStack(alignment: .top) {
                                // App Icon Tooltip (Above)
                                if viewModel.shouldShowAppIconTooltip {
                                    TooltipView(
                                        text: "Tap to play rhythm games and earn coins",
                                        color: Color(red: 1.0, green: 0.84, blue: 0.0),
                                        isDismissed: $viewModel.isAppIconTooltipDismissed,
                                        arrowDirection: .down,
                                        fontSize: 11,
                                        verticalPadding: 8,
                                        horizontalPadding: 12,
                                        cornerRadius: 8
                                    )
                                    .offset(y: hoverAnimationY - 60)
                                }

                                // App Icon
                                Button(action: {
                                    print("🎮 [HomeView] Rhythm game button tapped, setting showRhythmGameSelection = true")
                                    showRhythmGameSelection = true
                                }) {
                                    AsyncImage(url: Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png")) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                    } placeholder: {
                                        Image(systemName: "music.note.circle.fill")
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                    }
                                    .frame(width: 200, height: 200)
                                    .foregroundColor(.white)
                                    .offset(y: hoverAnimationY)
                                }

                                // Zero Coins Tooltip
                                if (viewModel.inGameCurrency ?? 0.0) == 0.0 && !viewModel.isTooltipDismissed {
                                    TooltipView(
                                        text: "Play drops to earn coins!",
                                        color: Color(red: 1.0, green: 0.84, blue: 0.0),
                                        isDismissed: $viewModel.isTooltipDismissed
                                    )
                                    .offset(y: hoverAnimationY + 220)
                                }
                            }
                        }
                        .frame(height: 240)
                        .padding(.bottom, -30) // Reduce gap between app icon and crates
                        .onAppear {
                            // Start the hovering animation - continuous loop
                            // Use a slight delay to ensure the view is fully rendered
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                withAnimation(
                                    Animation.easeInOut(duration: 2.0)
                                        .repeatForever(autoreverses: true)
                                ) {
                                    hoverAnimationY = -20
                                }
                            }
                        }
                        .onDisappear {
                            // Reset animation when view disappears
                            hoverAnimationY = 0
                        }

                        // Featured Crates Section
                        if !viewModel.purchasedCrates.isEmpty {
                            VStack {
                                // Crates Tooltip
                                if !viewModel.isCratesTooltipDismissed {
                                    TooltipView(
                                        text: "Tap to open drop",
                                        color: Color(red: 1.0, green: 0.84, blue: 0.0),
                                        isDismissed: $viewModel.isCratesTooltipDismissed
                                    )
                                    .padding(.bottom, 8)
                                }

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 16) {
                                        ForEach(viewModel.purchasedCrates) { crate in
                                            NavigationLink(destination: CrateDetailsView(crate: crate)) {
                                                CrateItemView(
                                                    crate: crate,

```

## EXCERPT: TuneTown/Views/HomeView.swift

Shows the full-screen presentation path for RhythmGameSelectionView.

```swift
                onInstagramStory: {
                    openInstagramInvite(shareMethod: "instagram")
                },
                onInstagramDM: {
                    openInstagramInvite(shareMethod: "instagram_dm")
                },
                onDismiss: {
                    showInviteShareOptions = false
                }
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $showRhythmGameSelection) {
            NavigationView {
                RhythmGameSelectionView()
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Close") {
                                print("🎮 [HomeView] Close button tapped, setting showRhythmGameSelection = false")
                                showRhythmGameSelection = false
                            }
                            .foregroundColor(.white)
                        }
                    }
            }
            .onAppear {
                print("🎮 [HomeView] fullScreenCover appeared, RhythmGameSelectionView should be visible")
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { isAlbumdleEnabled && showSongdle },
            set: { showSongdle = $0 }
        )) {
            if isAlbumdleEnabled {
                NavigationView {
                    SongdleView()
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Close") {
                                    showSongdle = false
                                }
                                .foregroundColor(.white)
                            }
                        }
                }
            }
        }
        .onChange(of: showRhythmGameSelection) { newValue in
            // Refresh currency when returning from rhythm game (user may have earned coins)
            if !newValue {
                print("🔄 [HomeView] Rhythm game selection dismissed, refreshing currency...")
                if let userId = currentUserId {
                    Task {
                        await viewModel.loadProfile()
                        await viewModel.loadRhythmGameStatus()
                    }
                }
            }

```

## EXCERPT: TuneTown/ViewModels/HomeViewModel.swift

Shows rhythm-game status state used by HomeView.

```swift
import Foundation
import SwiftUI
import Combine

// MARK: - Home View Model
@MainActor
class HomeViewModel: ObservableObject {
    // User Profile
    @Published var userProfile: UserProfile?
    @Published var isLoadingProfile = false
    @Published var avatarUrl: String?
    @Published var auxRating: Int?
    @Published var inGameCurrency: Double?
    @Published var userSubscriptionTier: String?
    @Published var auxRank: String?
    @Published var auxRankTier: Int?
    @Published var auxStars: Int = 0
    @Published var avatarUploading = false
    @Published var hasActiveBoost: Bool = false
    @Published var isPro: Bool = false
    @Published var coinMultiplier: Double = 0.5 // Default to free user multiplier
    @Published var hasPlayedRhythmGame = false
    @Published var hasLoadedRhythmGameStatus = false

    // Drops
    @Published var unopenedDrops: [UnopenedDrop] = []
    @Published var openedDrops: [OpenedDrop] = []
    @Published var unopenedCount: Int = 0
    @Published var uniqueOpenedCardCount: Int = 0
    @Published var isLoadingDrops = false
    @Published var isLoadingMore = false

    // Crates
    @Published var purchasedCrates: [PurchasedCrate] = []
    @Published var isLoadingCrates = false
    @Published var unboxedCrates: Set<String> = [] // Track unboxed crates to filter them out

    // Trade Wall
    @Published var tradeProfileItems: [PlacedItem] = []
    @Published var isTradeProfileLoading = false

    // Top Artists
    @Published var topArtists: [TopArtist] = []
    @Published var isLoadingTopArtists = false

    // Last.fm
    @Published var isLastfmConnected: Bool? = nil
    @Published var isCheckingLastfm = false

    // Tooltips
    @Published var isTooltipDismissed = false
    @Published var isCratesTooltipDismissed = false {
        didSet {
            // Persist crates tooltip dismissal state
            UserDefaults.standard.set(isCratesTooltipDismissed, forKey: "isCratesTooltipDismissed")
        }
    }
    @Published var isHundredCoinsTooltipDismissed = false
    @Published var isAppIconTooltipDismissed = false {
        didSet {
            guard let currentUserId else { return }
            UserDefaults.standard.set(isAppIconTooltipDismissed, forKey: appIconTooltipDismissedKey(for: currentUserId))
        }
    }

    var shouldShowAppIconTooltip: Bool {
        hasLoadedRhythmGameStatus && !hasPlayedRhythmGame && !isAppIconTooltipDismissed
    }

    // Modals
    @Published var selectedDrop: Drop? = nil
    @Published var isModalVisible = false
    @Published var isUnopenedModalVisible = false
    @Published var currentUnopenedIndex = 0
    @Published var openingState: OpeningState = .idle
    @Published var isGetSongsModalVisible = false
    @Published var isConfirmModalVisible = false
    @Published var shouldReopenShopAfterConfirm = false

    // Navigation
    @Published var selectedCrateForDetails: PurchasedCrate? = nil
    @Published var showCrateDetails = false

    // Shop
    @Published var searchQuery = ""
    @Published var artistCrates: [ArtistCrate] = []
    @Published var isLoadingArtists = false
    @Published var selectedCrate: ArtistCrate? = nil
    @Published var purchaseQuantity = 1
    @Published var isPurchasing = false

```

## EXCERPT: TuneTown/ViewModels/HomeViewModel.swift

Shows has-played rhythm-game status loading.

```swift
        do {
            let artists = try await TopArtistsService.shared.fetchTopArtists(userId: userId)
            topArtists = artists
        } catch {
            print("Error loading top artists: \(error)")
        }
    }

    func loadRhythmGameStatus() async {
        guard let userId = currentUserId else { return }

        do {
            hasPlayedRhythmGame = try await RhythmGameService.shared.hasPlayedRhythmGame(userId: userId)
        } catch {
            print("Error loading rhythm game status: \(error)")
        }

        hasLoadedRhythmGameStatus = true
    }

    func checkLastfmConnection() async {
        guard let userId = currentUserId else { return }

        isCheckingLastfm = true
        defer { isCheckingLastfm = false }


```

## EXCERPT: TuneTown/App/AppDelegate.swift

Shows orientation locking support used by RhythmGameView.

```swift
import UIKit
import AppsFlyerLib
import AppTrackingTransparency

/// AppDelegate for handling app lifecycle events required by AppsFlyer and OneSignal
class AppDelegate: NSObject, UIApplicationDelegate {
    private static var orientationLock: UIInterfaceOrientationMask = .portrait

    /// Flag to track if we've already requested ATT permission this session
    private static var hasRequestedATT = false

    /// Flag to track if OneSignal has been initialized
    private static var hasInitializedOneSignal = false

    /// Store launch options for delayed OneSignal initialization
    private var storedLaunchOptions: [UIApplication.LaunchOptionsKey: Any]?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        // AppsFlyer initialization is handled in AppsFlyerService

        // Store launch options for later - we'll initialize OneSignal AFTER ATT completes
        // This prevents permission dialog conflicts
        self.storedLaunchOptions = launchOptions

        // Note: ATT permission is now requested after user signs in, not on app launch
        // This prevents the dialog from appearing on the sign-in page

        return true
    }

    /// Public method to request ATT permission - called after user signs in
    static func requestATTPermissionAfterSignIn() {
        // Only request once per app session
        guard !AppDelegate.hasRequestedATT else {
            print("ℹ️ [AppDelegate] ATT permission already requested in this session")
            return
        }

        // Check iOS version
        guard #available(iOS 14, *) else {
            print("ℹ️ [AppDelegate] ATT not available (iOS < 14)")
            // Start AppsFlyer and OneSignal for older iOS
            AppsFlyerService.shared.start()
            AppDelegate.shared?.initializeOneSignalIfNeeded()

            // Request notification permission since ATT is not needed on older iOS
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                print("🔔 [AppDelegate] Requesting notification permission (iOS < 14)...")
                PushNotificationService.shared.requestNotificationPermissionIfNeeded()
            }
            return
        }

        // Check current status first
        let currentStatus = ATTrackingManager.trackingAuthorizationStatus
        print("📱 [AppDelegate] Current ATT status: \(currentStatus.rawValue) (0=notDetermined, 1=restricted, 2=denied, 3=authorized)")

        // If already determined, don't request again - just start services
        if currentStatus != .notDetermined {
            print("ℹ️ [AppDelegate] ATT already determined, skipping request")
            AppDelegate.hasRequestedATT = true
            AppsFlyerService.shared.start()
            AppDelegate.shared?.initializeOneSignalIfNeeded()

            // Request notification permission since ATT is already complete
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                print("🔔 [AppDelegate] Requesting notification permission (ATT already complete)...")
                PushNotificationService.shared.requestNotificationPermissionIfNeeded()
            }
            return
        }

        AppDelegate.hasRequestedATT = true

        print("📱 [AppDelegate] Requesting ATT permission after sign-in...")

        // Request with a small delay to ensure UI is fully ready
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            print("📱 [AppDelegate] Showing ATT dialog...")
            ATTrackingManager.requestTrackingAuthorization { status in
                DispatchQueue.main.async {
                    switch status {
                    case .authorized:
                        print("✅ [AppDelegate] ATT permission AUTHORIZED by user")
                    case .denied:
                        print("⚠️ [AppDelegate] ATT permission DENIED by user")
                    case .restricted:
                        print("⚠️ [AppDelegate] ATT permission RESTRICTED (parental controls?)")
                    case .notDetermined:
                        print("❌ [AppDelegate] ATT permission still NOT DETERMINED - dialog may not have shown!")
                        print("   This can happen on simulators or if there's a configuration issue.")
                    @unknown default:
                        print("⚠️ [AppDelegate] ATT permission unknown status: \(status.rawValue)")
                    }

                    // Start AppsFlyer after ATT request completes
                    AppsFlyerService.shared.start()
                    print("✅ [AppDelegate] AppsFlyer SDK started after ATT request")

                    // NOW initialize OneSignal - after ATT dialog is dismissed
                    // This ensures notification permission dialog won't conflict
                    AppDelegate.shared?.initializeOneSignalIfNeeded()

                    // Request notification permission after ATT completes
                    // Add a delay to ensure ATT dialog is fully dismissed
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        print("🔔 [AppDelegate] Requesting notification permission after ATT...")
                        PushNotificationService.shared.requestNotificationPermissionIfNeeded()
                    }
                }
            }
        }
    }

    /// Shared instance for accessing non-static methods
    private static weak var shared: AppDelegate?

    override init() {
        super.init()
        AppDelegate.shared = self

```

# Active iOS Rhythm Game Implementation

## FILE: TuneTown/Views/RhythmGameSelectionView.swift

```swift
import SwiftUI
import Supabase

struct RhythmGameSelectionView: View {
    @State private var drops: [OpenedDrop] = []
    @State private var dropPalettes: [Int: AlbumArtPalettes] = [:] // Store palettes by drop ID
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedDrop: OpenedDrop?
    @State private var showLeaderboard = false
    @State private var showGame = false
    @State private var chartData: RhythmGameService.BeatChartResponse?
    @State private var searchQuery = ""

    // Filtered drops based on search query
    private var filteredDrops: [OpenedDrop] {
        guard !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else {
            return drops
        }

        let query = searchQuery.lowercased()
        return drops.filter { drop in
            drop.trackName.lowercased().contains(query) ||
            drop.artistName.lowercased().contains(query) ||
            (drop.albumName?.lowercased().contains(query) ?? false)
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            } else if let error = errorMessage {
                VStack(spacing: 20) {
                    Text("Error loading drops")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    Button("Retry") {
                        Task {
                            await loadDrops()
                        }
                    }
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(8)
                }
            } else if drops.isEmpty {
                VStack(spacing: 20) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                    Text("No drops available")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("Open some crates to get drops you can play to earn coins!")
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            } else {
                VStack(spacing: 0) {
                    // Search Bar
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                        TextField(
                            "Search songs or artists...",
                            text: $searchQuery
                        )
                        .foregroundColor(.white)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)

                        if !searchQuery.isEmpty {
                            Button(action: {
                                searchQuery = ""
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.gray)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(12)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 16)

                    // Grid of drops
                    GeometryReader { geometry in
                        let cardWidth = (geometry.size.width - 48) / 2 // 2 columns with padding
                        let cardHeight = cardWidth * 1.6 // Maintain aspect ratio

                        if filteredDrops.isEmpty {
                            VStack(spacing: 20) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 60))
                                    .foregroundColor(.gray)
                                Text("No matches found")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                Text("Try a different search term")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            ScrollView {
                                LazyVGrid(columns: [
                                    GridItem(.flexible(), spacing: 16),
                                    GridItem(.flexible(), spacing: 16)
                                ], spacing: 16) {
                                    ForEach(filteredDrops) { drop in
                                        CardView(
                                            card: convertDropToCard(drop),
                                            cardWidth: cardWidth,
                                            cardHeight: cardHeight,
                                            onPress: {
                                                print("🎮 [RhythmGameSelectionView] Drop tapped: \(drop.trackName) (ID: \(drop.id))")
                                                selectedDrop = drop
                                                Task {
                                                    await loadChartForDrop(drop)
                                                }
                                            },
                                            isInteractive: true,
                                            // Stop card shimmer/sheen/scroll work while the
                                            // game is presented on top, so the grid doesn't
                                            // re-render every frame underneath the gameplay
                                            animationsPaused: showGame
                                        )
                                    }
                                }
                                .padding(16)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Play Rhythm Game")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task {
                await loadDrops()
            }
        }
        .overlay(
            // Leaderboard slide-in from left
            Group {
                if showLeaderboard, let drop = selectedDrop, let chart = chartData {
                    LeaderboardSlideInView(
                        drop: drop,
                        chartData: chart,
                        onClose: {
                            withAnimation {
                                showLeaderboard = false
                                selectedDrop = nil
                                chartData = nil
                            }
                        },
                        onPlay: {
                            AppDelegate.setOrientationLock(.landscape)
                            showLeaderboard = false
                            showGame = true
                        }
                    )
                    .transition(.move(edge: .leading))
                    .zIndex(1000)
                }
            }
        )
        .fullScreenCover(isPresented: $showGame) {
            if let drop = selectedDrop {
                NavigationView {
                    RhythmGameView(drop: drop, preloadedChart: chartData)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Close") {
                                    showGame = false
                                }
                                .foregroundColor(.white)
                            }
                        }
                }
            }
        }
    }

    private func loadDrops() async {
        isLoading = true
        errorMessage = nil

        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else {
                errorMessage = "User not authenticated"
                isLoading = false
                return
            }

            // Fetch drops with album_art_palettes join, just like LibraryView
            let response: [DropResponse] = try await SupabaseManager.client
                .from("user_drops")
                .select("""
                    id,
                    spotify_track_id,
                    track_name,
                    artist_name,
                    album_name,
                    image_url,
                    spotify_popularity,
                    rarity_tier,
                    craft_number,
                    source_data,
                    dropped_at,
                    user_id,
                    palette_album_spotify_id,
                    background_color,
                    border_color,
                    album_art_palettes (
                        background_color,
                        border_color
                    )
                """)
                .eq("user_id", value: user.id)
                .eq("is_opened", value: true)
                .order("dropped_at", ascending: false)
                .limit(100)
                .execute()
                .value

            // Convert response to OpenedDrop and store palettes separately
            var fetchedDrops: [OpenedDrop] = []
            var palettesMap: [Int: AlbumArtPalettes] = [:]

            for responseItem in response {
                // Prioritize direct columns, fallback to relation
                let palettes: AlbumArtPalettes?
                if let bgColor = responseItem.backgroundColor, let borderCol = responseItem.borderColor {
                    // Use direct columns if available
                    palettes = AlbumArtPalettes(
                        backgroundColor: bgColor,
                        borderColor: borderCol
                    )
                } else if let palettesArray = responseItem.albumArtPalettes, !palettesArray.isEmpty {
                    // Fallback to relation
                    palettes = palettesArray.first
                } else {
                    palettes = nil
                }

                // Store palettes in map
                if let palettes = palettes {
                    palettesMap[responseItem.id] = palettes
                }

                // Create OpenedDrop
                let drop = OpenedDrop(
                    id: responseItem.id,
                    userId: responseItem.userId,
                    spotifyTrackId: responseItem.spotifyTrackId,
                    trackName: responseItem.trackName,
                    artistName: responseItem.artistName,
                    albumName: responseItem.albumName,
                    imageUrl: responseItem.imageUrl,
                    spotifyPopularity: responseItem.spotifyPopularity,
                    rarityTier: responseItem.rarityTier,
                    craftNumber: responseItem.craftNumber,
                    sourceData: responseItem.sourceData,
                    droppedAt: responseItem.droppedAt,
                    openedAt: nil // Column doesn't exist in database
                )
                fetchedDrops.append(drop)
            }

            await MainActor.run {
                drops = fetchedDrops
                dropPalettes = palettesMap
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }

    private func loadChartForDrop(_ drop: OpenedDrop) async {
        do {
            let chart = try await RhythmGameService.shared.getBeatChart(dropId: drop.id)
            await MainActor.run {
                chartData = chart
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    showLeaderboard = true
                }
            }
        } catch {
            print("❌ [RhythmGameSelectionView] Error loading chart: \(error)")
            // Still show leaderboard even if chart load fails, using trackId from drop
            await MainActor.run {
                if let trackId = drop.spotifyTrackId {
                    // Create a minimal chart data for leaderboard
                    chartData = RhythmGameService.BeatChartResponse(
                        dropId: drop.id,
                        trackId: trackId,
                        trackTitle: drop.trackName,
                        artistName: drop.artistName,
                        albumTitle: nil,
                        imageUrl: drop.imageUrl,
                        previewUrl: nil,
                        colors: nil,
                        duration: nil,
                        beats: RhythmGameService.BeatChartResponse.Beats(
                            times: [],
                            count: 0,
                            tempo: nil,
                            version: "v1",
                            source: "unknown",
                            refreshedAt: "",
                            wasRefreshed: false,
                            isProcessing: false
                        ),
                        notes: nil,
                        retryAfterMs: nil
                    )
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        showLeaderboard = true
                    }
                }
            }
        }
    }

    // MARK: - Helper Functions

    private func convertDropToCard(_ drop: OpenedDrop) -> UserCard {
        // Use palettes from the stored map (fetched from database join)
        // Otherwise fall back to extracting from sourceData
        var albumArtPalettes: AlbumArtPalettes? = nil

        // First try to use palettes from the map (from database join)
        if let storedPalettes = dropPalettes[drop.id] {
            albumArtPalettes = storedPalettes
        } else if let sourceData = drop.sourceData,
                  let palettesAnyCodable = sourceData["album_art_palettes"],
                  let palettesDict = palettesAnyCodable.value as? [String: Any] {
            // Fallback: extract from sourceData
            albumArtPalettes = AlbumArtPalettes(
                backgroundColor: palettesDict["background_color"] as? String,
                borderColor: palettesDict["border_color"] as? String
            )
        }

        return UserCard(
            id: drop.id,
            imageUrl: drop.imageUrl ?? "",
            trackName: drop.trackName,
            artistName: drop.artistName,
            rarityTier: drop.rarityTier,
            craftNumber: drop.craftNumber ?? extractCraftNumber(from: drop.sourceData),
            paletteAlbumSpotifyId: drop.sourceData?["palette_album_spotify_id"]?.value as? String,
            albumArtPalettes: albumArtPalettes,
            droppedAt: drop.droppedAt
        )
    }

    private func extractCraftNumber(from sourceData: [String: AnyCodable]?) -> Int? {
        guard let sourceData = sourceData,
              let craftNumber = sourceData["craft_number"]?.value as? Int else {
            return nil
        }
        return craftNumber
    }
}

// MARK: - Response Models
private struct DropResponse: Codable {
    let id: Int
    let userId: String
    let spotifyTrackId: String?
    let trackName: String
    let artistName: String
    let albumName: String?
    let imageUrl: String?
    let spotifyPopularity: Int?
    let rarityTier: String
    let craftNumber: Int?
    let sourceData: [String: AnyCodable]?
    let droppedAt: String
    let paletteAlbumSpotifyId: String?
    let backgroundColor: String?
    let borderColor: String?
    let albumArtPalettes: [AlbumArtPalettes]?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case spotifyTrackId = "spotify_track_id"
        case trackName = "track_name"
        case artistName = "artist_name"
        case albumName = "album_name"
        case imageUrl = "image_url"
        case spotifyPopularity = "spotify_popularity"
        case rarityTier = "rarity_tier"
        case craftNumber = "craft_number"
        case sourceData = "source_data"
        case droppedAt = "dropped_at"
        case paletteAlbumSpotifyId = "palette_album_spotify_id"
        case backgroundColor = "background_color"
        case borderColor = "border_color"
        case albumArtPalettes = "album_art_palettes"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(Int.self, forKey: .id)
        userId = try container.decode(String.self, forKey: .userId)
        spotifyTrackId = try container.decodeIfPresent(String.self, forKey: .spotifyTrackId)
        trackName = try container.decode(String.self, forKey: .trackName)
        artistName = try container.decode(String.self, forKey: .artistName)
        albumName = try container.decodeIfPresent(String.self, forKey: .albumName)
        imageUrl = try container.decodeIfPresent(String.self, forKey: .imageUrl)
        spotifyPopularity = try container.decodeIfPresent(Int.self, forKey: .spotifyPopularity)
        rarityTier = try container.decode(String.self, forKey: .rarityTier)
        craftNumber = try container.decodeIfPresent(Int.self, forKey: .craftNumber)
        sourceData = try container.decodeIfPresent([String: AnyCodable].self, forKey: .sourceData)
        droppedAt = try container.decode(String.self, forKey: .droppedAt)
        paletteAlbumSpotifyId = try container.decodeIfPresent(String.self, forKey: .paletteAlbumSpotifyId)
        backgroundColor = try container.decodeIfPresent(String.self, forKey: .backgroundColor)
        borderColor = try container.decodeIfPresent(String.self, forKey: .borderColor)

        // Handle album_art_palettes which can be an array, a single object, or null
        if container.contains(.albumArtPalettes) {
            if let palettesArray = try? container.decode([AlbumArtPalettes].self, forKey: .albumArtPalettes) {
                // It's an array
                albumArtPalettes = palettesArray
            } else if let singlePalette = try? container.decode(AlbumArtPalettes.self, forKey: .albumArtPalettes) {
                // It's a single object - wrap it in an array
                albumArtPalettes = [singlePalette]
            } else {
                // It's null or couldn't decode
                albumArtPalettes = nil
            }
        } else {
            albumArtPalettes = nil
        }
    }
}

```

## FILE: TuneTown/Views/RhythmGameView.swift

```swift
import SwiftUI

struct RhythmGameView: View {
    let drop: OpenedDrop
    // Chart already fetched by the presenting screen (selection view), so we
    // can skip a duplicate round of Supabase queries on appear.
    let preloadedChart: RhythmGameService.BeatChartResponse?

    @StateObject private var session = MetalRhythmSession()
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var chartData: RhythmGameService.BeatChartResponse?
    @State private var countdown: Int?
    @State private var isRunning = false
    @State private var isPaused = false
    @State private var isFinished = false
    @State private var completedRun: RhythmRunSummary?
    @State private var scoreSubmitted = false
    @State private var showLeaderboard = false
    @State private var showTutorial = false
    @State private var showCalibration = false
    @State private var audioPrepared = false
    @State private var submissionErrorMessage: String?
    @State private var loadingMessage = "Loading beatmap..."
    @State private var loadingIconRaised = false
    @State private var countdownTask: Task<Void, Never>?

    @State private var showCoinReward = false
    @State private var coinsAwarded: Double = 0
    @State private var previousBalance: Double = 0
    @State private var newBalance: Double = 0

    init(drop: OpenedDrop, preloadedChart: RhythmGameService.BeatChartResponse? = nil, width: Int = 375, height: Int = 812) {
        self.drop = drop
        self.preloadedChart = preloadedChart
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isLoading {
                loadingView
            } else if let errorMessage {
                errorView(errorMessage)
            } else {
                gameView
            }
        }
        .onAppear {
            AppDelegate.setOrientationLock(.landscape)
        }
        .task {
            await loadChart()
        }
        .onDisappear {
            countdownTask?.cancel()
            countdownTask = nil
            AppDelegate.setOrientationLock(.portrait)
            GameState.shared.setPlaying(false)
            isPaused = false
            session.stop()
        }
        .overlay {
            if showTutorial {
                RhythmGameTutorialView(onDismiss: {
                    showTutorial = false
                    UserDefaults.standard.set(true, forKey: "rhythmGameTutorialDismissed")
                    maybeStartCountdown()
                })
                .transition(.scale.combined(with: .opacity))
                .zIndex(1001)
            }
        }
        .overlay {
            if showCoinReward {
                CoinRewardPopupView(
                    coinsAwarded: coinsAwarded,
                    previousBalance: previousBalance,
                    newBalance: newBalance,
                    onDismiss: {
                        showCoinReward = false
                    }
                )
                .transition(.scale.combined(with: .opacity))
                .zIndex(1000)
            }
        }
        .sheet(isPresented: $showLeaderboard) {
            if let chartData {
                NavigationView {
                    RhythmGameLeaderboardView(
                        trackId: chartData.trackId,
                        trackTitle: chartData.trackTitle,
                        artistName: chartData.artistName
                    )
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Close") {
                                showLeaderboard = false
                            }
                            .foregroundColor(.white)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showCalibration, onDismiss: {
            session.refreshCalibration()
        }) {
            RhythmCalibrationView {
                showCalibration = false
            }
            .presentationDetents([.height(360), .medium])
            .presentationDragIndicator(.visible)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 20) {
            if let iconURL = Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png") {
                AsyncImage(url: iconURL) { image in
                    image
                        .resizable()
                        .scaledToFit()
                } placeholder: {
                    Image("app-icon-transparent")
                        .resizable()
                        .scaledToFit()
                }
                .frame(width: 72, height: 72)
                .shadow(color: Color(red: 0.55, green: 0.80, blue: 1).opacity(0.35), radius: 18, y: 10)
                .scaleEffect(loadingIconRaised ? 1.06 : 0.96)
                .offset(y: loadingIconRaised ? -12 : 6)
                .animation(
                    .easeInOut(duration: 0.58).repeatForever(autoreverses: true),
                    value: loadingIconRaised
                )
            } else {
                Image("app-icon-transparent")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                    .scaleEffect(loadingIconRaised ? 1.06 : 0.96)
                    .offset(y: loadingIconRaised ? -12 : 6)
                    .animation(
                        .easeInOut(duration: 0.58).repeatForever(autoreverses: true),
                        value: loadingIconRaised
                    )
            }
            Text(loadingMessage)
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .onAppear {
            loadingIconRaised = true
        }
        .onDisappear {
            loadingIconRaised = false
        }
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 50))
                .foregroundColor(.red)
            Text(message.contains("Audio unavailable") ? "Audio unavailable" : "Error loading chart")
                .font(.headline)
                .foregroundColor(.white)
            Text(message)
                .font(.caption)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Retry") {
                Task {
                    await loadChart()
                }
            }
            .foregroundColor(.white)
            .padding()
            .background(Color.blue)
            .cornerRadius(8)
        }
    }

    private var gameView: some View {
        ZStack(alignment: .topTrailing) {
            if isRunning || countdown != nil {
                Color.black.ignoresSafeArea()
            } else {
                RhythmGameplayBackdrop(
                    imageURLString: chartData?.imageUrl ?? drop.imageUrl,
                    tintHex: chartData?.colors?.background ?? chartData?.colors?.border
                )
            }

            MetalRhythmGameView(
                session: session,
                imageURLString: chartData?.imageUrl ?? drop.imageUrl
            ) { summary in
                handleRunCompleted(summary)
            }
            .ignoresSafeArea()

            RhythmGameplayHUD(session: session)
                .opacity(isFinished ? 0 : 1)
                .allowsHitTesting(false)

            RhythmTopControls(
                session: session,
                onPause: togglePause,
                onCalibration: openCalibration
            )
                .opacity(isFinished || countdown != nil ? 0 : 1)
                .allowsHitTesting(!isFinished && countdown == nil)

            if countdown != nil {
                countdownSongInfoView
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .allowsHitTesting(false)
            }

            if !isRunning && countdown == nil {
                VStack {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 8) {
                            if let chartData {
                                Text(chartData.trackTitle ?? drop.trackName)
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(chartData.artistName ?? drop.artistName)
                                    .font(.subheadline)
                                    .foregroundColor(.gray)
                                    .lineLimit(1)
                            }

                        }

                        Spacer()

                        if chartData != nil {
                            Button {
                                showLeaderboard = true
                            } label: {
                                Image(systemName: "trophy.fill")
                                    .font(.title2)
                                    .foregroundColor(.yellow)
                                    .padding(12)
                                    .background(Color.black.opacity(0.6))
                                    .clipShape(Circle())
                            }
                        }
                    }
                    .padding()

                    Spacer()
                }
            }

            if isFinished, let completedRun {
                RhythmResultsView(
                    summary: completedRun,
                    trackTitle: chartData?.trackTitle ?? drop.trackName,
                    artistName: chartData?.artistName ?? drop.artistName,
                    onReplay: { replayGame() },
                    onShowLeaderboard: { showLeaderboard = true }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let submissionErrorMessage, isFinished {
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.yellow)
                        Text(submissionErrorMessage)
                            .font(.caption)
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Button("Retry") {
                            self.submissionErrorMessage = nil
                            Task {
                                await submitScore()
                            }
                        }
                        .font(.caption.bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white)
                        .cornerRadius(8)
                    }
                    .padding(12)
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(10)
                    .padding()
                }
            }
        }
    }

    private var countdownSongInfoView: some View {
        VStack {
            VStack(spacing: 6) {
                Text(chartData?.trackTitle ?? drop.trackName)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Text(chartData?.artistName ?? drop.artistName)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.78))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .frame(maxWidth: 360)
            .background(
                Capsule()
                    .fill(Color.black.opacity(0.58))
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
            .padding(.top, 28)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 96)
        .animation(.easeInOut(duration: 0.18), value: countdown)
    }

    private func loadChart() async {
        await MainActor.run {
            countdownTask?.cancel()
            countdownTask = nil
            countdown = nil
            isLoading = true
            errorMessage = nil
            audioPrepared = false
            isFinished = false
            isRunning = false
            isPaused = false
            scoreSubmitted = false
            completedRun = nil
            submissionErrorMessage = nil
            loadingMessage = "Loading beatmap..."
        }

        do {
            let chart: RhythmGameService.BeatChartResponse
            if let preloadedChart,
               preloadedChart.beats.isProcessing != true,
               isPlayable(preloadedChart) {
                chart = preloadedChart
            } else {
                chart = try await loadPlayableChart()
            }
            // Note mapping + chart build (sort, lane indexing) run off the
            // main thread; only the final assignment happens on MainActor.
            let notes = makeNotes(from: chart)
            try await session.loadChart(notes: notes)
            await MainActor.run {
                chartData = chart
                session.setThemeColor(hex: chart.colors?.border ?? chart.colors?.background)
            }

            let previewURLString = try await previewURLString(for: chart)
            guard let previewURL = URL(string: previewURLString) else {
                throw NSError(
                    domain: "RhythmGameView",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Audio unavailable. The preview URL is invalid."]
                )
            }
            do {
                try await session.prepareAudio(url: previewURL)
            } catch {
                let freshPreviewURLString = try await RhythmGameService.shared.fetchDeezerPreviewUrl(trackId: chart.trackId)
                guard freshPreviewURLString != previewURLString,
                      let freshPreviewURL = URL(string: freshPreviewURLString) else {
                    throw error
                }
                try await session.prepareAudio(url: freshPreviewURL)
            }

            await MainActor.run {
                audioPrepared = true
                isLoading = false
                if !UserDefaults.standard.bool(forKey: "rhythmGameTutorialDismissed") {
                    showTutorial = true
                }
                maybeStartCountdown()
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
                GameState.shared.setPlaying(false)
            }
        }
    }

    /// A chart fetched for the leaderboard may be a minimal placeholder with no
    /// notes/beats (see RhythmGameSelectionView's error fallback) - only reuse
    /// it if it can actually drive gameplay.
    private func isPlayable(_ chart: RhythmGameService.BeatChartResponse) -> Bool {
        guard let notes = chart.notes else { return false }
        return !notes.isEmpty
    }

    private func loadPlayableChart() async throws -> RhythmGameService.BeatChartResponse {
        while true {
            try Task.checkCancellation()
            let chart = try await RhythmGameService.shared.getBeatChart(dropId: drop.id)
            if isPlayable(chart), chart.beats.isProcessing != true {
                return chart
            }

            let retryAfterMs = chart.retryAfterMs ?? 5000
            let delayMs = min(max(retryAfterMs, 1000), 15000)
            await MainActor.run {
                chartData = chart
                loadingMessage = "Loading beatmap..."
            }
            try await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
        }
    }

    private func makeNotes(from chart: RhythmGameService.BeatChartResponse) -> [ChartNote] {
        if let chartNotes = chart.notes, !chartNotes.isEmpty {
            return chartNotes.map { note in
                ChartNote(
                    timeSeconds: note.time,
                    lane: note.lane,
                    type: noteType(note.type),
                    durationSeconds: note.duration,
                    swipeDirection: swipeDirection(note.dir)
                )
            }
        }

        return chart.beats.times.map { beatTime in
            ChartNote(
                timeSeconds: beatTime,
                lane: Int(beatTime * 4) % 4,
                type: .tap,
                durationSeconds: 0,
                swipeDirection: .none
            )
        }
    }

    private func noteType(_ rawValue: String) -> NoteType {
        switch rawValue.lowercased() {
        case "hold": return .hold
        case "swipe": return .swipe
        default: return .tap
        }
    }

    private func swipeDirection(_ rawValue: String?) -> SwipeDirection {
        switch rawValue?.lowercased() {
        case "up": return .up
        case "down": return .down
        case "left": return .left
        case "right": return .right
        default: return .none
        }
    }

    private func previewURLString(for chart: RhythmGameService.BeatChartResponse) async throws -> String {
        return try await RhythmGameService.shared.fetchDeezerPreviewUrl(trackId: chart.trackId)
    }

    private func maybeStartCountdown() {
        guard chartData != nil, audioPrepared else { return }
        guard UserDefaults.standard.bool(forKey: "rhythmGameTutorialDismissed") else { return }
        guard countdown == nil, !isRunning, !isFinished else { return }
        startCountdown()
    }

    private func startCountdown() {
        countdownTask?.cancel()
        countdown = 3
        session.setCountdownText("3")
        isRunning = false

        let startHostTime = session.scheduledStartHostTime(after: 3.0)
        countdownTask = Task { @MainActor in
            let ticks: [(display: Int?, label: String?)] = [
                (2, "2"),
                (1, "1"),
                (0, "GO!")
            ]

            for tick in ticks {
                do {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.3)) {
                    countdown = tick.display
                }
                session.setCountdownText(tick.label)
            }

            isRunning = true
            isPaused = false
            isFinished = false
            completedRun = nil
            scoreSubmitted = false
            submissionErrorMessage = nil
            GameState.shared.setPlaying(true)
            session.startScheduled(at: startHostTime)

            do {
                try await Task.sleep(nanoseconds: 500_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            countdown = nil
            session.setCountdownText(nil)
            countdownTask = nil
        }
    }

    private func handleRunCompleted(_ summary: RhythmRunSummary) {
        guard !isFinished else { return }
        countdownTask?.cancel()
        countdownTask = nil
        isRunning = false
        isPaused = false
        completedRun = summary
        GameState.shared.setPlaying(false)
        Task {
            try? await Task.sleep(nanoseconds: 100_000_000)
            await MainActor.run {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                    isFinished = true
                }
            }
            await submitScore()
        }
    }

    private func replayGame() {
        countdownTask?.cancel()
        countdownTask = nil
        session.restart()
        isFinished = false
        isRunning = false
        isPaused = false
        completedRun = nil
        countdown = nil
        scoreSubmitted = false
        submissionErrorMessage = nil
        showCoinReward = false
        GameState.shared.setPlaying(false)
        startCountdown()
    }

    private func togglePause() {
        guard isRunning, !isFinished else { return }
        if isPaused {
            session.resume()
            GameState.shared.setPlaying(true)
            isPaused = false
        } else {
            session.pause()
            GameState.shared.setPlaying(false)
            isPaused = true
        }
    }

    private func openCalibration() {
        if isRunning, !isPaused, !isFinished {
            togglePause()
        }
        showCalibration = true
    }

    private func submitScore() async {
        guard !scoreSubmitted else { return }
        guard let summary = completedRun else { return }

        scoreSubmitted = true
        let replayEvents = summary.events.sorted { lhs, rhs in
            if abs(lhs.noteTimeSeconds - rhs.noteTimeSeconds) > 0.0005 {
                return lhs.noteTimeSeconds < rhs.noteTimeSeconds
            }
            return lhs.lane < rhs.lane
        }.map { event -> RhythmGameService.ReplayEvent in
            RhythmGameService.ReplayEvent(
                noteTime: event.noteTimeSeconds,
                inputTime: event.inputTimeSeconds,
                judgement: replayJudgement(event.type),
                lane: event.lane
            )
        }

        var payload: [String: AnyCodable] = [
            "drop_id": AnyCodable(drop.id),
            "perfect": AnyCodable(summary.perfect),
            "great": AnyCodable(summary.great),
            "good": AnyCodable(summary.good),
            "miss": AnyCodable(summary.miss),
            "max_combo": AnyCodable(summary.maxCombo),
            "accuracy": AnyCodable(Double(summary.accuracy) / 100.0)
        ]

        if let durationMs = summary.durationMs {
            payload["duration_ms"] = AnyCodable(durationMs)
        }
        if !replayEvents.isEmpty {
            payload["replay_data"] = AnyCodable(replayEvents.map { event in
                [
                    "note_time": AnyCodable(event.noteTime),
                    "input_time": AnyCodable(event.inputTime),
                    "judgement": AnyCodable(event.judgement),
                    "lane": AnyCodable(event.lane)
                ]
            })
        }

        do {
            let (keyId, assertion, signedBodyData) = try await signPayloadWithAttestationRecovery(payload)
            let response = try await RhythmGameService.shared.submitRun(
                dropId: drop.id,
                perfect: summary.perfect,
                great: summary.great,
                good: summary.good,
                miss: summary.miss,
                maxCombo: summary.maxCombo,
                accuracy: summary.accuracy,
                durationMs: summary.durationMs,
                replayData: replayEvents,
                attestationKeyId: keyId,
                attestationAssertion: assertion,
                signedBodyData: signedBodyData
            )

            if let balance = response.newBalance {
                await MainActor.run {
                    submissionErrorMessage = nil
                    coinsAwarded = response.coinsAwarded
                    newBalance = balance
                    previousBalance = balance - response.coinsAwarded
                    showCoinReward = true
                }
            }
        } catch {
            await MainActor.run {
                scoreSubmitted = false
                submissionErrorMessage = error.localizedDescription
            }
        }
    }

    private func replayJudgement(_ type: JudgementType) -> String {
        switch type {
        case .perfect: return "perfect"
        case .great: return "great"
        case .good, .okay: return "good"
        case .miss: return "miss"
        }
    }

    private func signPayloadWithAttestationRecovery(_ payload: [String: AnyCodable]) async throws -> (keyId: String, assertion: String, signedBodyData: Data) {
        do {
            return try await AttestationService.shared.signRequest(body: payload)
        } catch {
            let nsError = error as NSError
            guard nsError.domain == "AttestationService", nsError.code == 410 else {
                throw error
            }

            let authSession = try await SupabaseManager.client.auth.session
            try await AttestationService.shared.registerDevice(userId: authSession.user.id.uuidString)
            return try await AttestationService.shared.signRequest(body: payload)
        }
    }
}

private struct RhythmGameplayHUD: View {
    @ObservedObject var session: MetalRhythmSession

    private var snapshot: RhythmSessionSnapshot {
        session.hudSnapshot
    }

    private var hpValue: Int {
        max(0, min(1000, 1000 - snapshot.miss * 125))
    }

    private var hpProgress: CGFloat {
        CGFloat(hpValue) / 1000
    }

    private var gradeProgress: CGFloat {
        CGFloat(max(0, min(100, snapshot.accuracy))) / 100
    }

    private var timingText: String? {
        guard let delta = snapshot.latestDeltaSeconds,
              snapshot.latestJudgement != .miss,
              abs(delta) > 0.012 else {
            return nil
        }
        return delta < 0 ? "FAST" : "LATE"
    }

    private var timingColor: Color {
        guard let delta = snapshot.latestDeltaSeconds else {
            return .white
        }
        return delta < 0 ? Color(red: 0.36, green: 0.78, blue: 1) : Color(red: 1, green: 0.58, blue: 0.24)
    }

    var body: some View {
        GeometryReader { geometry in
            let topInset = max(geometry.safeAreaInsets.top, 8)

            ZStack {
                VStack {
                    HStack(alignment: .top, spacing: 14) {
                        scorePanel
                            .allowsHitTesting(false)
                        Spacer(minLength: 8)
                        hpPanel
                            .padding(.trailing, 41)
                    }
                    .padding(.top, topInset + 8)
                    .padding(.horizontal, 18)

                    Spacer()
                }

                if let countdownText = snapshot.countdownText {
                    Text(countdownText)
                        .font(.system(size: countdownText == "GO!" ? 58 : 72, weight: .black, design: .rounded))
                        .foregroundColor(countdownText == "GO!" ? Color(red: 0.30, green: 1, blue: 0.45) : .white)
                        .monospacedDigit()
                        .shadow(color: .black.opacity(0.55), radius: 16, y: 8)
                        .transition(.scale.combined(with: .opacity))
                        .id(countdownText)
                        .allowsHitTesting(false)
                }

                VStack {
                    Spacer()
                        .frame(height: topInset + max(86, geometry.size.height * 0.13))
                    HStack {
                        Spacer()
                        comboPanel
                            .padding(.trailing, 22)
                            .allowsHitTesting(false)
                    }
                    Spacer()
                }

                VStack {
                    Spacer()
                    judgementPanel
                        .allowsHitTesting(false)
                    Spacer()
                        .frame(height: max(185, geometry.size.height * 0.28))
                }
            }
        }
        .animation(.spring(response: 0.24, dampingFraction: 0.72), value: snapshot.countdownText)
        .animation(.spring(response: 0.18, dampingFraction: 0.62), value: snapshot.combo)
        .animation(.spring(response: 0.20, dampingFraction: 0.65), value: snapshot.judgementID)
    }

    private var scorePanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: 10) {
                Text("SCORE")
                    .font(.system(size: 10, weight: .black, design: .rounded))
                    .foregroundColor(.white.opacity(0.78))
                HStack(spacing: 13) {
                    ForEach(["C", "B", "A", "S", "SS"], id: \.self) { grade in
                        Text(grade)
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.62))
                    }
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.22))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.25, green: 0.78, blue: 1),
                                    Color(red: 0.44, green: 1, blue: 0.58),
                                    Color(red: 1, green: 0.78, blue: 0.28)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(9, proxy.size.width * gradeProgress))
                    HStack(spacing: 0) {
                        ForEach(0..<5, id: \.self) { index in
                            Rectangle()
                                .fill(index == 0 ? Color.clear : Color.black.opacity(0.36))
                                .frame(width: index == 0 ? 0 : 1)
                            Spacer(minLength: 0)
                        }
                    }
                    .clipShape(Capsule())
                }
            }
            .frame(width: 205, height: 10)
            .overlay(Capsule().stroke(Color.white.opacity(0.55), lineWidth: 1))

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(String(format: "%08d", snapshot.score))
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.55), radius: 8, y: 4)
                Text(String(format: "%.1f%%", snapshot.accuracy))
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(Color(red: 1, green: 0.86, blue: 0.32))
                    .monospacedDigit()
            }
        }
    }

    private var hpPanel: some View {
        HStack(alignment: .top, spacing: 9) {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(red: 0.45, green: 1, blue: 0.77))
                    Text("HP")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundColor(.white.opacity(0.76))
                    Text("\(hpValue)")
                        .font(.system(size: 10, weight: .black, design: .monospaced))
                        .foregroundColor(Color(red: 0.49, green: 1, blue: 0.72))
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.20))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.36, green: 1, blue: 0.62),
                                        Color(red: 0.24, green: 0.85, blue: 1)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(7, proxy.size.width * hpProgress))
                    }
                }
                .frame(width: 118, height: 10)
                .overlay(Capsule().stroke(Color.white.opacity(0.50), lineWidth: 1))
            }
            .allowsHitTesting(false)
        }
    }

    private var comboPanel: some View {
        VStack(spacing: 0) {
            if snapshot.combo > 0 {
                Text("\(snapshot.combo)")
                    .font(.system(size: 62, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .monospacedDigit()
                    .minimumScaleFactor(0.72)
                    .shadow(color: Color(red: 0.35, green: 0.82, blue: 1).opacity(0.70), radius: 10)
                    .shadow(color: .black.opacity(0.55), radius: 16, y: 8)
                    .transition(.scale.combined(with: .opacity))
                Text("COMBO")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(.white.opacity(0.88))
                    .shadow(color: .black.opacity(0.55), radius: 8, y: 4)
            }
        }
        .frame(width: 118)
    }

    private var judgementPanel: some View {
        let judgement = snapshot.latestJudgement ?? .perfect
        let hasJudgement = snapshot.latestJudgement != nil
        let visibleTimingText = timingText ?? "FAST"

        return VStack(spacing: 4) {
            Text(judgementText(judgement))
                .font(.system(size: 30, weight: .black, design: .rounded))
                .foregroundColor(judgementColor(judgement))
                .shadow(color: judgementColor(judgement).opacity(0.52), radius: 10)
                .shadow(color: .black.opacity(0.55), radius: 12, y: 6)
                .scaleEffect(hasJudgement ? 1 : 0.98)
                .opacity(hasJudgement ? 1 : 0)
                .id(hasJudgement ? snapshot.judgementID : -1)

            Text(visibleTimingText)
                .font(.system(size: 11, weight: .black, design: .rounded))
                .foregroundColor(timingColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.48))
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(timingColor.opacity(0.82), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                .shadow(color: timingColor.opacity(0.55), radius: 7)
                .scaleEffect(timingText == nil ? 0.98 : 1)
                .opacity(timingText == nil ? 0 : 1)
        }
        .frame(height: 62)
    }

    private func judgementText(_ judgement: JudgementType) -> String {
        switch judgement {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .good, .okay: return "GOOD"
        case .miss: return "MISS"
        }
    }

    private func judgementColor(_ judgement: JudgementType) -> Color {
        switch judgement {
        case .perfect: return Color(red: 1, green: 0.82, blue: 0.28)
        case .great: return Color(red: 0.43, green: 1, blue: 0.60)
        case .good, .okay: return Color(red: 0.48, green: 0.76, blue: 1)
        case .miss: return Color.white.opacity(0.48)
        }
    }
}

private struct RhythmTopControls: View {
    @ObservedObject var session: MetalRhythmSession
    let onPause: () -> Void
    let onCalibration: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            RhythmIconControlButton(systemName: "slider.horizontal.3", action: onCalibration)
            RhythmPauseButton(session: session, onPause: onPause)
        }
        .padding(.top, 22)
        .padding(.trailing, 18)
    }
}

private struct RhythmPauseButton: View {
    @ObservedObject var session: MetalRhythmSession
    let onPause: () -> Void

    private var iconName: String {
        session.hudSnapshot.state == .paused ? "play.fill" : "pause.fill"
    }

    var body: some View {
        RhythmIconControlButton(systemName: iconName, action: onPause)
    }
}

private struct RhythmIconControlButton: View {
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .black))
                .foregroundColor(.black.opacity(0.70))
                .frame(width: 32, height: 32)
                .background(Color.white.opacity(0.90))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.32), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(systemName == "pause.fill" ? "Pause" : systemName == "play.fill" ? "Resume" : "Calibration"))
    }
}

private struct RhythmCalibrationView: View {
    @AppStorage("rhythm.inputOffsetSeconds") private var inputOffsetSeconds = 0.0
    @AppStorage("rhythm.visualOffsetSeconds") private var visualOffsetSeconds = 0.0
    @AppStorage("rhythm.compensateSystemOutputLatency") private var compensateSystemOutputLatency = true

    let onDone: () -> Void

    private var inputOffsetMs: Binding<Double> {
        Binding(
            get: { inputOffsetSeconds * 1000 },
            set: { inputOffsetSeconds = $0 / 1000 }
        )
    }

    private var visualOffsetMs: Binding<Double> {
        Binding(
            get: { visualOffsetSeconds * 1000 },
            set: { visualOffsetSeconds = $0 / 1000 }
        )
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 18) {
                calibrationSlider(
                    title: "Input",
                    value: inputOffsetMs,
                    range: -120...120
                )

                calibrationSlider(
                    title: "Visual",
                    value: visualOffsetMs,
                    range: -120...120
                )

                Toggle(isOn: $compensateSystemOutputLatency) {
                    Text("System Latency")
                        .font(.subheadline.weight(.semibold))
                }
                .toggleStyle(.switch)
                .padding(.horizontal, 2)

                Spacer(minLength: 0)

                HStack(spacing: 12) {
                    Button {
                        inputOffsetSeconds = 0
                        visualOffsetSeconds = 0
                        compensateSystemOutputLatency = true
                    } label: {
                        Label("Reset", systemImage: "arrow.counterclockwise")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.white.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button(action: onDone) {
                        Text("Done")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color.white)
                            .foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .background(Color(red: 0.06, green: 0.06, blue: 0.09))
            .foregroundColor(.white)
            .navigationTitle("Calibration")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }

    private func calibrationSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(value.wrappedValue.rounded())) ms")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.72))
            }

            Slider(value: value, in: range, step: 1)
                .tint(Color(red: 0.36, green: 0.78, blue: 1))
        }
    }
}

private struct RhythmGameplayBackdrop: View {
    let imageURLString: String?
    let tintHex: String?

    private var imageURL: URL? {
        guard let imageURLString else { return nil }
        return URL(string: imageURLString)
    }

    private var tint: Color {
        Color.rhythmHex(tintHex) ?? Color(red: 0.18, green: 0.28, blue: 0.48)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [
                        tint.opacity(0.44),
                        Color(red: 0.03, green: 0.03, blue: 0.06)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if let imageURL {
                    AsyncImage(url: imageURL) { phase in
                        switch phase {
                        case .success(let image):
                            coverArtBackground(image, in: proxy.size)
                        default:
                            LinearGradient(
                                colors: [
                                    tint.opacity(0.55),
                                    Color(red: 0.04, green: 0.04, blue: 0.08)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                    }
                }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.08),
                        Color.black.opacity(0.18),
                        Color.black.opacity(0.44)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [
                        Color.clear,
                        Color.black.opacity(0.44)
                    ],
                    center: .center,
                    startRadius: min(proxy.size.width, proxy.size.height) * 0.18,
                    endRadius: max(proxy.size.width, proxy.size.height) * 0.74
                )

                Rectangle()
                    .fill(tint.opacity(0.04))
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private func coverArtBackground(_ image: Image, in size: CGSize) -> some View {
        let shortestSide = min(size.width, size.height)
        let coverSize = min(max(shortestSide * 0.82, 260), 520)

        ZStack {
            image
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
                .blur(radius: 7)
                .saturation(1.72)
                .contrast(1.18)
                .opacity(1)

            image
                .resizable()
                .scaledToFill()
                .frame(width: coverSize, height: coverSize)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: Color.black.opacity(0.42), radius: 34, y: 18)
                .saturation(1.36)
                .contrast(1.08)
                .opacity(0.68)
        }
    }
}

private extension Color {
    static func rhythmHex(_ hex: String?) -> Color? {
        guard var cleaned = hex?.trimmingCharacters(in: .whitespacesAndNewlines), !cleaned.isEmpty else {
            return nil
        }
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            return nil
        }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

// MARK: - Sekai-style results screen

struct RhythmResultsView: View {
    let summary: RhythmRunSummary
    let trackTitle: String
    let artistName: String
    let onReplay: () -> Void
    let onShowLeaderboard: () -> Void

    @State private var appeared = false

    private var score: Int {
        summary.score
    }

    private var isFullCombo: Bool {
        summary.miss == 0 && (summary.perfect + summary.great + summary.good) > 0
    }

    private var rank: String {
        switch summary.accuracy {
        case 95...: return "S"
        case 90..<95: return "A"
        case 80..<90: return "B"
        case 70..<80: return "C"
        default: return "D"
        }
    }

    private var rankGradient: LinearGradient {
        let colors: [Color]
        switch rank {
        case "S": colors = [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 1, green: 0.55, blue: 0.75), Color(red: 0.55, green: 0.80, blue: 1)]
        case "A": colors = [Color(red: 1, green: 0.45, blue: 0.65), Color(red: 1, green: 0.70, blue: 0.45)]
        case "B": colors = [Color(red: 0.45, green: 0.80, blue: 1), Color(red: 0.55, green: 0.95, blue: 0.80)]
        case "C": colors = [Color(red: 0.65, green: 0.75, blue: 0.95), Color(red: 0.50, green: 0.55, blue: 0.85)]
        default: colors = [Color(white: 0.65), Color(white: 0.45)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        GeometryReader { geometry in
            let isLandscape = geometry.size.width > geometry.size.height
            let isCompactLandscape = isLandscape && geometry.size.height < 500
            let cardMaxWidth = isCompactLandscape ? min(geometry.size.width - 48, 690) : min(geometry.size.width - 48, 430)
            let verticalPadding: CGFloat = isCompactLandscape ? 16 : 28
            let horizontalPadding: CGFloat = isCompactLandscape ? 20 : 24

            ZStack {
                Color.black.opacity(0.72).ignoresSafeArea()

                Group {
                    if isCompactLandscape {
                        compactLandscapeContent
                    } else {
                        stackedContent
                    }
                }
                .padding(.vertical, verticalPadding)
                .padding(.horizontal, horizontalPadding)
                .frame(maxWidth: cardMaxWidth)
                .frame(maxHeight: max(260, geometry.size.height - 24))
                .background(
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Color(red: 0.07, green: 0.07, blue: 0.12).opacity(0.96))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24)
                                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                        )
                )
                .padding(.horizontal, 24)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.65).delay(0.1)) {
                appeared = true
            }
        }
    }

    private var stackedContent: some View {
        VStack(spacing: 18) {
            header
            rankBadge(size: 120, fontSize: 72, ringWidth: 5)
            fullComboBadge
            statsRow(spacing: 28)
            judgementList(rowWidth: 220, verticalPadding: 12, horizontalPadding: 20)
            actionButtons(buttonWidth: 132, verticalPadding: 13)
        }
    }

    private var compactLandscapeContent: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(spacing: 8) {
                header
                rankBadge(size: 92, fontSize: 56, ringWidth: 4)
                fullComboBadge
            }
            .frame(width: 190)

            VStack(spacing: 12) {
                statsRow(spacing: 18)
                judgementList(rowWidth: 245, verticalPadding: 8, horizontalPadding: 16)
                actionButtons(buttonWidth: 118, verticalPadding: 10)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("RESULT")
                .font(.caption.weight(.heavy))
                .tracking(6)
                .foregroundColor(.white.opacity(0.55))
            Text(trackTitle)
                .font(.headline)
                .foregroundColor(.white)
                .lineLimit(1)
            Text(artistName)
                .font(.caption)
                .foregroundColor(.white.opacity(0.6))
                .lineLimit(1)
        }
    }

    private func rankBadge(size: CGFloat, fontSize: CGFloat, ringWidth: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(rankGradient, lineWidth: ringWidth)
                .frame(width: size, height: size)
                .opacity(0.55)
            Text(rank)
                .font(.system(size: fontSize, weight: .black, design: .rounded))
                .foregroundStyle(rankGradient)
                .shadow(color: .white.opacity(0.25), radius: 12)
        }
        .scaleEffect(appeared ? 1 : 1.6)
        .opacity(appeared ? 1 : 0)
    }

    @ViewBuilder
    private var fullComboBadge: some View {
        if isFullCombo {
            Text("FULL COMBO")
                .font(.subheadline.weight(.black))
                .tracking(3)
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 1, green: 0.5, blue: 0.7), Color(red: 0.5, green: 0.8, blue: 1)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
                .background(
                    Capsule().stroke(
                        LinearGradient(
                            colors: [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 0.5, green: 0.8, blue: 1)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        lineWidth: 1.5
                    )
                )
        }
    }

    private func statsRow(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            statColumn(label: "SCORE", value: "\(score)")
            statColumn(label: "ACCURACY", value: String(format: "%.2f%%", summary.accuracy))
            statColumn(label: "MAX COMBO", value: "\(summary.maxCombo)")
        }
    }

    private func judgementList(rowWidth: CGFloat, verticalPadding: CGFloat, horizontalPadding: CGFloat) -> some View {
        VStack(spacing: 8) {
            judgementRow(label: "PERFECT", count: summary.perfect, color: Color(red: 1, green: 0.85, blue: 0.35), width: rowWidth)
            judgementRow(label: "GREAT", count: summary.great, color: Color(red: 0.4, green: 1, blue: 0.6), width: rowWidth)
            judgementRow(label: "GOOD", count: summary.good, color: Color(red: 0.45, green: 0.75, blue: 1), width: rowWidth)
            judgementRow(label: "MISS", count: summary.miss, color: Color(white: 0.6), width: rowWidth)
        }
        .padding(.vertical, verticalPadding)
        .padding(.horizontal, horizontalPadding)
        .background(Color.white.opacity(0.06))
        .cornerRadius(14)
    }

    private func actionButtons(buttonWidth: CGFloat, verticalPadding: CGFloat) -> some View {
        HStack(spacing: 14) {
            Button(action: onReplay) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                    Text("Replay")
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
                .font(.headline)
                .foregroundColor(.white)
                .frame(width: buttonWidth)
                .padding(.vertical, verticalPadding)
                .background(
                    LinearGradient(
                        colors: [Color(red: 0.55, green: 0.40, blue: 0.95), Color(red: 0.35, green: 0.55, blue: 0.95)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
            }

            Button(action: onShowLeaderboard) {
                HStack(spacing: 8) {
                    Image(systemName: "trophy.fill")
                    Text("Ranking")
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .font(.headline)
                .foregroundColor(.white)
                .frame(width: buttonWidth)
                .padding(.vertical, verticalPadding)
                .background(Color.white.opacity(0.12))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
            }
        }
    }

    private func statColumn(label: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .tracking(1.5)
                .foregroundColor(.white.opacity(0.5))
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundColor(.white)
        }
    }

    private func judgementRow(label: String, count: Int, color: Color, width: CGFloat = 220) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13, weight: .heavy))
                .tracking(2)
                .foregroundColor(color)
            Spacer()
            Text("\(count)")
                .font(.system(.body, design: .rounded).weight(.bold))
                .foregroundColor(.white)
        }
        .frame(width: width)
    }
}

```

## FILE: TuneTown/Native/MetalRhythmGameView.swift

```swift
import AVFoundation
import Metal
import MetalKit
import os
import QuartzCore
import SwiftUI
import UIKit

struct RhythmSessionSnapshot: Equatable {
    let score: Int
    let combo: Int
    let maxCombo: Int
    let accuracy: Float
    let perfect: Int
    let great: Int
    let good: Int
    let miss: Int
    let state: RhythmSessionState
    let countdownText: String?
    let latestJudgement: JudgementType?
    let latestDeltaSeconds: Double?
    let judgementID: Int
}

private extension RhythmSessionSnapshot {
    func requiresImmediateHUDPublish(comparedTo previous: RhythmSessionSnapshot) -> Bool {
        state != previous.state ||
        countdownText != previous.countdownText ||
        combo != previous.combo ||
        latestJudgement != previous.latestJudgement ||
        latestDeltaSeconds != previous.latestDeltaSeconds ||
        judgementID != previous.judgementID
    }
}

enum RhythmSessionState: Equatable {
    case idle
    case prepared
    case countdown
    case running
    case paused
    case finished
    case failed(String)
}

struct RhythmRunSummary {
    let score: Int
    let perfect: Int
    let great: Int
    let good: Int
    let miss: Int
    let maxCombo: Int
    let accuracy: Float
    let durationMs: Int?
    let events: [JudgementEvent]
}

private struct RhythmChart {
    let notes: [ChartNote]
    let endTimes: [Double]
    let lanes: [[Int]]
    let durationSeconds: Double

    init(notes rawNotes: [ChartNote]) throws {
        let invalidLane = rawNotes.first { !(0...3).contains($0.lane) }
        if let invalidLane {
            throw NSError(
                domain: "RhythmChart",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Beat chart contains invalid lane \(invalidLane.lane)."]
            )
        }

        var sorted = rawNotes.sorted {
            if abs($0.timeSeconds - $1.timeSeconds) > 0.0005 {
                return $0.timeSeconds < $1.timeSeconds
            }
            return $0.lane < $1.lane
        }

        for index in sorted.indices {
            if sorted[index].type == .swipe {
                sorted[index] = ChartNote(
                    timeSeconds: sorted[index].timeSeconds,
                    lane: sorted[index].lane,
                    type: .tap,
                    durationSeconds: 0,
                    swipeDirection: .none
                )
            } else if sorted[index].type == .hold && sorted[index].durationSeconds <= 0.01 {
                sorted[index] = ChartNote(
                    timeSeconds: sorted[index].timeSeconds,
                    lane: sorted[index].lane,
                    type: .tap,
                    durationSeconds: 0,
                    swipeDirection: sorted[index].swipeDirection
                )
            }
        }

        var laneIndexes = Array(repeating: [Int](), count: 4)
        for (index, note) in sorted.enumerated() {
            laneIndexes[note.lane].append(index)
        }

        let computedEndTimes = sorted.map { $0.timeSeconds + max(0, $0.durationSeconds) }

        self.notes = sorted
        self.endTimes = computedEndTimes
        self.lanes = laneIndexes
        self.durationSeconds = computedEndTimes.max() ?? 0
    }
}

private enum RhythmRules {
    static let perfectWindow = 0.050
    static let greatWindow = 0.100
    static let goodWindow = 0.150
    static let missWindow = 0.200
    static let travelTime = 2.2
    static let countdownPreviewSeconds = 3.5
    static let comboBonusDivisor = 25.0
    static let hudPublishInterval = 0.10

    static func judgement(delta: Double) -> JudgementType {
        let absDelta = abs(delta)
        if absDelta <= perfectWindow { return .perfect }
        if absDelta <= greatWindow { return .great }
        if absDelta <= goodWindow { return .good }
        return .miss
    }

    static func points(_ judgement: JudgementType) -> Int {
        switch judgement {
        case .perfect: return 300
        case .great: return 200
        case .good, .okay: return 100
        case .miss: return 0
        }
    }

    static func score(_ judgement: JudgementType, comboBeforeHit: Int) -> Int {
        let basePoints = points(judgement)
        guard basePoints > 0 else { return 0 }
        return Int(Double(basePoints) * (1 + Double(comboBeforeHit) / comboBonusDivisor))
    }

    static func accuracy(_ judgement: JudgementType) -> Float {
        switch judgement {
        case .perfect: return 1
        case .great: return 0.8
        case .good, .okay: return 0.5
        case .miss: return 0
        }
    }
}

#if DEBUG
private enum RhythmDebugLogging {
    static let framePrintsEnabled = ProcessInfo.processInfo.environment["RHYTHM_FRAME_PRINTS"] == "1"
}
#endif

enum RhythmHostClock {
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    static func now() -> UInt64 {
        mach_absolute_time()
    }

    static func seconds(from: UInt64, to: UInt64) -> Double {
        guard to >= from else {
            return -seconds(from: to, to: from)
        }
        let nanos = Double(to - from) * Double(timebase.numer) / Double(timebase.denom)
        return nanos / 1_000_000_000
    }

    static func ticks(forSeconds seconds: Double) -> UInt64 {
        let nanos = max(0, seconds) * 1_000_000_000
        return UInt64(nanos * Double(timebase.denom) / Double(timebase.numer))
    }
}

struct RhythmLatencyCalibration {
    private static let inputOffsetKey = "rhythm.inputOffsetSeconds"
    private static let visualOffsetKey = "rhythm.visualOffsetSeconds"
    private static let compensateSystemLatencyKey = "rhythm.compensateSystemOutputLatency"

    var inputOffsetSeconds: Double
    var visualOffsetSeconds: Double
    var compensatesSystemOutputLatency: Bool

    static var current: RhythmLatencyCalibration {
        let defaults = UserDefaults.standard
        let compensatesSystemLatency: Bool
        if defaults.object(forKey: compensateSystemLatencyKey) == nil {
            compensatesSystemLatency = true
        } else {
            compensatesSystemLatency = defaults.bool(forKey: compensateSystemLatencyKey)
        }
        return RhythmLatencyCalibration(
            inputOffsetSeconds: defaults.double(forKey: inputOffsetKey),
            visualOffsetSeconds: defaults.double(forKey: visualOffsetKey),
            compensatesSystemOutputLatency: compensatesSystemLatency
        )
    }
}

struct RhythmAudioClock {
    private var scheduledStartHostTime: UInt64?
    private var lastRenderHostTime: UInt64?
    private var lastRawSongTimeAtRender = 0.0
    private var lastRawSongTime = 0.0
    private var lastCorrectedSongTime = 0.0
    private var pauseStartedHostTime: UInt64?
    private var accumulatedPauseSeconds = 0.0
    private var calibration = RhythmLatencyCalibration.current
    private var systemOutputLatencySeconds = 0.0

    init(
        scheduledStartHostTime: UInt64? = nil,
        lastRenderHostTime: UInt64? = nil,
        lastRawSongTimeAtRender: Double = 0,
        lastRawSongTime: Double = 0,
        lastCorrectedSongTime: Double = 0,
        calibration: RhythmLatencyCalibration = .current,
        systemOutputLatencySeconds: Double = 0
    ) {
        self.scheduledStartHostTime = scheduledStartHostTime
        self.lastRenderHostTime = lastRenderHostTime
        self.lastRawSongTimeAtRender = lastRawSongTimeAtRender
        self.lastRawSongTime = lastRawSongTime
        self.lastCorrectedSongTime = lastCorrectedSongTime
        self.calibration = calibration
        self.systemOutputLatencySeconds = systemOutputLatencySeconds
    }

    mutating func refreshCalibration() {
        calibration = RhythmLatencyCalibration.current
        systemOutputLatencySeconds = calibration.compensatesSystemOutputLatency ? Self.currentSystemOutputLatencySeconds() : 0
    }

    mutating func start(at hostTime: UInt64) {
        scheduledStartHostTime = hostTime
        lastRenderHostTime = nil
        lastRawSongTimeAtRender = 0
        lastRawSongTime = 0
        lastCorrectedSongTime = 0
        pauseStartedHostTime = nil
        accumulatedPauseSeconds = 0
        refreshCalibration()
    }

    mutating func pause(at hostTime: UInt64) {
        guard pauseStartedHostTime == nil else { return }
        pauseStartedHostTime = hostTime
    }

    mutating func resume(at hostTime: UInt64) {
        guard let pauseStartedHostTime else { return }
        accumulatedPauseSeconds += RhythmHostClock.seconds(from: pauseStartedHostTime, to: hostTime)
        self.pauseStartedHostTime = nil
    }

    mutating func stop() {
        scheduledStartHostTime = nil
        lastRenderHostTime = nil
        lastRawSongTimeAtRender = 0
        lastRawSongTime = 0
        lastCorrectedSongTime = 0
        pauseStartedHostTime = nil
        accumulatedPauseSeconds = 0
    }

    mutating func resetForReplay() {
        lastRenderHostTime = nil
        lastRawSongTimeAtRender = 0
        lastRawSongTime = 0
        lastCorrectedSongTime = 0
        pauseStartedHostTime = nil
        accumulatedPauseSeconds = 0
        refreshCalibration()
    }

    mutating func songTime(playerTime: AVAudioTime, renderHostTime: UInt64?, nowHostTime: UInt64) -> Double {
        let rawSongTimeAtRender = Double(playerTime.sampleTime) / playerTime.sampleRate
        guard rawSongTimeAtRender.isFinite else {
            return lastCorrectedSongTime
        }

        let rawSongTimeNow: Double
        if let renderHostTime {
            let elapsedSinceRender = max(0, RhythmHostClock.seconds(from: renderHostTime, to: nowHostTime))
            rawSongTimeNow = rawSongTimeAtRender + elapsedSinceRender
            lastRawSongTimeAtRender = max(0, rawSongTimeAtRender)
            lastRenderHostTime = renderHostTime
        } else {
            rawSongTimeNow = rawSongTimeAtRender
            lastRawSongTimeAtRender = max(0, rawSongTimeAtRender)
        }

        lastRawSongTime = max(lastRawSongTime, max(0, rawSongTimeNow))
        lastCorrectedSongTime = correctedGameplaySongTime(rawSongTime: lastRawSongTime)
        return lastCorrectedSongTime
    }

    mutating func fallbackSongTime(hostTime: UInt64) -> Double {
        guard let scheduledStartHostTime else {
            return lastCorrectedSongTime
        }
        let activeElapsed = activeElapsedSeconds(from: scheduledStartHostTime, to: hostTime)
        lastRawSongTime = max(lastRawSongTime, activeElapsed)
        lastRawSongTimeAtRender = lastRawSongTime
        lastCorrectedSongTime = correctedGameplaySongTime(rawSongTime: activeElapsed)
        return lastCorrectedSongTime
    }

    func songTime(forInputHostTime hostTime: UInt64, fallbackSongTime: Double) -> Double {
        if let lastRenderHostTime {
            let deltaFromRender = RhythmHostClock.seconds(from: lastRenderHostTime, to: hostTime)
            let rawAtInput = max(0, lastRawSongTimeAtRender + deltaFromRender)
            return correctedInputSongTime(rawSongTime: rawAtInput)
        }

        guard let scheduledStartHostTime else {
            return fallbackSongTime
        }

        let rawAtInput = activeElapsedSeconds(from: scheduledStartHostTime, to: hostTime)
        return correctedInputSongTime(rawSongTime: rawAtInput)
    }

    func visualSongTime(forGameplaySongTime gameplaySongTime: Double) -> Double {
        max(0, gameplaySongTime - calibration.inputOffsetSeconds + calibration.visualOffsetSeconds)
    }

    private func activeElapsedSeconds(from start: UInt64, to hostTime: UInt64) -> Double {
        guard hostTime > start else { return 0 }
        var elapsed = RhythmHostClock.seconds(from: start, to: hostTime) - accumulatedPauseSeconds
        if let pauseStartedHostTime, hostTime > pauseStartedHostTime {
            elapsed -= RhythmHostClock.seconds(from: pauseStartedHostTime, to: hostTime)
        }
        return max(0, elapsed)
    }

    private func correctedGameplaySongTime(rawSongTime: Double) -> Double {
        guard rawSongTime.isFinite else { return lastCorrectedSongTime }
        return max(0, rawSongTime - systemOutputLatencySeconds + calibration.inputOffsetSeconds)
    }

    private func correctedInputSongTime(rawSongTime: Double) -> Double {
        guard rawSongTime.isFinite else { return lastCorrectedSongTime }
        return max(0, rawSongTime - systemOutputLatencySeconds + calibration.inputOffsetSeconds)
    }

    private static func currentSystemOutputLatencySeconds() -> Double {
        let session = AVAudioSession.sharedInstance()
        return max(0, session.outputLatency + session.ioBufferDuration)
    }
}

struct RhythmInputRingBuffer {
    private var storage: [RhythmInputEvent?]
    private var readIndex = 0
    private var writeIndex = 0
    private(set) var count = 0

    init(capacity: Int) {
        storage = Array(repeating: nil, count: max(1, capacity))
    }

    mutating func push(_ event: RhythmInputEvent) -> Bool {
        guard count < storage.count else { return false }
        storage[writeIndex] = event
        writeIndex = (writeIndex + 1) % storage.count
        count += 1
        return true
    }

    mutating func removeOldestMoveEvent() -> Bool {
        guard count > 0 else { return false }
        for offset in 0..<count {
            let index = (readIndex + offset) % storage.count
            guard storage[index]?.phase == .move else { continue }
            var shiftIndex = index
            while shiftIndex != readIndex {
                let previousIndex = (shiftIndex - 1 + storage.count) % storage.count
                storage[shiftIndex] = storage[previousIndex]
                shiftIndex = previousIndex
            }
            storage[readIndex] = nil
            readIndex = (readIndex + 1) % storage.count
            count -= 1
            return true
        }
        return false
    }

    mutating func growCapacity() {
        let nextCapacity = max(storage.count + 1, storage.count * 2)
        var nextStorage = Array<RhythmInputEvent?>(repeating: nil, count: nextCapacity)
        for offset in 0..<count {
            nextStorage[offset] = storage[(readIndex + offset) % storage.count]
        }
        storage = nextStorage
        readIndex = 0
        writeIndex = count
    }

    mutating func pop() -> RhythmInputEvent? {
        guard count > 0 else { return nil }
        let event = storage[readIndex]
        storage[readIndex] = nil
        readIndex = (readIndex + 1) % storage.count
        count -= 1
        return event
    }

    mutating func removeAll() {
        while pop() != nil {}
    }
}

private struct RhythmNoteState {
    var hit = false
    var missed = false
    var holdingPointerId: Int?
    var holdStarted = false
    var holdStartAccuracy: Float = 0
}

enum RhythmInputPhase {
    case down
    case move
    case up
}

struct RhythmInputEvent {
    let phase: RhythmInputPhase
    let pointerId: Int
    let x: Float
    let y: Float
    let hostTime: UInt64
}

#if DEBUG
private struct RhythmSessionPerfStats {
    private var intervalStart = CACurrentMediaTime()
    private var lastFrameTime = CACurrentMediaTime()
    private var frameCount = 0
    private var slowFrameCount = 0
    private var hudPublishCount = 0
    private var inputCount = 0
    private var pendingInputHighWater = 0
    private var totalFrameMs = 0.0
    private var maxFrameMs = 0.0
    private var totalInputProcessLatencyMs = 0.0
    private var maxInputProcessLatencyMs = 0.0
    private var totalInputAudioLatencyMs = 0.0
    private var maxInputAudioLatencyMs = 0.0

    mutating func recordHUDPublish() {
        hudPublishCount += 1
    }

    mutating func recordInputLatency(processLatency: Double, audioLatency: Double) {
        inputCount += 1
        let processMs = max(0, processLatency * 1000)
        let audioMs = abs(audioLatency * 1000)
        totalInputProcessLatencyMs += processMs
        maxInputProcessLatencyMs = max(maxInputProcessLatencyMs, processMs)
        totalInputAudioLatencyMs += audioMs
        maxInputAudioLatencyMs = max(maxInputAudioLatencyMs, audioMs)
    }

    mutating func recordFrame(audioTime: Double, hostTime: UInt64, pendingInputCount: Int) {
        let now = CACurrentMediaTime()
        let frameMs = (now - lastFrameTime) * 1000
        lastFrameTime = now
        frameCount += 1
        totalFrameMs += frameMs
        maxFrameMs = max(maxFrameMs, frameMs)
        pendingInputHighWater = max(pendingInputHighWater, pendingInputCount)

        let targetMs = 1000.0 / Double(max(1, UIScreen.main.maximumFramesPerSecond))
        if frameMs > targetMs * 1.5 {
            slowFrameCount += 1
        }

        guard now - intervalStart >= 2 else { return }
        let seconds = now - intervalStart
        let averageFrameMs = totalFrameMs / Double(max(1, frameCount))
        let hudPerSecond = Double(hudPublishCount) / seconds
        let inputAverageProcessMs = totalInputProcessLatencyMs / Double(max(1, inputCount))
        let inputAverageAudioMs = totalInputAudioLatencyMs / Double(max(1, inputCount))

        print(String(
            format: "[RhythmPerf] fps %.1f avg %.2fms max %.2fms slow %d hud/s %.1f input avg %.2fms max %.2fms audioDelta avg %.2fms max %.2fms pending %d t %.2f",
            Double(frameCount) / seconds,
            averageFrameMs,
            maxFrameMs,
            slowFrameCount,
            hudPerSecond,
            inputAverageProcessMs,
            maxInputProcessLatencyMs,
            inputAverageAudioMs,
            maxInputAudioLatencyMs,
            pendingInputHighWater,
            audioTime
        ))

        intervalStart = now
        frameCount = 0
        slowFrameCount = 0
        hudPublishCount = 0
        inputCount = 0
        pendingInputHighWater = 0
        totalFrameMs = 0
        maxFrameMs = 0
        totalInputProcessLatencyMs = 0
        maxInputProcessLatencyMs = 0
        totalInputAudioLatencyMs = 0
        maxInputAudioLatencyMs = 0
    }
}
#endif

final class MetalRhythmSession: ObservableObject {
    @Published private(set) var hudSnapshot = RhythmSessionSnapshot(
        score: 0,
        combo: 0,
        maxCombo: 0,
        accuracy: 0,
        perfect: 0,
        great: 0,
        good: 0,
        miss: 0,
        state: .idle,
        countdownText: nil,
        latestJudgement: nil,
        latestDeltaSeconds: nil,
        judgementID: 0
    )

    private var chart: RhythmChart?
    private var noteStates: [RhythmNoteState] = []
    private var laneCursors = Array(repeating: 0, count: 4)
    private var visibleCursors = Array(repeating: 0, count: 4)
    private var activeTouches: [Int: (lane: Int, noteIndex: Int?)] = [:]
    private var lanePresses = Array(repeating: 0.0, count: 4)
    private var effects: [RhythmEffect] = []
    private var inputEvents = RhythmInputRingBuffer(capacity: 192)
    private var droppedInputCount = 0
    private var coalescedMoveInputCount = 0
    private var replayEvents: [JudgementEvent] = []
    private var completedRun: RhythmRunSummary?
    private var countdownText: String?
    private var latestJudgement: JudgementType?
    private var latestDeltaSeconds: Double?
    private var judgementID = 0
    private var shouldPrewarmHitEffects = false

    private var state: RhythmSessionState = .idle
    private var score = 0
    private var combo = 0
    private var maxCombo = 0
    private var perfect = 0
    private var great = 0
    private var good = 0
    private var miss = 0
    private var accuracyAccumulator: Float = 0
    private var judgedCount = 0
    private var runStartHostTime: UInt64?
    private var themeTint = SIMD3<Float>(0.45, 0.55, 1)
    private var lastHUDSnapshotPublishHostTime: UInt64 = 0

    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private var audioFile: AVAudioFile?
    private var preparedAudioURL: URL?
    private var countdownPreviewStartHostTime: UInt64?
    private var audioDurationSeconds: Double?
    private var audioPrepared = false
    private var lastAudioTime = 0.0
    private var audioClock = RhythmAudioClock()
    private var audioRouteChangeObserver: NSObjectProtocol?
#if DEBUG
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "RhythmSession")
    private var perfStats = RhythmSessionPerfStats()
#endif

    init() {
        audioEngine.attach(playerNode)
        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: nil)
        audioRouteChangeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.audioClock.refreshCalibration()
        }
    }

    deinit {
        if let audioRouteChangeObserver {
            NotificationCenter.default.removeObserver(audioRouteChangeObserver)
        }
    }

    func loadChart(notes: [ChartNote]) async throws {
        // Sorting and lane indexing are O(n log n) over the whole chart; build
        // off the main thread, then publish to session state on the main
        // thread (where the MTKView draw loop reads it).
        let chart = try await Task.detached(priority: .userInitiated) {
            try RhythmChart(notes: notes)
        }.value
        await MainActor.run {
            self.apply(chart: chart)
        }
    }

    private func apply(chart: RhythmChart) {
        self.chart = chart
        noteStates = Array(repeating: RhythmNoteState(), count: chart.notes.count)
        laneCursors = Array(repeating: 0, count: 4)
        visibleCursors = Array(repeating: 0, count: 4)
        activeTouches.removeAll(keepingCapacity: true)
        activeTouches.reserveCapacity(8)
        effects.removeAll(keepingCapacity: true)
        effects.reserveCapacity(32)
        inputEvents.removeAll()
        replayEvents.removeAll(keepingCapacity: true)
        replayEvents.reserveCapacity(chart.notes.count)
        completedRun = nil
        countdownText = nil
        latestJudgement = nil
        latestDeltaSeconds = nil
        shouldPrewarmHitEffects = false
        countdownPreviewStartHostTime = nil
        resetScore()
        state = .prepared
        updateHUDSnapshot()
    }

    func prepareAudio(url: URL) async throws {
        do {
            var localURL = try await cachedAudioURL(for: url)
            var file: AVAudioFile
            do {
                file = try AVAudioFile(forReading: localURL)
            } catch {
                if !url.isFileURL {
                    try? FileManager.default.removeItem(at: localURL)
                    localURL = try await cachedAudioURL(for: url)
                    file = try AVAudioFile(forReading: localURL)
                } else {
                    throw error
                }
            }
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(0.005)
            try AVAudioSession.sharedInstance().setActive(true)
            if !audioEngine.isRunning {
                try audioEngine.start()
            }

            let preparedURL = localURL
            let preparedFile = file
            await MainActor.run {
                self.preparedAudioURL = preparedURL
                self.audioFile = preparedFile
                self.audioDurationSeconds = Double(preparedFile.length) / preparedFile.fileFormat.sampleRate
                self.audioPrepared = true
                self.updateHUDSnapshot()
            }
        } catch {
            await MainActor.run {
                self.state = .failed("Audio unavailable. Check your connection and try again.")
                self.updateHUDSnapshot()
            }
            throw NSError(
                domain: "RhythmAudio",
                code: (error as NSError).code,
                userInfo: [
                    NSLocalizedDescriptionKey: "Audio unavailable. Check your connection and try again.",
                    NSUnderlyingErrorKey: error
                ]
            )
        }
    }

    func scheduledStartHostTime(after seconds: Double) -> UInt64 {
        RhythmHostClock.now() + RhythmHostClock.ticks(forSeconds: seconds)
    }

    func startScheduled(at startHostTime: UInt64? = nil) {
        guard audioPrepared, let audioFile else {
            state = .failed("Audio unavailable. Check your connection and try again.")
            updateHUDSnapshot()
            return
        }

        resetForRun()
        state = .running
        countdownText = nil
        latestJudgement = nil
        latestDeltaSeconds = nil
        shouldPrewarmHitEffects = false
        countdownPreviewStartHostTime = nil
        let startHostTime = max(startHostTime ?? scheduledStartHostTime(after: 0.05), RhythmHostClock.now() + RhythmHostClock.ticks(forSeconds: 0.02))
        runStartHostTime = startHostTime
        audioClock.start(at: startHostTime)
        lastAudioTime = 0

        playerNode.stop()
        let startTime = AVAudioTime(hostTime: startHostTime)
        playerNode.scheduleFile(audioFile, at: startTime, completionHandler: nil)
        playerNode.play(at: startTime)
        updateHUDSnapshot()
    }

    func pause() {
        guard case .running = state else { return }
        audioClock.pause(at: RhythmHostClock.now())
        playerNode.pause()
        state = .paused
        updateHUDSnapshot()
    }

    func resume() {
        guard case .paused = state else { return }
        audioClock.resume(at: RhythmHostClock.now())
        playerNode.play()
        state = .running
        updateHUDSnapshot()
    }

    func stop() {
        playerNode.stop()
        countdownText = nil
        inputEvents.removeAll()
        state = .idle
        latestJudgement = nil
        latestDeltaSeconds = nil
        shouldPrewarmHitEffects = false
        countdownPreviewStartHostTime = nil
        audioClock.stop()
        updateHUDSnapshot()
    }

    func restart() {
        playerNode.stop()
        audioClock.resetForReplay()
        resetForRun()
        state = audioPrepared ? .prepared : .idle
        updateHUDSnapshot()
    }

    func setCountdownText(_ text: String?) {
        if text != nil && countdownText == nil {
            countdownPreviewStartHostTime = RhythmHostClock.now()
            shouldPrewarmHitEffects = true
        } else if text == nil {
            countdownPreviewStartHostTime = nil
        }
        countdownText = text
        updateHUDSnapshot()
    }

    /// Applies a per-track theme color (hex string like "#aabbcc") used to
    /// tint the highway, background gradient, and HUD accents.
    func setThemeColor(hex: String?) {
        guard let hex else { return }
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return }
        var tint = SIMD3<Float>(
            Float((value >> 16) & 0xFF) / 255,
            Float((value >> 8) & 0xFF) / 255,
            Float(value & 0xFF) / 255
        )
        // Very dark album colors wash out against the dark stage; lift them.
        let brightness = max(tint.x, max(tint.y, tint.z))
        if brightness < 0.35 {
            let boost = brightness < 0.01 ? 1 : 0.35 / brightness
            tint = brightness < 0.01 ? SIMD3(0.45, 0.55, 1) : SIMD3(min(1, tint.x * boost), min(1, tint.y * boost), min(1, tint.z * boost))
        }
        themeTint = tint
    }

    func refreshCalibration() {
        audioClock.refreshCalibration()
    }

    fileprivate func queueInput(_ event: RhythmInputEvent) {
        guard case .running = state else { return }
        if inputEvents.push(event) { return }

        if inputEvents.removeOldestMoveEvent(), inputEvents.push(event) {
            coalescedMoveInputCount += 1
            return
        }

        if event.phase != .move {
            inputEvents.growCapacity()
            _ = inputEvents.push(event)
            return
        }

        droppedInputCount += 1
#if DEBUG
        if RhythmDebugLogging.framePrintsEnabled, droppedInputCount == 1 || droppedInputCount.isMultiple(of: 32) {
            print("[RhythmInput] dropped move input after overflow dropped=\(droppedInputCount)")
        }
#endif
    }

    private func handleTouchDown(pointerId: Int, x: Float, y: Float, audioTime: Double) {
        guard case .running = state, let chart else { return }
        let lane = lane(for: x)
        lanePresses[lane] = 1
        let noteIndex = candidateNote(in: lane, at: audioTime)
        activeTouches[pointerId] = (lane, noteIndex)

        guard let noteIndex else { return }
        let note = chart.notes[noteIndex]
        let delta = audioTime - note.timeSeconds
        let judgement = RhythmRules.judgement(delta: delta)
        if judgement == .miss {
            noteStates[noteIndex].missed = true
            let judgementTime = note.type == .hold ? chart.endTimes[noteIndex] : note.timeSeconds
            enqueue(.miss, lane: lane, noteTime: judgementTime, inputTime: audioTime, delta: audioTime - judgementTime, coverage: 0, isHoldNote: note.type == .hold)
            advanceLaneCursor(lane)
            return
        }

        if note.type == .hold {
            noteStates[noteIndex].holdStarted = true
            noteStates[noteIndex].holdingPointerId = pointerId
            noteStates[noteIndex].holdStartAccuracy = RhythmRules.accuracy(judgement)
            return
        }

        noteStates[noteIndex].hit = true
        enqueue(judgement, lane: lane, noteTime: note.timeSeconds, inputTime: audioTime, delta: delta, coverage: 1)
        advanceLaneCursor(lane)
    }

    private func handleTouchMove(pointerId: Int, x: Float, y: Float) {
        guard activeTouches[pointerId] != nil else { return }
        let lane = lane(for: x)
        lanePresses[lane] = max(lanePresses[lane], 0.75)
    }

    private func handleTouchUp(pointerId: Int, x: Float, y: Float, audioTime: Double) {
        guard let touch = activeTouches.removeValue(forKey: pointerId) else { return }
        lanePresses[touch.lane] = 0.35
        guard let noteIndex = touch.noteIndex, let chart, chart.notes[noteIndex].type == .hold else { return }

        completeHold(noteIndex: noteIndex, audioTime: audioTime)
    }

    func pollCompletedRun() -> RhythmRunSummary? {
        let summary = completedRun
        completedRun = nil
        return summary
    }

    func snapshot() -> RhythmSessionSnapshot {
        RhythmSessionSnapshot(
            score: score,
            combo: combo,
            maxCombo: maxCombo,
            accuracy: currentAccuracy,
            perfect: perfect,
            great: great,
            good: good,
            miss: miss,
            state: state,
            countdownText: countdownText,
            latestJudgement: latestJudgement,
            latestDeltaSeconds: latestDeltaSeconds,
            judgementID: judgementID
        )
    }

    fileprivate func advanceFrame(into model: RhythmRenderModel) {
#if DEBUG
        let signpostState = signposter.beginInterval("AdvanceFrame")
        defer { signposter.endInterval("AdvanceFrame", signpostState) }
#endif
        let audioTime = currentSongTime()
        let renderTime = visualSongTime(audioTime: audioTime)
        if case .running = state {
            drainInputEvents(audioTime: audioTime)
            update(audioTime: audioTime)
        }

        for index in lanePresses.indices {
            lanePresses[index] = max(0, lanePresses[index] - 0.08)
        }
        effects.removeAll { audioTime - $0.startTime > $0.duration }
        if effects.isEmpty, latestJudgement != nil {
            latestJudgement = nil
            latestDeltaSeconds = nil
        }

        writeRenderModel(into: model, audioTime: renderTime)
        updateHUDSnapshot()
#if DEBUG
        perfStats.recordFrame(audioTime: audioTime, hostTime: RhythmHostClock.now(), pendingInputCount: inputEvents.count)
#endif
    }

    private func drainInputEvents(audioTime: Double) {
        guard inputEvents.count > 0 else { return }
        let frameHostTime = RhythmHostClock.now()
        while let event = inputEvents.pop() {
            let eventAudioTime = songTime(forInputHostTime: event.hostTime, fallbackAudioTime: audioTime)
#if DEBUG
            perfStats.recordInputLatency(
                processLatency: RhythmHostClock.seconds(from: event.hostTime, to: frameHostTime),
                audioLatency: audioTime - eventAudioTime
            )
#endif
            switch event.phase {
            case .down:
                handleTouchDown(pointerId: event.pointerId, x: event.x, y: event.y, audioTime: eventAudioTime)
            case .move:
                handleTouchMove(pointerId: event.pointerId, x: event.x, y: event.y)
            case .up:
                handleTouchUp(pointerId: event.pointerId, x: event.x, y: event.y, audioTime: eventAudioTime)
            }
        }
    }

    private func writeRenderModel(into model: RhythmRenderModel, audioTime: Double) {
        model.reset(
            audioTime: audioTime,
            score: score,
            combo: combo,
            accuracy: currentAccuracy,
            state: state,
            countdownText: countdownText,
            latestJudgement: latestJudgement,
            latestDeltaSeconds: latestDeltaSeconds
        )

        model.themeTint = themeTint
        model.shouldPrewarmHitEffects = shouldPrewarmHitEffects
        shouldPrewarmHitEffects = false
        if let chart {
            model.songDuration = max(chart.durationSeconds, audioDurationSeconds ?? chart.durationSeconds)
        } else {
            model.songDuration = audioDurationSeconds ?? 0
        }

        for lane in 0..<4 {
            model.lanePresses[lane] = Float(lanePresses[lane])
        }

        if let chart {
            let minTime = audioTime - 0.35
            let maxTime = audioTime + RhythmRules.travelTime
            for lane in 0..<4 {
                let laneIndexes = chart.lanes[lane]
                while visibleCursors[lane] < laneIndexes.count {
                    let index = laneIndexes[visibleCursors[lane]]
                    let endTime = chart.endTimes[index]
                    if endTime >= minTime { break }
                    visibleCursors[lane] += 1
                }

                var cursor = visibleCursors[lane]
                while cursor < laneIndexes.count {
                    let index = laneIndexes[cursor]
                    let note = chart.notes[index]
                    if note.timeSeconds > maxTime { break }

                    let endTime = chart.endTimes[index]
                    let noteState = noteStates[index]
                    let activeHitHold = note.type == .hold && noteState.holdStarted && !noteState.hit && !noteState.missed && audioTime <= endTime
                    if !noteState.missed && (!noteState.hit || activeHitHold) {
                        model.notes.append(
                            RhythmRenderNote(
                                lane: note.lane,
                                timeSeconds: note.timeSeconds,
                                durationSeconds: max(0, note.durationSeconds),
                                type: note.type,
                                swipeDirection: note.swipeDirection,
                                activeHitHold: activeHitHold
                            )
                        )
                    }
                    cursor += 1
                }
            }
        }

        for effect in effects {
            model.effects.append(effect)
        }
    }

    private func update(audioTime: Double) {
        guard let chart else { return }
        lastAudioTime = audioTime
        for lane in 0..<4 {
            while laneCursors[lane] < chart.lanes[lane].count {
                let noteIndex = chart.lanes[lane][laneCursors[lane]]
                let note = chart.notes[noteIndex]
                if noteStates[noteIndex].hit || noteStates[noteIndex].missed {
                    laneCursors[lane] += 1
                    continue
                }

                if note.type == .hold {
                    if noteStates[noteIndex].holdStarted {
                        let releaseTarget = chart.endTimes[noteIndex]
                        if let pointerId = noteStates[noteIndex].holdingPointerId,
                           activeTouches[pointerId] != nil,
                           audioTime >= releaseTarget {
                            completeHold(noteIndex: noteIndex, audioTime: audioTime)
                            continue
                        }
                        if audioTime > releaseTarget + RhythmRules.missWindow {
                            noteStates[noteIndex].holdStarted = false
                            noteStates[noteIndex].holdingPointerId = nil
                            noteStates[noteIndex].missed = true
                            enqueue(.miss, lane: lane, noteTime: releaseTarget, inputTime: audioTime, delta: audioTime - releaseTarget, coverage: 0, isHoldNote: true)
                            laneCursors[lane] += 1
                            continue
                        }
                    } else if audioTime > note.timeSeconds + RhythmRules.missWindow {
                        noteStates[noteIndex].missed = true
                        let noteTime = chart.endTimes[noteIndex]
                        enqueue(.miss, lane: lane, noteTime: noteTime, inputTime: audioTime, delta: audioTime - noteTime, coverage: 0, isHoldNote: true)
                        laneCursors[lane] += 1
                        continue
                    }
                    break
                }

                if audioTime > note.timeSeconds + RhythmRules.missWindow {
                    noteStates[noteIndex].missed = true
                    enqueue(.miss, lane: lane, noteTime: note.timeSeconds, inputTime: audioTime, delta: audioTime - note.timeSeconds, coverage: 0)
                    laneCursors[lane] += 1
                    continue
                }
                break
            }
        }

        let chartEnd = max(chart.durationSeconds, audioDurationSeconds ?? chart.durationSeconds)
        if audioTime > chartEnd + RhythmRules.missWindow {
            finishRun()
        }
    }

    private func finishRun() {
        guard case .running = state else { return }
        state = .finished
        playerNode.stop()
        let durationMs: Int?
        if let runStartHostTime {
            durationMs = Int(RhythmHostClock.seconds(from: runStartHostTime, to: RhythmHostClock.now()) * 1000)
        } else {
            durationMs = nil
        }
        completedRun = RhythmRunSummary(
            score: score,
            perfect: perfect,
            great: great,
            good: good,
            miss: miss,
            maxCombo: maxCombo,
            accuracy: currentAccuracy,
            durationMs: durationMs,
            events: replayEvents
        )
        updateHUDSnapshot()
    }

    private func candidateNote(in lane: Int, at audioTime: Double) -> Int? {
        guard let chart else { return nil }
        var best: (index: Int, delta: Double)?
        let laneNotes = chart.lanes[lane]
        var cursor = laneCursors[lane]
        while cursor < laneNotes.count {
            let index = laneNotes[cursor]
            let note = chart.notes[index]
            if noteStates[index].hit || noteStates[index].missed || noteStates[index].holdStarted {
                cursor += 1
                continue
            }
            let delta = audioTime - note.timeSeconds
            if delta < -RhythmRules.missWindow { break }
            if abs(delta) <= RhythmRules.missWindow {
                if best == nil || abs(delta) < abs(best!.delta) {
                    best = (index, delta)
                }
            }
            cursor += 1
        }
        return best?.index
    }

    private func completeHold(noteIndex: Int, audioTime: Double) {
        guard let chart, chart.notes.indices.contains(noteIndex) else { return }
        guard noteStates[noteIndex].holdStarted, !noteStates[noteIndex].hit, !noteStates[noteIndex].missed else { return }

        let note = chart.notes[noteIndex]
        let releaseTarget = chart.endTimes[noteIndex]
        let delta = audioTime - releaseTarget
        let judgement = RhythmRules.judgement(delta: delta)
        let startAccuracy = noteStates[noteIndex].holdStartAccuracy
        let pointerId = noteStates[noteIndex].holdingPointerId

        noteStates[noteIndex].holdStarted = false
        noteStates[noteIndex].holdingPointerId = nil

        if judgement == .miss {
            noteStates[noteIndex].missed = true
            enqueue(.miss, lane: note.lane, noteTime: releaseTarget, inputTime: audioTime, delta: delta, coverage: 0, isHoldNote: true)
        } else {
            noteStates[noteIndex].hit = true
            let finalAccuracy = min(startAccuracy, RhythmRules.accuracy(judgement))
            enqueue(judgement, lane: note.lane, noteTime: releaseTarget, inputTime: audioTime, delta: delta, coverage: finalAccuracy, isHoldNote: true)
        }

        if let pointerId, var touch = activeTouches[pointerId], touch.noteIndex == noteIndex {
            touch.noteIndex = nil
            activeTouches[pointerId] = touch
        }
        advanceLaneCursor(note.lane)
    }

    private func advanceLaneCursor(_ lane: Int) {
        guard let chart else { return }
        while laneCursors[lane] < chart.lanes[lane].count {
            let index = chart.lanes[lane][laneCursors[lane]]
            if noteStates[index].hit || noteStates[index].missed {
                laneCursors[lane] += 1
            } else {
                break
            }
        }
    }

    private func enqueue(_ judgement: JudgementType, lane: Int, noteTime: Double, inputTime: Double, delta: Double, coverage: Float, isHoldNote: Bool = false) {
        let comboBeforeHit = combo
        switch judgement {
        case .perfect:
            perfect += 1
            combo += 1
        case .great:
            great += 1
            combo += 1
        case .good, .okay:
            good += 1
            combo += 1
        case .miss:
            miss += 1
            combo = 0
        }
        maxCombo = max(maxCombo, combo)
        score += RhythmRules.score(judgement, comboBeforeHit: comboBeforeHit)
        judgedCount += 1
        accuracyAccumulator += RhythmRules.accuracy(judgement)

        let event = JudgementEvent(
            type: judgement,
            lane: lane,
            noteTimeSeconds: noteTime,
            inputTimeSeconds: inputTime,
            deltaSeconds: delta,
            coverage: coverage,
            detectedDirection: .none
        )
        replayEvents.append(event)
        effects.append(RhythmEffect(type: judgement, lane: lane, startTime: inputTime, duration: 0.65, isHoldNote: isHoldNote))
        latestJudgement = judgement
        latestDeltaSeconds = delta
        judgementID += 1
        updateHUDSnapshot()
    }

    private var currentAccuracy: Float {
        judgedCount == 0 ? 0 : (accuracyAccumulator / Float(judgedCount)) * 100
    }

    private func resetScore() {
        score = 0
        combo = 0
        maxCombo = 0
        perfect = 0
        great = 0
        good = 0
        miss = 0
        accuracyAccumulator = 0
        judgedCount = 0
    }

    private func resetForRun() {
        guard let chart else { return }
        noteStates = Array(repeating: RhythmNoteState(), count: chart.notes.count)
        laneCursors = Array(repeating: 0, count: 4)
        visibleCursors = Array(repeating: 0, count: 4)
        activeTouches.removeAll(keepingCapacity: true)
        activeTouches.reserveCapacity(8)
        lanePresses = Array(repeating: 0, count: 4)
        effects.removeAll(keepingCapacity: true)
        effects.reserveCapacity(32)
        inputEvents.removeAll()
        replayEvents.removeAll(keepingCapacity: true)
        replayEvents.reserveCapacity(chart.notes.count)
        completedRun = nil
        countdownText = nil
        latestJudgement = nil
        latestDeltaSeconds = nil
        shouldPrewarmHitEffects = false
        countdownPreviewStartHostTime = nil
        resetScore()
        updateHUDSnapshot()
    }

    private func updateHUDSnapshot(force: Bool = false) {
        let snapshot = self.snapshot()
        guard snapshot != hudSnapshot else { return }
        if !force, case .running = state, !snapshot.requiresImmediateHUDPublish(comparedTo: hudSnapshot) {
            let now = RhythmHostClock.now()
            if lastHUDSnapshotPublishHostTime != 0,
               RhythmHostClock.seconds(from: lastHUDSnapshotPublishHostTime, to: now) < RhythmRules.hudPublishInterval {
                return
            }
        }
        lastHUDSnapshotPublishHostTime = RhythmHostClock.now()
#if DEBUG
        perfStats.recordHUDPublish()
#endif
        if Thread.isMainThread {
            hudSnapshot = snapshot
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.hudSnapshot != snapshot else { return }
                self.hudSnapshot = snapshot
            }
        }
    }

    private func lane(for x: Float) -> Int {
        min(3, max(0, Int(x * 4)))
    }

    private func currentSongTime() -> Double {
        let now = RhythmHostClock.now()
        guard let nodeTime = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            if case .running = state {
                lastAudioTime = audioClock.fallbackSongTime(hostTime: now)
                return lastAudioTime
            }
            return lastAudioTime
        }
        let audioTime = audioClock.songTime(playerTime: playerTime, renderHostTime: nodeTime.hostTime, nowHostTime: now)
        if audioTime.isFinite {
            lastAudioTime = max(0, audioTime)
        }
        return lastAudioTime
    }

    private func songTime(forInputHostTime hostTime: UInt64, fallbackAudioTime: Double) -> Double {
        audioClock.songTime(forInputHostTime: hostTime, fallbackSongTime: fallbackAudioTime)
    }

    private func visualSongTime(audioTime: Double) -> Double {
        guard countdownText != nil, let countdownPreviewStartHostTime else {
            return audioClock.visualSongTime(forGameplaySongTime: audioTime)
        }
        let elapsed = RhythmHostClock.seconds(from: countdownPreviewStartHostTime, to: RhythmHostClock.now())
        return min(0, elapsed - RhythmRules.countdownPreviewSeconds)
    }

    private func cachedAudioURL(for remoteURL: URL) async throws -> URL {
        if remoteURL.isFileURL { return remoteURL }
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let fileName = "rhythm-preview-\(abs(remoteURL.absoluteString.hashValue)).mp3"
        let destination = caches.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: destination.path) {
            return destination
        }
        let (downloaded, response) = try await URLSession.shared.download(from: remoteURL)
        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            throw NSError(
                domain: "RhythmAudio",
                code: httpResponse.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Audio unavailable. Preview download returned HTTP \(httpResponse.statusCode)."]
            )
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: downloaded, to: destination)
        let attributes = try FileManager.default.attributesOfItem(atPath: destination.path)
        let fileSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
        if fileSize == 0 {
            try? FileManager.default.removeItem(at: destination)
            throw NSError(
                domain: "RhythmAudio",
                code: 0,
                userInfo: [NSLocalizedDescriptionKey: "Audio unavailable. Preview download was empty."]
            )
        }
        return destination
    }

}

private struct RhythmEffect {
    let type: JudgementType
    let lane: Int
    let startTime: Double
    let duration: Double
    let isHoldNote: Bool
}

private struct RhythmRenderNote {
    let lane: Int
    let timeSeconds: Double
    let durationSeconds: Double
    let type: NoteType
    let swipeDirection: SwipeDirection
    let activeHitHold: Bool
}

private final class RhythmRenderModel {
    var audioTime = 0.0
    var score = 0
    var combo = 0
    var accuracy: Float = 0
    var state: RhythmSessionState = .idle
    var countdownText: String?
    var latestJudgement: JudgementType?
    var latestDeltaSeconds: Double?
    var lanePresses = Array(repeating: Float(0), count: 4)
    var notes: [RhythmRenderNote] = []
    var effects: [RhythmEffect] = []
    var themeTint = SIMD3<Float>(0.45, 0.55, 1)
    var songDuration = 0.0
    var shouldPrewarmHitEffects = false

    init() {
        notes.reserveCapacity(128)
        effects.reserveCapacity(32)
    }

    func reset(
        audioTime: Double,
        score: Int,
        combo: Int,
        accuracy: Float,
        state: RhythmSessionState,
        countdownText: String?,
        latestJudgement: JudgementType?,
        latestDeltaSeconds: Double?
    ) {
        self.audioTime = audioTime
        self.score = score
        self.combo = combo
        self.accuracy = accuracy
        self.state = state
        self.countdownText = countdownText
        self.latestJudgement = latestJudgement
        self.latestDeltaSeconds = latestDeltaSeconds
        notes.removeAll(keepingCapacity: true)
        effects.removeAll(keepingCapacity: true)
        shouldPrewarmHitEffects = false
    }
}

struct MetalRhythmGameView: UIViewRepresentable {
    let session: MetalRhythmSession
    let imageURLString: String?
    var onRunCompleted: (RhythmRunSummary) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session, imageURLString: imageURLString, onRunCompleted: onRunCompleted)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = RhythmMTKView()
        view.device = MTLCreateSystemDefaultDevice()
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        view.backgroundColor = .black
        view.isOpaque = true
        view.layer.isOpaque = true
        let quality = RhythmQuality.initial(device: view.device, maximumFPS: UIScreen.main.maximumFramesPerSecond)
        view.preferredFramesPerSecond = max(1, quality.targetFPS)
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.framebufferOnly = true
        view.isMultipleTouchEnabled = true
        view.session = session
        view.delegate = context.coordinator
        context.coordinator.imageURLString = imageURLString
        context.coordinator.configure(view: view)
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.onRunCompleted = onRunCompleted
        context.coordinator.imageURLString = imageURLString
        context.coordinator.recoverRendererIfNeeded(view: uiView)
        context.coordinator.updateBackdropIfNeeded()
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        private enum RendererBuildState {
            case idle
            case building(UInt64)
            case ready

            var traceName: String {
                switch self {
                case .idle:
                    return "idle"
                case .building(let buildID):
                    return "building:\(buildID)"
                case .ready:
                    return "ready"
                }
            }
        }

        private let session: MetalRhythmSession
        private var renderer: RhythmMetalRenderer?
        private var rendererBuildState = RendererBuildState.idle
        private var rendererBuildID: UInt64 = 0
        private let renderModel = RhythmRenderModel()
        var imageURLString: String?
        var onRunCompleted: (RhythmRunSummary) -> Void

        init(session: MetalRhythmSession, imageURLString: String?, onRunCompleted: @escaping (RhythmRunSummary) -> Void) {
            self.session = session
            self.imageURLString = imageURLString
            self.onRunCompleted = onRunCompleted
        }

        func configure(view: MTKView) {
            guard let device = view.device else { return }
            let pixelFormat = view.colorPixelFormat
            let maximumFPS = UIScreen.main.maximumFramesPerSecond
#if DEBUG
            RhythmLifecycleTelemetry.shared.configureCalled(buildID: rendererBuildID, state: rendererBuildState.traceName)
#endif
            switch rendererBuildState {
            case .ready:
#if DEBUG
                RhythmLifecycleTelemetry.shared.configureSkipped(buildID: rendererBuildID, reason: "ready")
#endif
                return
            case .building(let buildID):
#if DEBUG
                RhythmLifecycleTelemetry.shared.configureSkipped(buildID: buildID, reason: "building")
#endif
                return
            case .idle:
                break
            }

            rendererBuildID += 1
            let buildID = rendererBuildID
            rendererBuildState = .building(buildID)
#if DEBUG
            RhythmLifecycleTelemetry.shared.buildStarted(buildID: buildID, pixelFormat: pixelFormat, maximumFPS: maximumFPS)
#endif
            // Shader compilation + pipeline creation can take 100ms+ on older
            // devices; build the renderer off the main thread so presenting
            // the game doesn't hang the UI. draw(in:) no-ops until it's ready
            // (the view just shows its clear color, behind the loading state).
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let buildStart = CACurrentMediaTime()
                let renderer = RhythmMetalRenderer(device: device, colorPixelFormat: pixelFormat)
                let durationMs = (CACurrentMediaTime() - buildStart) * 1000
#if DEBUG
                RhythmLifecycleTelemetry.shared.buildFinished(buildID: buildID, durationMs: durationMs, success: renderer != nil)
#endif
                DispatchQueue.main.async {
                    guard let self else { return }
                    guard case .building(let currentBuildID) = self.rendererBuildState,
                          currentBuildID == buildID else {
#if DEBUG
                        RhythmLifecycleTelemetry.shared.buildDiscarded(buildID: buildID, currentBuildID: self.rendererBuildID)
#endif
                        return
                    }

                    if let renderer {
                        self.renderer = renderer
                        self.rendererBuildState = .ready
                        self.updateBackdropIfNeeded()
                    } else {
                        self.renderer = nil
                        self.rendererBuildState = .idle
                    }
#if DEBUG
                    RhythmLifecycleTelemetry.shared.buildApplied(buildID: buildID, durationMs: durationMs, success: renderer != nil)
#endif
                }
            }
        }

        func recoverRendererIfNeeded(view: MTKView) {
            guard case .idle = rendererBuildState else { return }
            configure(view: view)
        }

        func updateBackdropIfNeeded() {
            renderer?.setBackdropImageURLString(imageURLString)
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let renderer else { return }
            renderer.profiler.beginFrame(targetFPS: min(view.preferredFramesPerSecond, UIScreen.main.maximumFramesPerSecond))
            session.advanceFrame(into: renderModel)
            renderer.profiler.markAdvanceComplete()
            renderer.draw(model: renderModel, in: view)
            if let summary = session.pollCompletedRun() {
                onRunCompleted(summary)
            }
        }
    }
}

private final class RhythmMTKView: MTKView {
    weak var session: MetalRhythmSession?
    private var touchPointerIds: [UITouch: Int] = [:]
    private var nextPointerId = 0
    private let landscapeHighwayOverscan: CGFloat = 1.02

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        handle(touches, phase: 0)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        handle(touches, phase: 1)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        handle(touches, phase: 2)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        handle(touches, phase: 2)
    }

    private func handle(_ touches: Set<UITouch>, phase: Int) {
        guard let session else { return }
        for touch in touches {
            let pointerId: Int
            if phase == 0 {
                pointerId = nextPointerId
                nextPointerId += 1
                touchPointerIds[touch] = pointerId
            } else {
                pointerId = touchPointerIds[touch] ?? 0
            }

            let point = touch.location(in: self)
            let normalizedX = highwayNormalizedX(for: point.x)
            let normalizedY = Float(point.y / max(1, bounds.height))
            let hostTime = RhythmHostClock.now()

            if phase == 0 {
                session.queueInput(RhythmInputEvent(phase: .down, pointerId: pointerId, x: normalizedX, y: normalizedY, hostTime: hostTime))
            } else if phase == 1 {
                session.queueInput(RhythmInputEvent(phase: .move, pointerId: pointerId, x: normalizedX, y: normalizedY, hostTime: hostTime))
            } else {
                session.queueInput(RhythmInputEvent(phase: .up, pointerId: pointerId, x: normalizedX, y: normalizedY, hostTime: hostTime))
                touchPointerIds.removeValue(forKey: touch)
            }
        }
    }

    private func highwayNormalizedX(for screenX: CGFloat) -> Float {
        let width = max(1, bounds.width)
        let height = max(1, bounds.height)
        guard width > height else {
            return Float(screenX / width)
        }

        let activeWidth = min(width, height * landscapeHighwayOverscan)
        let activeLeft = (width - activeWidth) * 0.5
        return Float((screenX - activeLeft) / activeWidth)
    }
}

private struct RhythmVertex {
    var position: SIMD2<Float>
    var color: SIMD4<Float>
    var emissive: Float = 0
}

private struct RhythmDiamondInstance {
    var top: SIMD2<Float>
    var left: SIMD2<Float>
    var right: SIMD2<Float>
    var bottom: SIMD2<Float>
    var topColor: SIMD4<Float>
    var bottomColor: SIMD4<Float>
    var emissive: Float
}

private struct RhythmParticleInstance {
    var center: SIMD2<Float>
    var halfSize: SIMD2<Float>
    var color: SIMD4<Float>
    var emissive: Float
    var rotation: Float
}

private struct RhythmStaticStageKey: Equatable {
    let aspectBucket: Int
    let tintRedBucket: Int
    let tintGreenBucket: Int
    let tintBlueBucket: Int

    init(aspect: Float, tint: SIMD3<Float>) {
        aspectBucket = Int((aspect * 1_000).rounded())
        tintRedBucket = Int((tint.x * 255).rounded())
        tintGreenBucket = Int((tint.y * 255).rounded())
        tintBlueBucket = Int((tint.z * 255).rounded())
    }
}

private struct RhythmFrameProfile {
    var advanceMs: Double = 0
    var buildMs: Double = 0
    var drawableWaitMs: Double = 0
    var encodeMs: Double = 0
    var sceneEncodeMs: Double = 0
    var bloomEncodeMs: Double = 0
    var compositeEncodeMs: Double = 0
    var frameMs: Double = 0
    var visibleNotes: Int = 0
    var vertices: Int = 0
}

private final class RhythmFrameProfiler {
    private var frameStart = CACurrentMediaTime()
    private var advanceStart = CACurrentMediaTime()
    private var buildStart = CACurrentMediaTime()
    private var drawableStart = CACurrentMediaTime()
    private var encodeStart = CACurrentMediaTime()
    private var targetMs = 16.7
    private var frames = Array(repeating: RhythmFrameProfile(), count: 300)
    private var frameIndex = 0
    private var current = RhythmFrameProfile()
    private var lastSlowFrameLog = CACurrentMediaTime()

    func beginFrame(targetFPS: Int) {
        frameStart = CACurrentMediaTime()
        advanceStart = frameStart
        targetMs = 1000.0 / Double(max(1, targetFPS))
        current = RhythmFrameProfile()
    }

    func markAdvanceComplete() {
        current.advanceMs = (CACurrentMediaTime() - advanceStart) * 1000
    }

    func beginBuild() {
        buildStart = CACurrentMediaTime()
    }

    func endBuild(visibleNotes: Int, vertices: Int) {
        current.buildMs = (CACurrentMediaTime() - buildStart) * 1000
        current.visibleNotes = visibleNotes
        current.vertices = vertices
    }

    func beginDrawableWait() {
        drawableStart = CACurrentMediaTime()
    }

    func endDrawableWait() {
        current.drawableWaitMs = (CACurrentMediaTime() - drawableStart) * 1000
    }

    func beginEncode() {
        encodeStart = CACurrentMediaTime()
    }

    func endEncode() {
        current.encodeMs = (CACurrentMediaTime() - encodeStart) * 1000
    }

    func setEncodeBreakdown(sceneMs: Double, bloomMs: Double, compositeMs: Double) {
        current.sceneEncodeMs = sceneMs
        current.bloomEncodeMs = bloomMs
        current.compositeEncodeMs = compositeMs
    }

    func endFrame() -> RhythmFrameProfile {
        current.frameMs = (CACurrentMediaTime() - frameStart) * 1000
        frames[frameIndex] = current
        frameIndex = (frameIndex + 1) % frames.count
#if DEBUG
        if current.frameMs > targetMs * 1.2 {
            let now = CACurrentMediaTime()
            if RhythmDebugLogging.framePrintsEnabled, now - lastSlowFrameLog > 1 {
                lastSlowFrameLog = now
                print(String(format: "[RhythmFrame] slow %.1fms advance %.1f build %.1f drawable %.1f encode %.1f notes %d vertices %d", current.frameMs, current.advanceMs, current.buildMs, current.drawableWaitMs, current.encodeMs, current.visibleNotes, current.vertices))
            }
        }
#endif
        return current
    }
}

#if DEBUG
private struct RhythmTraceTelemetry {
    let frameID: UInt64
    let profile: RhythmFrameProfile
    let commitTime: CFTimeInterval
    let bloomEnabled: Bool
}

private final class RhythmLifecycleTelemetry {
    static let shared = RhythmLifecycleTelemetry()

    private let logger = Logger(subsystem: "TuneTown", category: "RhythmLifecycle")
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "PointsOfInterest")

    private init() {}

    func configureCalled(buildID: UInt64, state: String) {
        signposter.emitEvent("RhythmRendererConfigure", "build=\(buildID) state=\(state)")
        logger.notice("RhythmRendererConfigure build=\(buildID, privacy: .public) state=\(state, privacy: .public)")
    }

    func configureSkipped(buildID: UInt64, reason: String) {
        signposter.emitEvent("RhythmRendererConfigureSkipped", "build=\(buildID) reason=\(reason)")
        logger.notice("RhythmRendererConfigureSkipped build=\(buildID, privacy: .public) reason=\(reason, privacy: .public)")
    }

    func buildStarted(buildID: UInt64, pixelFormat: MTLPixelFormat, maximumFPS: Int) {
        signposter.emitEvent("RhythmRendererBuildStarted", "build=\(buildID) pixel_format=\(pixelFormat.rawValue) maximum_fps=\(maximumFPS)")
        logger.notice("RhythmRendererBuildStarted build=\(buildID, privacy: .public) pixel_format=\(pixelFormat.rawValue, privacy: .public) maximum_fps=\(maximumFPS, privacy: .public)")
    }

    func buildFinished(buildID: UInt64, durationMs: Double, success: Bool) {
        signposter.emitEvent("RhythmRendererBuildFinished", "build=\(buildID) duration_ms=\(durationMs) success=\(success ? 1 : 0)")
        logger.notice("RhythmRendererBuildFinished build=\(buildID, privacy: .public) duration_ms=\(durationMs, privacy: .public) success=\(success ? 1 : 0, privacy: .public)")
    }

    func buildApplied(buildID: UInt64, durationMs: Double, success: Bool) {
        signposter.emitEvent("RhythmRendererBuildApplied", "build=\(buildID) duration_ms=\(durationMs) success=\(success ? 1 : 0)")
        logger.notice("RhythmRendererBuildApplied build=\(buildID, privacy: .public) duration_ms=\(durationMs, privacy: .public) success=\(success ? 1 : 0, privacy: .public)")
    }

    func buildDiscarded(buildID: UInt64, currentBuildID: UInt64) {
        signposter.emitEvent("RhythmRendererBuildDiscarded", "build=\(buildID) current_build=\(currentBuildID)")
        logger.notice("RhythmRendererBuildDiscarded build=\(buildID, privacy: .public) current_build=\(currentBuildID, privacy: .public)")
    }

    func rendererInit(durationMs: Double, shaderMs: Double, pipelineMs: Double, bufferMs: Double, success: Bool) {
        signposter.emitEvent("RhythmRendererInit", "duration_ms=\(durationMs) shader_ms=\(shaderMs) pipeline_ms=\(pipelineMs) buffer_ms=\(bufferMs) success=\(success ? 1 : 0)")
        logger.notice("RhythmRendererInit duration_ms=\(durationMs, privacy: .public) shader_ms=\(shaderMs, privacy: .public) pipeline_ms=\(pipelineMs, privacy: .public) buffer_ms=\(bufferMs, privacy: .public) success=\(success ? 1 : 0, privacy: .public)")
    }

    func targetResize(width: Int, height: Int, bloomWidth: Int, bloomHeight: Int, pixelFormat: MTLPixelFormat, success: Bool) {
        signposter.emitEvent("RhythmRenderTargetResize", "width=\(width) height=\(height) bloom_width=\(bloomWidth) bloom_height=\(bloomHeight) pixel_format=\(pixelFormat.rawValue) success=\(success ? 1 : 0)")
        logger.notice("RhythmRenderTargetResize width=\(width, privacy: .public) height=\(height, privacy: .public) bloom_width=\(bloomWidth, privacy: .public) bloom_height=\(bloomHeight, privacy: .public) pixel_format=\(pixelFormat.rawValue, privacy: .public) success=\(success ? 1 : 0, privacy: .public)")
    }
}

private final class RhythmTraceLogger {
    private let logger = Logger(subsystem: "TuneTown", category: "RhythmTrace")
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "PointsOfInterest")
    private var lastSummaryTime = CACurrentMediaTime()
    private var frameCount = 0
    private var completedCount = 0
    private var slowFrameCount = 0
    private var totalCPUFrameMs = 0.0
    private var totalAdvanceMs = 0.0
    private var totalBuildMs = 0.0
    private var totalEncodeMs = 0.0
    private var totalSceneEncodeMs = 0.0
    private var totalBloomEncodeMs = 0.0
    private var totalCompositeEncodeMs = 0.0
    private var totalDrawableWaitMs = 0.0
    private var totalCommandBufferMs = 0.0
    private var totalGPUMs = 0.0
    private var maxCPUFrameMs = 0.0
    private var maxCommandBufferMs = 0.0
    private var maxGPUMs = 0.0
    private var maxVisibleNotes = 0
    private var maxVertices = 0

    func recordCompletion(_ telemetry: RhythmTraceTelemetry, commandBuffer: MTLCommandBuffer) {
        let completionTime = CACurrentMediaTime()
        let commandBufferMs = max(0, (completionTime - telemetry.commitTime) * 1000)
        let gpuMs: Double
        if commandBuffer.gpuEndTime >= commandBuffer.gpuStartTime, commandBuffer.gpuEndTime > 0 {
            gpuMs = (commandBuffer.gpuEndTime - commandBuffer.gpuStartTime) * 1000
        } else {
            gpuMs = 0
        }
        let status = Self.statusName(commandBuffer.status)
        let errorCode = (commandBuffer.error as NSError?)?.code ?? 0
        let profile = telemetry.profile

        signposter.emitEvent(
            "RhythmTraceFrame",
            "frame=\(telemetry.frameID) cpu_ms=\(profile.frameMs) advance_ms=\(profile.advanceMs) build_ms=\(profile.buildMs) encode_ms=\(profile.encodeMs) scene_encode_ms=\(profile.sceneEncodeMs) bloom_encode_ms=\(profile.bloomEncodeMs) composite_encode_ms=\(profile.compositeEncodeMs) drawable_wait_ms=\(profile.drawableWaitMs) command_buffer_ms=\(commandBufferMs) gpu_ms=\(gpuMs) notes=\(profile.visibleNotes) vertices=\(profile.vertices) bloom=\(telemetry.bloomEnabled ? 1 : 0) status=\(status) error=\(errorCode)"
        )
        logger.info("RhythmTraceFrame frame=\(telemetry.frameID, privacy: .public) cpu_ms=\(profile.frameMs, privacy: .public) advance_ms=\(profile.advanceMs, privacy: .public) build_ms=\(profile.buildMs, privacy: .public) encode_ms=\(profile.encodeMs, privacy: .public) scene_encode_ms=\(profile.sceneEncodeMs, privacy: .public) bloom_encode_ms=\(profile.bloomEncodeMs, privacy: .public) composite_encode_ms=\(profile.compositeEncodeMs, privacy: .public) drawable_wait_ms=\(profile.drawableWaitMs, privacy: .public) command_buffer_ms=\(commandBufferMs, privacy: .public) gpu_ms=\(gpuMs, privacy: .public) notes=\(profile.visibleNotes, privacy: .public) vertices=\(profile.vertices, privacy: .public) bloom=\(telemetry.bloomEnabled ? 1 : 0, privacy: .public) status=\(status, privacy: .public) error=\(errorCode, privacy: .public)")

        frameCount += 1
        completedCount += commandBuffer.status == .completed ? 1 : 0
        totalCPUFrameMs += profile.frameMs
        totalAdvanceMs += profile.advanceMs
        totalBuildMs += profile.buildMs
        totalEncodeMs += profile.encodeMs
        totalSceneEncodeMs += profile.sceneEncodeMs
        totalBloomEncodeMs += profile.bloomEncodeMs
        totalCompositeEncodeMs += profile.compositeEncodeMs
        totalDrawableWaitMs += profile.drawableWaitMs
        totalCommandBufferMs += commandBufferMs
        totalGPUMs += gpuMs
        maxCPUFrameMs = max(maxCPUFrameMs, profile.frameMs)
        maxCommandBufferMs = max(maxCommandBufferMs, commandBufferMs)
        maxGPUMs = max(maxGPUMs, gpuMs)
        maxVisibleNotes = max(maxVisibleNotes, profile.visibleNotes)
        maxVertices = max(maxVertices, profile.vertices)

        if profile.frameMs > 16.67 {
            slowFrameCount += 1
        }

        let now = CACurrentMediaTime()
        guard now - lastSummaryTime >= 1 else { return }
        let samples = max(1, frameCount)
        let summaryFrameCount = frameCount
        let summaryCompletedCount = completedCount
        let summarySlowFrameCount = slowFrameCount
        let summaryMaxCPUFrameMs = maxCPUFrameMs
        let summaryMaxCommandBufferMs = maxCommandBufferMs
        let summaryMaxGPUMs = maxGPUMs
        let summaryMaxVisibleNotes = maxVisibleNotes
        let summaryMaxVertices = maxVertices
        let avgCPUFrameMs = totalCPUFrameMs / Double(samples)
        let avgAdvanceMs = totalAdvanceMs / Double(samples)
        let avgBuildMs = totalBuildMs / Double(samples)
        let avgEncodeMs = totalEncodeMs / Double(samples)
        let avgSceneEncodeMs = totalSceneEncodeMs / Double(samples)
        let avgBloomEncodeMs = totalBloomEncodeMs / Double(samples)
        let avgCompositeEncodeMs = totalCompositeEncodeMs / Double(samples)
        let avgDrawableWaitMs = totalDrawableWaitMs / Double(samples)
        let avgCommandBufferMs = totalCommandBufferMs / Double(samples)
        let avgGPUMs = totalGPUMs / Double(samples)
        signposter.emitEvent(
            "RhythmTraceSummary",
            "frames=\(summaryFrameCount) completed=\(summaryCompletedCount) slow_60hz=\(summarySlowFrameCount) avg_cpu_ms=\(avgCPUFrameMs) max_cpu_ms=\(summaryMaxCPUFrameMs) avg_advance_ms=\(avgAdvanceMs) avg_build_ms=\(avgBuildMs) avg_encode_ms=\(avgEncodeMs) avg_scene_encode_ms=\(avgSceneEncodeMs) avg_bloom_encode_ms=\(avgBloomEncodeMs) avg_composite_encode_ms=\(avgCompositeEncodeMs) avg_drawable_wait_ms=\(avgDrawableWaitMs) avg_command_buffer_ms=\(avgCommandBufferMs) max_command_buffer_ms=\(summaryMaxCommandBufferMs) avg_gpu_ms=\(avgGPUMs) max_gpu_ms=\(summaryMaxGPUMs) max_notes=\(summaryMaxVisibleNotes) max_vertices=\(summaryMaxVertices)"
        )
        logger.info("RhythmTraceSummary frames=\(self.frameCount, privacy: .public) completed=\(self.completedCount, privacy: .public) slow_60hz=\(self.slowFrameCount, privacy: .public) avg_cpu_ms=\(self.totalCPUFrameMs / Double(samples), privacy: .public) max_cpu_ms=\(self.maxCPUFrameMs, privacy: .public) avg_advance_ms=\(self.totalAdvanceMs / Double(samples), privacy: .public) avg_build_ms=\(self.totalBuildMs / Double(samples), privacy: .public) avg_encode_ms=\(self.totalEncodeMs / Double(samples), privacy: .public) avg_scene_encode_ms=\(self.totalSceneEncodeMs / Double(samples), privacy: .public) avg_bloom_encode_ms=\(self.totalBloomEncodeMs / Double(samples), privacy: .public) avg_composite_encode_ms=\(self.totalCompositeEncodeMs / Double(samples), privacy: .public) avg_drawable_wait_ms=\(self.totalDrawableWaitMs / Double(samples), privacy: .public) avg_command_buffer_ms=\(self.totalCommandBufferMs / Double(samples), privacy: .public) max_command_buffer_ms=\(self.maxCommandBufferMs, privacy: .public) avg_gpu_ms=\(self.totalGPUMs / Double(samples), privacy: .public) max_gpu_ms=\(self.maxGPUMs, privacy: .public) max_notes=\(self.maxVisibleNotes, privacy: .public) max_vertices=\(self.maxVertices, privacy: .public)")
        resetSummary(now: now)
    }

    private func resetSummary(now: CFTimeInterval) {
        lastSummaryTime = now
        frameCount = 0
        completedCount = 0
        slowFrameCount = 0
        totalCPUFrameMs = 0
        totalAdvanceMs = 0
        totalBuildMs = 0
        totalEncodeMs = 0
        totalSceneEncodeMs = 0
        totalBloomEncodeMs = 0
        totalCompositeEncodeMs = 0
        totalDrawableWaitMs = 0
        totalCommandBufferMs = 0
        totalGPUMs = 0
        maxCPUFrameMs = 0
        maxCommandBufferMs = 0
        maxGPUMs = 0
        maxVisibleNotes = 0
        maxVertices = 0
    }

    private static func statusName(_ status: MTLCommandBufferStatus) -> String {
        switch status {
        case .notEnqueued: return "notEnqueued"
        case .enqueued: return "enqueued"
        case .committed: return "committed"
        case .scheduled: return "scheduled"
        case .completed: return "completed"
        case .error: return "error"
        @unknown default: return "unknown"
        }
    }
}
#endif

private struct RhythmTextKey: Hashable {
    let text: String
    let xBits: Int
    let yBits: Int
    let scaleBits: Int
    let rBits: Int
    let gBits: Int
    let bBits: Int
    let aBits: Int
    let emissiveBits: Int

    init(_ text: String, x: Float, y: Float, scale: Float, color: SIMD4<Float>, emissive: Float) {
        self.text = text.uppercased()
        self.xBits = Int((x * 10_000).rounded())
        self.yBits = Int((y * 10_000).rounded())
        self.scaleBits = Int((scale * 10_000).rounded())
        self.rBits = Int((color.x * 1_000).rounded())
        self.gBits = Int((color.y * 1_000).rounded())
        self.bBits = Int((color.z * 1_000).rounded())
        self.aBits = Int((color.w * 1_000).rounded())
        self.emissiveBits = Int((emissive * 1_000).rounded())
    }
}

private enum RhythmTextStyle {
    static let cellWidth: Float = 0.74
    static let cellHeight: Float = 0.88
    static let characterAdvance: Float = 5.55
    static let spaceAdvance: Float = 3.15
    static let rowSlant: Float = 0.10
    static let shadowOffset: Float = 0.20
}

private final class RhythmTextMeshCache {
    private var meshes: [RhythmTextKey: [RhythmVertex]] = [:]
    private var order: [RhythmTextKey] = []
    private let maxEntries = 256

    func appendText(
        _ text: String,
        x: Float,
        y: Float,
        scale: Float,
        color: SIMD4<Float>,
        emissive: Float,
        glyphs: [Character: [Int]],
        vertices: inout [RhythmVertex],
        makeQuad: (inout [RhythmVertex], Float, Float, Float, Float, SIMD4<Float>, Float) -> Void
    ) {
        let key = RhythmTextKey(text, x: x, y: y, scale: scale, color: color, emissive: emissive)
        if let mesh = meshes[key] {
            vertices.append(contentsOf: mesh)
            return
        }

        var mesh: [RhythmVertex] = []
        mesh.reserveCapacity(text.count * 7 * 5 * 18)
        var cursor = x
        for character in key.text {
            if character == " " {
                cursor += scale * RhythmTextStyle.spaceAdvance
                continue
            }
            guard let rows = glyphs[character] else {
                cursor += scale * RhythmTextStyle.spaceAdvance
                continue
            }
            for (rowIndex, row) in rows.enumerated() {
                let rowSlant = Float(rowIndex) * scale * RhythmTextStyle.rowSlant
                for column in 0..<5 where (row & (1 << (4 - column))) != 0 {
                    let glyphX = cursor + Float(column) * scale + rowSlant
                    let glyphY = y - Float(rowIndex) * scale
                    let shadowColor = SIMD4<Float>(0, 0, 0, color.w * 0.42)
                    let faceLift = 0.15 * max(0, 1 - Float(rowIndex) / 6)
                    let faceColor = SIMD4<Float>(
                        min(1, color.x + faceLift),
                        min(1, color.y + faceLift),
                        min(1, color.z + faceLift),
                        color.w
                    )
                    makeQuad(
                        &mesh,
                        glyphX + scale * RhythmTextStyle.shadowOffset,
                        glyphY - scale * RhythmTextStyle.shadowOffset,
                        scale * RhythmTextStyle.cellWidth,
                        scale * RhythmTextStyle.cellHeight,
                        shadowColor,
                        0
                    )
                    makeQuad(
                        &mesh,
                        glyphX,
                        glyphY,
                        scale * RhythmTextStyle.cellWidth,
                        scale * RhythmTextStyle.cellHeight,
                        faceColor,
                        emissive
                    )
                }
            }
            cursor += scale * RhythmTextStyle.characterAdvance
        }

        if meshes.count >= maxEntries, let first = order.first {
            meshes.removeValue(forKey: first)
            order.removeFirst()
        }
        meshes[key] = mesh
        order.append(key)
        vertices.append(contentsOf: mesh)
    }
}

private enum RhythmVisualTuning {
    static let maxVertices = 24_000
    static let bloomScale = 4
    static let bloomBlurIterations = 2
    static let bloomThreshold: Float = 0.035
    static let bloomIntensity: Float = 1.12
    static let noteBorderScale: Float = 1.045
    static let noteEmissiveScale: Float = 0.58
    static let swipeMarkerAlpha: Float = 0.92
    static let holdScanStripeCount = 3
    static let holdScanStripesEnabled = false
    static let stageMotionEnabled = false
    static let missReceptorFeedbackEnabled = false
    static let holdMissReceptorFeedbackEnabled = false
    static let stageScanBandCount = 8
    static let stageScanSpeed: Float = 0.64
    static let judgementTextBaseScale: Float = 0.030
    static let vertexCapLogInterval: CFTimeInterval = 1.0
}

private struct RhythmQuality {
    var targetFPS: Int
    var bloomEnabled: Bool
    var bloomBlurIterations: Int
    var maxParticlesPerHit: Int
    var maxVertices: Int

    static func initial(device: MTLDevice?, maximumFPS: Int) -> RhythmQuality {
        let supportsHighRefreshBloom: Bool
        if let device {
            supportsHighRefreshBloom = device.supportsFamily(.apple8)
        } else {
            supportsHighRefreshBloom = false
        }

        let targetFPS = maximumFPS >= 120 && supportsHighRefreshBloom ? 120 : 60
        return RhythmQuality(
            targetFPS: min(maximumFPS, targetFPS),
            bloomEnabled: supportsHighRefreshBloom,
            bloomBlurIterations: supportsHighRefreshBloom ? RhythmVisualTuning.bloomBlurIterations : 0,
            maxParticlesPerHit: supportsHighRefreshBloom ? 18 : 8,
            maxVertices: RhythmVisualTuning.maxVertices
        )
    }
}

private struct RhythmBloomUniforms {
    var texelSize: SIMD2<Float>
    var direction: SIMD2<Float>
    var intensity: Float
    var threshold: Float
}

private struct RhythmBackdropUniforms {
    var textureSize: SIMD2<Float>
    var drawableSize: SIMD2<Float>
    var tint: SIMD3<Float>
    var opacity: Float
}

private struct RhythmShaderFunctions {
    let rhythmVertex: MTLFunction
    let diamondInstanceVertex: MTLFunction
    let particleInstanceVertex: MTLFunction
    let rhythmFragment: MTLFunction
    let fullscreenVertex: MTLFunction
    let backdropFragment: MTLFunction
    let bloomDownsample: MTLFunction
    let bloomBlur: MTLFunction
    let bloomComposite: MTLFunction

    init?(library: MTLLibrary) {
        guard let rhythmVertex = library.makeFunction(name: "rhythm_vertex"),
              let diamondInstanceVertex = library.makeFunction(name: "rhythm_diamond_instance_vertex"),
              let particleInstanceVertex = library.makeFunction(name: "rhythm_particle_instance_vertex"),
              let rhythmFragment = library.makeFunction(name: "rhythm_fragment"),
              let fullscreenVertex = library.makeFunction(name: "rhythm_fullscreen_vertex"),
              let backdropFragment = library.makeFunction(name: "rhythm_backdrop_fragment"),
              let bloomDownsample = library.makeFunction(name: "rhythm_bloom_downsample"),
              let bloomBlur = library.makeFunction(name: "rhythm_bloom_blur"),
              let bloomComposite = library.makeFunction(name: "rhythm_bloom_composite") else {
            return nil
        }

        self.rhythmVertex = rhythmVertex
        self.diamondInstanceVertex = diamondInstanceVertex
        self.particleInstanceVertex = particleInstanceVertex
        self.rhythmFragment = rhythmFragment
        self.fullscreenVertex = fullscreenVertex
        self.backdropFragment = backdropFragment
        self.bloomDownsample = bloomDownsample
        self.bloomBlur = bloomBlur
        self.bloomComposite = bloomComposite
    }
}

private final class RhythmPostProcessTargets {
    private(set) var width = 0
    private(set) var height = 0
    private(set) var bloomWidth = 0
    private(set) var bloomHeight = 0
    private var scenePixelFormat: MTLPixelFormat = .bgra8Unorm

    var sceneTexture: MTLTexture?
    var brightTexture: MTLTexture?
    var bloomA: MTLTexture?
    var bloomB: MTLTexture?

    func resizeIfNeeded(device: MTLDevice, drawableSize: CGSize, scenePixelFormat: MTLPixelFormat) -> Bool {
        let nextWidth = max(1, Int(drawableSize.width.rounded(.toNearestOrAwayFromZero)))
        let nextHeight = max(1, Int(drawableSize.height.rounded(.toNearestOrAwayFromZero)))
        let nextBloomWidth = max(1, nextWidth / RhythmVisualTuning.bloomScale)
        let nextBloomHeight = max(1, nextHeight / RhythmVisualTuning.bloomScale)

        guard nextWidth != width ||
              nextHeight != height ||
              nextBloomWidth != bloomWidth ||
              nextBloomHeight != bloomHeight ||
              scenePixelFormat != self.scenePixelFormat else {
            return sceneTexture != nil && brightTexture != nil && bloomA != nil && bloomB != nil
        }

        width = nextWidth
        height = nextHeight
        bloomWidth = nextBloomWidth
        bloomHeight = nextBloomHeight
        self.scenePixelFormat = scenePixelFormat

        sceneTexture = makeTexture(
            device: device,
            width: width,
            height: height,
            pixelFormat: scenePixelFormat,
            label: "Rhythm Scene"
        )
        brightTexture = makeTexture(
            device: device,
            width: width,
            height: height,
            pixelFormat: .rgba16Float,
            label: "Rhythm Bright"
        )
        bloomA = makeTexture(
            device: device,
            width: bloomWidth,
            height: bloomHeight,
            pixelFormat: .rgba16Float,
            label: "Rhythm Bloom A"
        )
        bloomB = makeTexture(
            device: device,
            width: bloomWidth,
            height: bloomHeight,
            pixelFormat: .rgba16Float,
            label: "Rhythm Bloom B"
        )

        let success = sceneTexture != nil && brightTexture != nil && bloomA != nil && bloomB != nil
#if DEBUG
        RhythmLifecycleTelemetry.shared.targetResize(
            width: width,
            height: height,
            bloomWidth: bloomWidth,
            bloomHeight: bloomHeight,
            pixelFormat: scenePixelFormat,
            success: success
        )
#endif
        return success
    }

    func makeScenePassDescriptor() -> MTLRenderPassDescriptor? {
        guard let sceneTexture, let brightTexture else { return nil }
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = sceneTexture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        descriptor.colorAttachments[1].texture = brightTexture
        descriptor.colorAttachments[1].loadAction = .clear
        descriptor.colorAttachments[1].storeAction = .store
        descriptor.colorAttachments[1].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return descriptor
    }

    func makePassDescriptor(texture: MTLTexture) -> MTLRenderPassDescriptor {
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = texture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return descriptor
    }

    private func makeTexture(device: MTLDevice, width: Int, height: Int, pixelFormat: MTLPixelFormat, label: String) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: pixelFormat,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        let texture = device.makeTexture(descriptor: descriptor)
        texture?.label = label
        return texture
    }
}

private final class RhythmMetalRenderer {
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let scenePipeline: MTLRenderPipelineState
    private let diamondInstancePipeline: MTLRenderPipelineState
    private let particleInstancePipeline: MTLRenderPipelineState
    private let backdropPipeline: MTLRenderPipelineState
    private let downsamplePipeline: MTLRenderPipelineState
    private let blurPipeline: MTLRenderPipelineState
    private let compositePipeline: MTLRenderPipelineState
    private let targets = RhythmPostProcessTargets()
    private lazy var textureLoader = MTKTextureLoader(device: device)
    private var backdropURLString: String?
    private var loadingBackdropURLString: String?
    private var backdropLoadGeneration: UInt64 = 0
    private var backdropTexture: MTLTexture?
    private var dynamicBuffers: [MTLBuffer] = []
    private var diamondInstanceBuffers: [MTLBuffer] = []
    private var particleInstanceBuffers: [MTLBuffer] = []
    private let inFlightSemaphore = DispatchSemaphore(value: 3)
    private var bufferIndex = 0
    private var quality: RhythmQuality
    private var slowQualityFrameCount = 0
    private var vertices: [RhythmVertex] = []
    private var diamondInstances: [RhythmDiamondInstance] = []
    private var particleInstances: [RhythmParticleInstance] = []
    private var staticStageVertices: [RhythmVertex] = []
    private var staticStageOverlayVertices: [RhythmVertex] = []
    private var staticStageBuffer: MTLBuffer?
    private var staticStageOverlayBuffer: MTLBuffer?
    private var staticStageVertexCount = 0
    private var staticStageOverlayVertexCount = 0
    private var staticStageKey: RhythmStaticStageKey?
    private var viewportAspect: Float = 1
    private var didPrewarmHitEffects = false
    let profiler = RhythmFrameProfiler()
    private let textCache = RhythmTextMeshCache()
#if DEBUG
    private let signposter = OSSignposter(subsystem: "TuneTown", category: "RhythmRenderer")
    private let traceLogger = RhythmTraceLogger()
    private var lastVertexCapLog = CACurrentMediaTime()
    private var frameID: UInt64 = 0
#endif

    init?(device: MTLDevice, colorPixelFormat: MTLPixelFormat) {
#if DEBUG
        let initStart = CACurrentMediaTime()
        var shaderMs = 0.0
        var pipelineMs = 0.0
        var bufferMs = 0.0
        func recordInit(success: Bool) {
            RhythmLifecycleTelemetry.shared.rendererInit(
                durationMs: (CACurrentMediaTime() - initStart) * 1000,
                shaderMs: shaderMs,
                pipelineMs: pipelineMs,
                bufferMs: bufferMs,
                success: success
            )
        }
#endif
        self.device = device
        self.quality = RhythmQuality.initial(device: device, maximumFPS: UIScreen.main.maximumFramesPerSecond)
        guard let commandQueue = device.makeCommandQueue() else { return nil }
        self.commandQueue = commandQueue

#if DEBUG
        let shaderStart = CACurrentMediaTime()
#endif
        guard let shaderFunctions = Self.makeShaderFunctions(device: device) else {
#if DEBUG
            shaderMs = (CACurrentMediaTime() - shaderStart) * 1000
            recordInit(success: false)
#endif
            return nil
        }
#if DEBUG
        shaderMs = (CACurrentMediaTime() - shaderStart) * 1000
        let pipelineStart = CACurrentMediaTime()
#endif

        guard let scenePipeline = Self.makeScenePipeline(
            device: device,
            functions: shaderFunctions,
            colorPixelFormat: colorPixelFormat
        ),
              let diamondInstancePipeline = Self.makeDiamondInstancePipeline(
                device: device,
                functions: shaderFunctions,
                colorPixelFormat: colorPixelFormat
        ),
              let particleInstancePipeline = Self.makeParticleInstancePipeline(
                device: device,
                functions: shaderFunctions,
                colorPixelFormat: colorPixelFormat
        ),
              let backdropPipeline = Self.makeBackdropPipeline(
                device: device,
                functions: shaderFunctions,
                colorPixelFormat: colorPixelFormat
              ),
              let downsamplePipeline = Self.makeFullscreenPipeline(
                device: device,
                vertex: shaderFunctions.fullscreenVertex,
                fragment: shaderFunctions.bloomDownsample,
                colorPixelFormat: .rgba16Float,
                label: "Rhythm Bloom Downsample"
              ),
              let blurPipeline = Self.makeFullscreenPipeline(
                device: device,
                vertex: shaderFunctions.fullscreenVertex,
                fragment: shaderFunctions.bloomBlur,
                colorPixelFormat: .rgba16Float,
                label: "Rhythm Bloom Blur"
              ),
              let compositePipeline = Self.makeFullscreenPipeline(
                device: device,
                vertex: shaderFunctions.fullscreenVertex,
                fragment: shaderFunctions.bloomComposite,
                colorPixelFormat: colorPixelFormat,
                label: "Rhythm Bloom Composite"
              ) else {
#if DEBUG
            pipelineMs = (CACurrentMediaTime() - pipelineStart) * 1000
            recordInit(success: false)
#endif
            return nil
        }
#if DEBUG
        pipelineMs = (CACurrentMediaTime() - pipelineStart) * 1000
#endif

        self.scenePipeline = scenePipeline
        self.diamondInstancePipeline = diamondInstancePipeline
        self.particleInstancePipeline = particleInstancePipeline
        self.backdropPipeline = backdropPipeline
        self.downsamplePipeline = downsamplePipeline
        self.blurPipeline = blurPipeline
        self.compositePipeline = compositePipeline

#if DEBUG
        let bufferStart = CACurrentMediaTime()
#endif
        let bytes = quality.maxVertices * MemoryLayout<RhythmVertex>.stride
        let instanceBytes = RhythmVisualTuning.maxVertices / 2 * MemoryLayout<RhythmDiamondInstance>.stride
        let particleBytes = RhythmVisualTuning.maxVertices / 2 * MemoryLayout<RhythmParticleInstance>.stride
        for _ in 0..<3 {
            if let buffer = device.makeBuffer(length: bytes, options: .storageModeShared) {
                dynamicBuffers.append(buffer)
            }
            if let instanceBuffer = device.makeBuffer(length: instanceBytes, options: .storageModeShared) {
                diamondInstanceBuffers.append(instanceBuffer)
            }
            if let particleBuffer = device.makeBuffer(length: particleBytes, options: .storageModeShared) {
                particleInstanceBuffers.append(particleBuffer)
            }
        }
        guard dynamicBuffers.count == 3, diamondInstanceBuffers.count == 3, particleInstanceBuffers.count == 3 else {
#if DEBUG
            bufferMs = (CACurrentMediaTime() - bufferStart) * 1000
            recordInit(success: false)
#endif
            return nil
        }
        vertices.reserveCapacity(8_000)
        diamondInstances.reserveCapacity(1_000)
        particleInstances.reserveCapacity(512)
#if DEBUG
        bufferMs = (CACurrentMediaTime() - bufferStart) * 1000
        recordInit(success: true)
#endif
    }

    func setBackdropImageURLString(_ imageURLString: String?) {
        guard backdropURLString != imageURLString else { return }
        backdropURLString = imageURLString
        backdropTexture = nil
        loadingBackdropURLString = nil
        backdropLoadGeneration &+= 1

        guard let imageURLString,
              let url = URL(string: imageURLString) else {
            return
        }

        let generation = backdropLoadGeneration
        loadingBackdropURLString = imageURLString

        let loadTexture: (Data) -> Void = { [weak self] data in
            guard let self,
                  let image = UIImage(data: data)?.cgImage else { return }
            let options: [MTKTextureLoader.Option: Any] = [
                .SRGB: false,
                .origin: MTKTextureLoader.Origin.topLeft
            ]
            self.textureLoader.newTexture(cgImage: image, options: options) { [weak self] texture, _ in
                DispatchQueue.main.async {
                    guard let self,
                          self.backdropLoadGeneration == generation,
                          self.backdropURLString == imageURLString else { return }
                    self.backdropTexture = texture
                    self.loadingBackdropURLString = nil
                }
            }
        }

        if url.isFileURL {
            DispatchQueue.global(qos: .userInitiated).async {
                guard let data = try? Data(contentsOf: url) else { return }
                loadTexture(data)
            }
        } else {
            URLSession.shared.dataTask(with: url) { data, _, _ in
                guard let data else { return }
                loadTexture(data)
            }.resume()
        }
    }

    private static func makeScenePipeline(device: MTLDevice, functions: RhythmShaderFunctions, colorPixelFormat: MTLPixelFormat) -> MTLRenderPipelineState? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Rhythm Scene"
        descriptor.vertexFunction = functions.rhythmVertex
        descriptor.fragmentFunction = functions.rhythmFragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[1].pixelFormat = .rgba16Float
        descriptor.colorAttachments[1].isBlendingEnabled = true
        descriptor.colorAttachments[1].rgbBlendOperation = .add
        descriptor.colorAttachments[1].alphaBlendOperation = .add
        descriptor.colorAttachments[1].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[1].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[1].destinationRGBBlendFactor = .one
        descriptor.colorAttachments[1].destinationAlphaBlendFactor = .one

        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeDiamondInstancePipeline(device: MTLDevice, functions: RhythmShaderFunctions, colorPixelFormat: MTLPixelFormat) -> MTLRenderPipelineState? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Rhythm Diamond Instances"
        descriptor.vertexFunction = functions.diamondInstanceVertex
        descriptor.fragmentFunction = functions.rhythmFragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[1].pixelFormat = .rgba16Float
        descriptor.colorAttachments[1].isBlendingEnabled = true
        descriptor.colorAttachments[1].rgbBlendOperation = .add
        descriptor.colorAttachments[1].alphaBlendOperation = .add
        descriptor.colorAttachments[1].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[1].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[1].destinationRGBBlendFactor = .one
        descriptor.colorAttachments[1].destinationAlphaBlendFactor = .one

        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeParticleInstancePipeline(device: MTLDevice, functions: RhythmShaderFunctions, colorPixelFormat: MTLPixelFormat) -> MTLRenderPipelineState? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Rhythm Particle Instances"
        descriptor.vertexFunction = functions.particleInstanceVertex
        descriptor.fragmentFunction = functions.rhythmFragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[1].pixelFormat = .rgba16Float
        descriptor.colorAttachments[1].isBlendingEnabled = true
        descriptor.colorAttachments[1].rgbBlendOperation = .add
        descriptor.colorAttachments[1].alphaBlendOperation = .add
        descriptor.colorAttachments[1].sourceRGBBlendFactor = .one
        descriptor.colorAttachments[1].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[1].destinationRGBBlendFactor = .one
        descriptor.colorAttachments[1].destinationAlphaBlendFactor = .one

        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeBackdropPipeline(device: MTLDevice, functions: RhythmShaderFunctions, colorPixelFormat: MTLPixelFormat) -> MTLRenderPipelineState? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Rhythm Backdrop"
        descriptor.vertexFunction = functions.fullscreenVertex
        descriptor.fragmentFunction = functions.backdropFragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = false
        descriptor.colorAttachments[1].pixelFormat = .rgba16Float
        descriptor.colorAttachments[1].isBlendingEnabled = false
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeFullscreenPipeline(
        device: MTLDevice,
        vertex: MTLFunction,
        fragment: MTLFunction,
        colorPixelFormat: MTLPixelFormat,
        label: String
    ) -> MTLRenderPipelineState? {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = label
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = false
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeShaderFunctions(device: MTLDevice) -> RhythmShaderFunctions? {
        if let library = device.makeDefaultLibrary(),
           let functions = RhythmShaderFunctions(library: library) {
            return functions
        }

        let fallbackSource = """
        #include <metal_stdlib>
        using namespace metal;

        struct RhythmVertexIn { float2 position; float4 color; float emissive; };
        struct RhythmDiamondInstance { float2 top; float2 left; float2 right; float2 bottom; float4 topColor; float4 bottomColor; float emissive; };
        struct RhythmParticleInstance { float2 center; float2 halfSize; float4 color; float emissive; float rotation; };
        struct RhythmVertexOut { float4 position [[position]]; float4 color; float emissive; };
        struct RhythmFragmentOut { float4 scene [[color(0)]]; float4 bright [[color(1)]]; };
        struct RhythmFullscreenOut { float4 position [[position]]; float2 uv; };
        struct RhythmBloomUniforms { float2 texelSize; float2 direction; float intensity; float threshold; };
        struct RhythmBackdropUniforms { float2 textureSize; float2 drawableSize; float3 tint; float opacity; };

        constexpr sampler rhythmPostSampler(coord::normalized, address::clamp_to_edge, filter::linear);

        vertex RhythmVertexOut rhythm_vertex(uint vertexID [[vertex_id]], constant RhythmVertexIn *vertices [[buffer(0)]]) {
            RhythmVertexIn inputVertex = vertices[vertexID];
            RhythmVertexOut out;
            out.position = float4(inputVertex.position, 0.0, 1.0);
            out.color = inputVertex.color;
            out.emissive = inputVertex.emissive;
            return out;
        }

        vertex RhythmVertexOut rhythm_diamond_instance_vertex(uint vertexID [[vertex_id]], uint instanceID [[instance_id]], constant RhythmDiamondInstance *instances [[buffer(0)]]) {
            RhythmDiamondInstance instance = instances[instanceID];
            uint localID = vertexID % 6;
            float4 midColor = (instance.topColor + instance.bottomColor) * 0.5;
            RhythmVertexOut out;
            switch (localID) {
            case 0:
                out.position = float4(instance.top, 0.0, 1.0);
                out.color = instance.topColor;
                break;
            case 1:
                out.position = float4(instance.left, 0.0, 1.0);
                out.color = midColor;
                break;
            case 2:
                out.position = float4(instance.right, 0.0, 1.0);
                out.color = midColor;
                break;
            case 3:
                out.position = float4(instance.bottom, 0.0, 1.0);
                out.color = instance.bottomColor;
                break;
            case 4:
                out.position = float4(instance.right, 0.0, 1.0);
                out.color = midColor;
                break;
            default:
                out.position = float4(instance.left, 0.0, 1.0);
                out.color = midColor;
                break;
            }
            out.emissive = instance.emissive;
            return out;
        }

        vertex RhythmVertexOut rhythm_particle_instance_vertex(uint vertexID [[vertex_id]], uint instanceID [[instance_id]], constant RhythmParticleInstance *instances [[buffer(0)]]) {
            RhythmParticleInstance instance = instances[instanceID];
            uint localID = vertexID % 6;
            float2 corners[6] = {
                float2(0.0, 1.0),
                float2(-1.0, 0.0),
                float2(1.0, 0.0),
                float2(0.0, -1.0),
                float2(1.0, 0.0),
                float2(-1.0, 0.0)
            };
            float2 local = corners[localID] * instance.halfSize;
            float c = cos(instance.rotation);
            float s = sin(instance.rotation);
            float2 rotated = float2(local.x * c - local.y * s, local.x * s + local.y * c);
            RhythmVertexOut out;
            out.position = float4(instance.center + rotated, 0.0, 1.0);
            out.color = instance.color;
            out.emissive = instance.emissive;
            return out;
        }

        fragment RhythmFragmentOut rhythm_fragment(RhythmVertexOut in [[stage_in]]) {
            RhythmFragmentOut out;
            float alpha = saturate(in.color.a);
            float emission = max(0.0, in.emissive);
            float brightAlpha = saturate(alpha * emission);
            out.scene = in.color;
            out.bright = float4(in.color.rgb * brightAlpha, brightAlpha);
            return out;
        }

        vertex RhythmFullscreenOut rhythm_fullscreen_vertex(uint vertexID [[vertex_id]]) {
            float2 positions[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
            float2 position = positions[vertexID];
            RhythmFullscreenOut out;
            out.position = float4(position, 0.0, 1.0);
            out.uv = float2((position.x + 1.0) * 0.5, (1.0 - position.y) * 0.5);
            return out;
        }

        fragment RhythmFragmentOut rhythm_backdrop_fragment(RhythmFullscreenOut in [[stage_in]], texture2d<float> backdropTexture [[texture(0)]], constant RhythmBackdropUniforms &uniforms [[buffer(0)]]) {
            float viewAspect = uniforms.drawableSize.x / max(1.0, uniforms.drawableSize.y);
            float textureAspect = uniforms.textureSize.x / max(1.0, uniforms.textureSize.y);
            float2 sampleUV = in.uv;
            if (textureAspect > viewAspect) {
                float visibleWidth = viewAspect / textureAspect;
                sampleUV.x = (in.uv.x - 0.5) * visibleWidth + 0.5;
            } else {
                float visibleHeight = textureAspect / viewAspect;
                sampleUV.y = (in.uv.y - 0.5) * visibleHeight + 0.5;
            }
            float3 cover = backdropTexture.sample(rhythmPostSampler, sampleUV).rgb;
            float2 texel = 1.0 / max(uniforms.textureSize, float2(1.0));
            float2 blurRadius = texel * 10.0;
            cover = cover * 0.28;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(blurRadius.x, 0.0)).rgb * 0.10;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(-blurRadius.x, 0.0)).rgb * 0.10;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(0.0, blurRadius.y)).rgb * 0.10;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(0.0, -blurRadius.y)).rgb * 0.10;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + blurRadius).rgb * 0.08;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV - blurRadius).rgb * 0.08;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(blurRadius.x, -blurRadius.y)).rgb * 0.08;
            cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(-blurRadius.x, blurRadius.y)).rgb * 0.08;
            float luma = dot(cover, float3(0.2126, 0.7152, 0.0722));
            float3 saturated = mix(float3(luma), cover, 1.28);
            float3 tinted = mix(saturated, uniforms.tint, 0.24);
            float3 color = tinted * 0.42 + uniforms.tint * 0.06;
            RhythmFragmentOut out;
            out.scene = float4(color, uniforms.opacity);
            out.bright = float4(0.0);
            return out;
        }

        fragment float4 rhythm_bloom_downsample(RhythmFullscreenOut in [[stage_in]], texture2d<float> sourceTexture [[texture(0)]], constant RhythmBloomUniforms &uniforms [[buffer(0)]]) {
            float2 d = uniforms.texelSize;
            float4 color = sourceTexture.sample(rhythmPostSampler, in.uv) * 0.40;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(d.x, d.y)) * 0.15;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(-d.x, d.y)) * 0.15;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(d.x, -d.y)) * 0.15;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(-d.x, -d.y)) * 0.15;
            float luma = dot(color.rgb, float3(0.2126, 0.7152, 0.0722));
            float gate = smoothstep(uniforms.threshold, uniforms.threshold + 0.18, max(luma, color.a));
            return float4(color.rgb * gate, color.a * gate);
        }

        fragment float4 rhythm_bloom_blur(RhythmFullscreenOut in [[stage_in]], texture2d<float> sourceTexture [[texture(0)]], constant RhythmBloomUniforms &uniforms [[buffer(0)]]) {
            float2 offset = uniforms.direction * uniforms.texelSize;
            float4 color = sourceTexture.sample(rhythmPostSampler, in.uv) * 0.22702703;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + offset * 1.38461538) * 0.31621622;
            color += sourceTexture.sample(rhythmPostSampler, in.uv - offset * 1.38461538) * 0.31621622;
            color += sourceTexture.sample(rhythmPostSampler, in.uv + offset * 3.23076923) * 0.07027027;
            color += sourceTexture.sample(rhythmPostSampler, in.uv - offset * 3.23076923) * 0.07027027;
            return color;
        }

        fragment float4 rhythm_bloom_composite(RhythmFullscreenOut in [[stage_in]], texture2d<float> sceneTexture [[texture(0)]], texture2d<float> bloomTexture [[texture(1)]], constant RhythmBloomUniforms &uniforms [[buffer(0)]]) {
            float4 scene = sceneTexture.sample(rhythmPostSampler, in.uv);
            float4 bloom = bloomTexture.sample(rhythmPostSampler, in.uv);
            float3 color = scene.rgb + bloom.rgb * uniforms.intensity;
            return float4(color, 1.0);
        }
        """

        guard let library = try? device.makeLibrary(source: fallbackSource, options: nil),
              let functions = RhythmShaderFunctions(library: library) else {
            return nil
        }
        return functions
    }

    func draw(model: RhythmRenderModel, in view: MTKView) {
#if DEBUG
        let drawSignpost = signposter.beginInterval("Draw")
        defer { signposter.endInterval("Draw", drawSignpost) }
#endif
        guard !dynamicBuffers.isEmpty else { return }
        if view.preferredFramesPerSecond != quality.targetFPS {
            view.preferredFramesPerSecond = max(1, quality.targetFPS)
        }

        profiler.beginDrawableWait()
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let commandBuffer = commandQueue.makeCommandBuffer() else { return }
        profiler.endDrawableWait()

#if DEBUG
        let buildSignpost = signposter.beginInterval("BuildScene")
#endif
        profiler.beginBuild()
        vertices.removeAll(keepingCapacity: true)
        diamondInstances.removeAll(keepingCapacity: true)
        particleInstances.removeAll(keepingCapacity: true)
        viewportAspect = Float(view.drawableSize.width / max(1, view.drawableSize.height))
        updateStaticStageCacheIfNeeded(model: model)
        var visibleNoteCount = 0
        var dynamicForegroundStart = 0
        buildScene(
            model: model,
            vertices: &vertices,
            diamondInstances: &diamondInstances,
            particleInstances: &particleInstances,
            visibleNoteCount: &visibleNoteCount,
            foregroundStart: &dynamicForegroundStart
        )
        let staticVertexCount = staticStageVertexCount + staticStageOverlayVertexCount
        let totalVertexCount = staticVertexCount + vertices.count
        profiler.endBuild(visibleNotes: visibleNoteCount, vertices: totalVertexCount)
#if DEBUG
        signposter.endInterval("BuildScene", buildSignpost)
        if RhythmDebugLogging.framePrintsEnabled, totalVertexCount > quality.maxVertices {
            let now = CACurrentMediaTime()
            if now - lastVertexCapLog > RhythmVisualTuning.vertexCapLogInterval {
                lastVertexCapLog = now
                print("[RhythmFrame] vertex cap clipped \(totalVertexCount) to \(quality.maxVertices)")
            }
        }
#endif

        let dynamicVertexLimit = max(0, quality.maxVertices - staticVertexCount)
        let vertexCount = min(vertices.count, dynamicVertexLimit)
        guard targets.resizeIfNeeded(
            device: device,
            drawableSize: view.drawableSize,
            scenePixelFormat: view.colorPixelFormat
        ),
              let scenePassDescriptor = targets.makeScenePassDescriptor(),
              let sceneTexture = targets.sceneTexture,
              let brightTexture = targets.brightTexture,
              let bloomA = targets.bloomA,
              let bloomB = targets.bloomB else {
            return
        }

        inFlightSemaphore.wait()
        let buffer = dynamicBuffers[bufferIndex]
        let instanceBuffer = diamondInstanceBuffers[bufferIndex]
        let particleBuffer = particleInstanceBuffers[bufferIndex]
        bufferIndex = (bufferIndex + 1) % dynamicBuffers.count
        vertices.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress {
                memcpy(buffer.contents(), baseAddress, vertexCount * MemoryLayout<RhythmVertex>.stride)
            }
        }
        let instanceCapacity = instanceBuffer.length / MemoryLayout<RhythmDiamondInstance>.stride
        let diamondInstanceCount = min(diamondInstances.count, instanceCapacity)
        diamondInstances.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress, diamondInstanceCount > 0 {
                memcpy(instanceBuffer.contents(), baseAddress, diamondInstanceCount * MemoryLayout<RhythmDiamondInstance>.stride)
            }
        }
        let particleCapacity = particleBuffer.length / MemoryLayout<RhythmParticleInstance>.stride
        let particleInstanceCount = min(particleInstances.count, particleCapacity)
        particleInstances.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress, particleInstanceCount > 0 {
                memcpy(particleBuffer.contents(), baseAddress, particleInstanceCount * MemoryLayout<RhythmParticleInstance>.stride)
            }
        }

        profiler.beginEncode()
        let sceneEncodeStart = CACurrentMediaTime()
        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: scenePassDescriptor) {
            encoder.label = "Rhythm Scene Pass"
            encodeBackdropIfAvailable(encoder: encoder, drawableSize: view.drawableSize, tint: model.themeTint)
            encoder.setRenderPipelineState(scenePipeline)
            if let staticStageBuffer, staticStageVertexCount > 0 {
                encoder.setVertexBuffer(staticStageBuffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticStageVertexCount)
            }
            let underlayVertexCount = min(dynamicForegroundStart, vertexCount)
            if underlayVertexCount > 0 {
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: underlayVertexCount)
            }
            if let staticStageOverlayBuffer, staticStageOverlayVertexCount > 0 {
                encoder.setVertexBuffer(staticStageOverlayBuffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: staticStageOverlayVertexCount)
            }
            let foregroundVertexCount = vertexCount - underlayVertexCount
            if diamondInstanceCount > 0 {
                encoder.setRenderPipelineState(diamondInstancePipeline)
                encoder.setVertexBuffer(instanceBuffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: diamondInstanceCount)
                encoder.setRenderPipelineState(scenePipeline)
            }
            if foregroundVertexCount > 0 {
                encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: underlayVertexCount, vertexCount: foregroundVertexCount)
            }
            if particleInstanceCount > 0 {
                encoder.setRenderPipelineState(particleInstancePipeline)
                encoder.setVertexBuffer(particleBuffer, offset: 0, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: particleInstanceCount)
                encoder.setRenderPipelineState(scenePipeline)
            }
            encoder.endEncoding()
        }
        let sceneEncodeMs = (CACurrentMediaTime() - sceneEncodeStart) * 1000

        let bloomEncodeMs = encodeBloomPasses(commandBuffer: commandBuffer, brightTexture: brightTexture, bloomA: bloomA, bloomB: bloomB)

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else {
            inFlightSemaphore.signal()
            return
        }

        var uniforms = makeBloomUniforms(
            width: max(1, bloomA.width),
            height: max(1, bloomA.height),
            direction: SIMD2<Float>(0, 0)
        )
        if !quality.bloomEnabled {
            uniforms.intensity = 0
        }
        let compositeEncodeStart = CACurrentMediaTime()
        encoder.label = "Rhythm Composite Pass"
        encoder.setRenderPipelineState(compositePipeline)
        encoder.setFragmentTexture(sceneTexture, index: 0)
        encoder.setFragmentTexture(bloomA, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<RhythmBloomUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        let compositeEncodeMs = (CACurrentMediaTime() - compositeEncodeStart) * 1000
        commandBuffer.present(drawable)
        profiler.setEncodeBreakdown(sceneMs: sceneEncodeMs, bloomMs: bloomEncodeMs, compositeMs: compositeEncodeMs)
        profiler.endEncode()
        let profile = profiler.endFrame()
        updateQuality(after: profile)
        commandBuffer.addCompletedHandler { [inFlightSemaphore] _ in
            inFlightSemaphore.signal()
        }
#if DEBUG
        signposter.emitEvent("CommandBufferCommit")
        frameID += 1
        let telemetry = RhythmTraceTelemetry(
            frameID: frameID,
            profile: profile,
            commitTime: CACurrentMediaTime(),
            bloomEnabled: quality.bloomEnabled
        )
        commandBuffer.addCompletedHandler { [traceLogger] completedBuffer in
            traceLogger.recordCompletion(telemetry, commandBuffer: completedBuffer)
        }
#endif
        commandBuffer.commit()
    }

    private func encodeBackdropIfAvailable(encoder: MTLRenderCommandEncoder, drawableSize: CGSize, tint: SIMD3<Float>) {
        guard let backdropTexture else { return }
        var uniforms = RhythmBackdropUniforms(
            textureSize: SIMD2(Float(backdropTexture.width), Float(backdropTexture.height)),
            drawableSize: SIMD2(Float(max(1, drawableSize.width)), Float(max(1, drawableSize.height))),
            tint: liftedColor(tint, minimumBrightness: 0.38),
            opacity: 1
        )
        encoder.setRenderPipelineState(backdropPipeline)
        encoder.setFragmentTexture(backdropTexture, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<RhythmBackdropUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    private func updateQuality(after profile: RhythmFrameProfile) {
        let targetMs = 1000.0 / Double(max(1, quality.targetFPS))
        if profile.frameMs > targetMs * 0.85 {
            slowQualityFrameCount += 1
        } else {
            slowQualityFrameCount = max(0, slowQualityFrameCount - 2)
        }

        guard slowQualityFrameCount >= 30 else { return }
        slowQualityFrameCount = 0

        if quality.bloomEnabled {
            quality.bloomEnabled = false
            quality.bloomBlurIterations = 0
            quality.maxParticlesPerHit = min(quality.maxParticlesPerHit, 8)
            return
        }

        if quality.targetFPS > 60 {
            quality.targetFPS = 60
            quality.maxParticlesPerHit = min(quality.maxParticlesPerHit, 8)
        }
    }

    private func encodeBloomPasses(commandBuffer: MTLCommandBuffer, brightTexture: MTLTexture, bloomA: MTLTexture, bloomB: MTLTexture) -> Double {
        guard quality.bloomEnabled else { return 0 }
        let start = CACurrentMediaTime()

        var downsampleUniforms = makeBloomUniforms(
            width: max(1, brightTexture.width),
            height: max(1, brightTexture.height),
            direction: SIMD2<Float>(0, 0)
        )
        encodeFullscreenPass(
            commandBuffer: commandBuffer,
            descriptor: targets.makePassDescriptor(texture: bloomA),
            pipeline: downsamplePipeline,
            texture0: brightTexture,
            texture1: nil,
            uniforms: &downsampleUniforms,
            label: "Rhythm Bloom Downsample"
        )

        for _ in 0..<quality.bloomBlurIterations {
            var horizontalUniforms = makeBloomUniforms(
                width: max(1, bloomA.width),
                height: max(1, bloomA.height),
                direction: SIMD2<Float>(1, 0)
            )
            encodeFullscreenPass(
                commandBuffer: commandBuffer,
                descriptor: targets.makePassDescriptor(texture: bloomB),
                pipeline: blurPipeline,
                texture0: bloomA,
                texture1: nil,
                uniforms: &horizontalUniforms,
                label: "Rhythm Bloom Blur H"
            )

            var verticalUniforms = makeBloomUniforms(
                width: max(1, bloomB.width),
                height: max(1, bloomB.height),
                direction: SIMD2<Float>(0, 1)
            )
            encodeFullscreenPass(
                commandBuffer: commandBuffer,
                descriptor: targets.makePassDescriptor(texture: bloomA),
                pipeline: blurPipeline,
                texture0: bloomB,
                texture1: nil,
                uniforms: &verticalUniforms,
                label: "Rhythm Bloom Blur V"
            )
        }
        return (CACurrentMediaTime() - start) * 1000
    }

    private func encodeFullscreenPass(
        commandBuffer: MTLCommandBuffer,
        descriptor: MTLRenderPassDescriptor,
        pipeline: MTLRenderPipelineState,
        texture0: MTLTexture,
        texture1: MTLTexture?,
        uniforms: inout RhythmBloomUniforms,
        label: String
    ) {
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        encoder.label = label
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(texture0, index: 0)
        if let texture1 {
            encoder.setFragmentTexture(texture1, index: 1)
        }
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<RhythmBloomUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func makeBloomUniforms(width: Int, height: Int, direction: SIMD2<Float>) -> RhythmBloomUniforms {
        RhythmBloomUniforms(
            texelSize: SIMD2<Float>(1 / Float(max(1, width)), 1 / Float(max(1, height))),
            direction: direction,
            intensity: RhythmVisualTuning.bloomIntensity,
            threshold: RhythmVisualTuning.bloomThreshold
        )
    }

    // MARK: Perspective highway

    /// Pseudo-3D stage layout. `p` is normalized track distance: 0 at the
    /// judgment line, 1 at the spawn horizon, slightly negative below the line.
    private enum Stage {
        static let hitY: Float = -0.56
        static let topY: Float = 0.88
        static let bottomHalfWidth: Float = 1.02
        static let depth: Float = 4.25
        /// p value where the highway reaches the bottom edge of the screen.
        static let bottomP: Float = -0.075
        /// Lateral lane width in stage fraction space ([-1, 1] across 4 lanes).
        static let laneFracWidth: Float = 0.5
    }

    private func perspectiveScale(_ p: Float) -> Float {
        1 / (1 + Stage.depth * max(p, Stage.bottomP))
    }

    /// Clip-space X distances are physically wider on a landscape viewport.
    /// Keep the whole highway close to its portrait physical width in landscape.
    private var highwayXScale: Float {
        min(1, 1 / max(1, viewportAspect))
    }

    /// Keep note gems and particles close to the same physical proportions as
    /// the scaled highway.
    private var visualXScale: Float {
        highwayXScale
    }

    private var beatNoteHalfFrac: Float {
        Stage.laneFracWidth * 0.40
    }

    /// Maps a lateral stage fraction (-1 left edge ... 1 right edge) and track
    /// distance p to screen space, foreshortening toward the vanishing point.
    private func project(frac: Float, p: Float) -> SIMD2<Float> {
        let s = perspectiveScale(p)
        let norm = Stage.depth / (1 + Stage.depth)
        let y = Stage.hitY + (Stage.topY - Stage.hitY) * ((1 - s) / norm)
        return SIMD2(frac * Stage.bottomHalfWidth * s * highwayXScale, y)
    }

    private func updateStaticStageCacheIfNeeded(model: RhythmRenderModel) {
        let key = RhythmStaticStageKey(aspect: viewportAspect, tint: model.themeTint)
        guard key != staticStageKey else { return }

        staticStageVertices.removeAll(keepingCapacity: true)
        staticStageOverlayVertices.removeAll(keepingCapacity: true)
        buildStaticStage(tint: model.themeTint, vertices: &staticStageVertices)
        buildStaticStageOverlay(vertices: &staticStageOverlayVertices)
        staticStageVertexCount = staticStageVertices.count
        staticStageOverlayVertexCount = staticStageOverlayVertices.count

        let byteCount = staticStageVertexCount * MemoryLayout<RhythmVertex>.stride
        let overlayByteCount = staticStageOverlayVertexCount * MemoryLayout<RhythmVertex>.stride
        guard byteCount > 0,
              overlayByteCount > 0,
              let buffer = device.makeBuffer(length: byteCount, options: .storageModeShared),
              let overlayBuffer = device.makeBuffer(length: overlayByteCount, options: .storageModeShared) else {
            staticStageBuffer = nil
            staticStageOverlayBuffer = nil
            staticStageVertexCount = 0
            staticStageOverlayVertexCount = 0
            staticStageKey = nil
            return
        }

        staticStageVertices.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress {
                memcpy(buffer.contents(), baseAddress, byteCount)
            }
        }
        staticStageOverlayVertices.withUnsafeBytes { rawBuffer in
            if let baseAddress = rawBuffer.baseAddress {
                memcpy(overlayBuffer.contents(), baseAddress, overlayByteCount)
            }
        }
        staticStageBuffer = buffer
        staticStageOverlayBuffer = overlayBuffer
        staticStageKey = key
    }

    private func buildStaticStage(tint: SIMD3<Float>, vertices: inout [RhythmVertex]) {
        let backgroundBottom = SIMD4<Float>(0.010 + tint.x * 0.050, 0.010 + tint.y * 0.050, 0.022 + tint.z * 0.062, 0.70)
        let backgroundTop = SIMD4<Float>(0.004, 0.004, 0.014, 0.58)
        quadCorners(
            &vertices,
            bl: SIMD2(-1, -1), br: SIMD2(1, -1), tl: SIMD2(-1, 1), tr: SIMD2(1, 1),
            colorBL: backgroundBottom, colorBR: backgroundBottom,
            colorTL: backgroundTop, colorTR: backgroundTop
        )
        quadCorners(
            &vertices,
            bl: SIMD2(-1, -1), br: SIMD2(-0.58, -1), tl: SIMD2(-1, 1), tr: SIMD2(-0.70, 1),
            colorBL: SIMD4(0, 0, 0, 0.64), colorBR: SIMD4(0, 0, 0, 0),
            colorTL: SIMD4(0, 0, 0, 0.74), colorTR: SIMD4(0, 0, 0, 0)
        )
        quadCorners(
            &vertices,
            bl: SIMD2(0.58, -1), br: SIMD2(1, -1), tl: SIMD2(0.70, 1), tr: SIMD2(1, 1),
            colorBL: SIMD4(0, 0, 0, 0), colorBR: SIMD4(0, 0, 0, 0.64),
            colorTL: SIMD4(0, 0, 0, 0), colorTR: SIMD4(0, 0, 0, 0.74)
        )
    }

    private func buildStaticStageOverlay(vertices: inout [RhythmVertex]) {
        for divider in 1..<4 {
            let frac = -1 + Float(divider) * Stage.laneFracWidth
            stageQuad(
                &vertices,
                fracLeft: frac - 0.005, fracRight: frac + 0.005,
                pBottom: Stage.bottomP, pTop: 1,
                colorBottom: SIMD4(0.92, 0.94, 1, 0.48),
                colorTop: SIMD4(0.78, 0.88, 1, 0.10)
            )
        }

        for side in [Float(-1), Float(1)] {
            stageQuad(
                &vertices,
                fracLeft: side - 0.011, fracRight: side + 0.011,
                pBottom: Stage.bottomP, pTop: 1,
                colorBottom: SIMD4(0.98, 0.98, 1, 0.92),
                colorTop: SIMD4(0.88, 0.94, 1, 0.28),
                emissive: 0.42
            )
        }

        let lineLeft = project(frac: -1, p: 0).x
        let lineRight = project(frac: 1, p: 0).x
        let lineWidth = lineRight - lineLeft
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.078, w: lineWidth, h: 0.156, color: SIMD4(1.00, 0.28, 0.03, 0.14), emissive: 0.15)
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.038, w: lineWidth, h: 0.076, color: SIMD4(1.00, 0.54, 0.08, 0.30), emissive: 0.30)
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.014, w: lineWidth, h: 0.028, color: SIMD4(1.00, 0.86, 0.42, 0.64), emissive: 0.72)
        quad(&vertices, x: lineLeft, y: Stage.hitY - 0.004, w: lineWidth, h: 0.008, color: SIMD4(1, 1, 1, 0.92), emissive: 1.15)

        for marker in 0...4 {
            let frac = -1 + Float(marker) * Stage.laneFracWidth
            let pos = project(frac: frac, p: 0)
            gemDiamond(
                &vertices,
                cx: pos.x,
                cy: pos.y,
                halfWidth: 0.023,
                halfHeight: 0.020,
                topColor: SIMD4(1, 0.92, 0.55, 0.82),
                bottomColor: SIMD4(1, 0.34, 0.06, 0.62),
                emissive: 0.55
            )
        }
    }

    private func buildScene(
        model: RhythmRenderModel,
        vertices: inout [RhythmVertex],
        diamondInstances: inout [RhythmDiamondInstance],
        particleInstances: inout [RhythmParticleInstance],
        visibleNoteCount: inout Int,
        foregroundStart: inout Int
    ) {
        let tint = model.themeTint
        let audioTime = model.audioTime
        if model.shouldPrewarmHitEffects {
            prewarmHitEffectPaths(audioTime: audioTime)
        }

        // Highway lanes (trapezoids converging on the vanishing point).
        for lane in 0..<4 {
            let fracL = -1 + Float(lane) * Stage.laneFracWidth
            let press = model.lanePresses[lane]
            let bottom = SIMD4<Float>(
                0.030 + press * 0.075 + tint.x * 0.035,
                0.035 + press * 0.075 + tint.y * 0.035,
                0.055 + press * 0.105 + tint.z * 0.050,
                0.54
            )
            let top = SIMD4<Float>(0.012 + press * 0.025, 0.012 + press * 0.025, 0.026 + press * 0.035, 0.28)
            stageQuad(&vertices, fracLeft: fracL, fracRight: fracL + Stage.laneFracWidth, pBottom: Stage.bottomP, pTop: 1, colorBottom: bottom, colorTop: top)
        }

        if RhythmVisualTuning.stageMotionEnabled {
            drawStageMotion(audioTime: audioTime, tint: tint, vertices: &vertices)
        }
        foregroundStart = vertices.count

        // Notes.
        for note in model.notes {
            visibleNoteCount += 1
            let endTime = note.timeSeconds + note.durationSeconds
            let progress = Float((note.timeSeconds - audioTime) / RhythmRules.travelTime)
            let headP = note.activeHitHold ? 0 : max(Stage.bottomP, min(1, progress))
            let centerFrac = -1 + (Float(note.lane) + 0.5) * Stage.laneFracWidth
            let headFade = noteFade(progress: note.activeHitHold ? 0 : progress)

            if note.type == .hold {
                let endProgress = Float((endTime - audioTime) / RhythmRules.travelTime)
                let tailP = max(Stage.bottomP, min(1, endProgress))
                let tailFade = noteFade(progress: endProgress)
                if tailP > headP {
                    drawHoldRibbon(
                        &vertices,
                        centerFrac: centerFrac,
                        headP: headP,
                        tailP: tailP,
                        headFade: headFade,
                        tailFade: tailFade,
                        active: note.activeHitHold,
                        audioTime: audioTime,
                        tint: tint
                    )
                    noteGem(&vertices, centerFrac: centerFrac, p: tailP, style: .holdTail, fade: tailFade, tint: tint)
                }
                noteGem(&vertices, centerFrac: centerFrac, p: headP, style: note.activeHitHold ? .holdActive : .holdHead, fade: headFade, tint: tint)
            } else {
                noteGemInstance(
                    &diamondInstances,
                    centerFrac: centerFrac,
                    p: headP,
                    style: note.type == .swipe ? .accent : .tap,
                    fade: headFade,
                    tint: tint,
                    swipeDirection: note.swipeDirection
                )
                if note.type == .swipe {
                    let halfFrac = beatNoteHalfFrac
                    let centerP = max(Stage.bottomP, min(1, headP))
                    let halfP = stageDiamondHalfP(centerP: centerP, halfFrac: halfFrac)
                    drawSwipeMarker(&vertices, centerFrac: centerFrac, p: centerP, halfFrac: halfFrac, halfP: halfP, direction: note.swipeDirection, fade: headFade)
                }
            }
        }

        // Hit effects: hologram glow + particle burst per successful judgement.
        for effect in model.effects {
            drawHitHologram(effect, audioTime: audioTime, vertices: &vertices, particleInstances: &particleInstances)
        }
        // Song progress bar.
        if model.songDuration > 0 {
            let progress = Float(max(0, min(1, audioTime / model.songDuration)))
            quad(&vertices, x: -0.93, y: 0.965, w: 1.86, h: 0.012, color: SIMD4(1, 1, 1, 0.14))
            quad(&vertices, x: -0.93, y: 0.965, w: 1.86 * progress, h: 0.012, color: SIMD4(tint.x * 0.5 + 0.5, tint.y * 0.5 + 0.5, tint.z * 0.5 + 0.5, 0.85))
        }

    }

    private func drawActiveHUD(model: RhythmRenderModel, vertices: inout [RhythmVertex]) {
        let tint = liftedColor(model.themeTint, minimumBrightness: 0.45)
        let labelColor = SIMD4<Float>(0.72, 0.82, 1.0, 0.72)
        let valueColor = SIMD4<Float>(1, 1, 1, 0.95)
        let accentColor = SIMD4<Float>(tint.x * 0.42 + 0.58, tint.y * 0.42 + 0.58, tint.z * 0.42 + 0.58, 0.95)

        quad(&vertices, x: -0.97, y: 0.855, w: 0.45, h: 0.088, color: SIMD4(0, 0, 0, 0.34))
        drawText("SCORE", x: -0.94, y: 0.908, scale: 0.010, color: labelColor, emissive: 0.06, vertices: &vertices)
        drawText(String(format: "%08d", model.score), x: -0.94, y: 0.872, scale: 0.016, color: valueColor, emissive: 0.12, vertices: &vertices)
        drawText(String(format: "%.1f%%", model.accuracy), x: -0.70, y: 0.875, scale: 0.010, color: accentColor, emissive: 0.10, vertices: &vertices)

        if model.combo > 0 {
            let comboText = "\(model.combo)"
            let comboScale: Float = model.combo >= 100 ? 0.036 : 0.044
            drawTextRight(comboText, rightX: 0.92, y: 0.755, scale: comboScale, color: valueColor, emissive: 0.32, vertices: &vertices)
            drawTextRight("COMBO", rightX: 0.92, y: 0.713, scale: 0.012, color: labelColor, emissive: 0.10, vertices: &vertices)
        }

        if let countdownText = model.countdownText {
            let scale: Float = countdownText == "GO!" ? 0.050 : 0.068
            let color = countdownText == "GO!" ? SIMD4<Float>(0.30, 1, 0.45, 0.98) : valueColor
            drawTextCentered(countdownText, y: 0.08, scale: scale, color: color, emissive: 0.48, vertices: &vertices)
        }

        if let delta = model.latestDeltaSeconds {
            let timingText = delta < 0 ? "FAST" : "LATE"
            let timingColor = delta < 0 ? SIMD4<Float>(0.36, 0.78, 1, 0.9) : SIMD4<Float>(1, 0.58, 0.24, 0.9)
            drawTextCentered(timingText, y: -0.365, scale: 0.011, color: timingColor, emissive: 0.16, vertices: &vertices)
        }
    }

    private func noteFade(progress: Float) -> Float {
        if progress > 0.86 {
            return max(0, (1 - progress) / 0.14)
        }
        if progress < 0 {
            return max(0, 1 + progress / 0.16)
        }
        return 1
    }

    private func drawStageMotion(audioTime: Double, tint: SIMD3<Float>, vertices: inout [RhythmVertex]) {
        let count = RhythmVisualTuning.stageScanBandCount
        // Stage motion should flow in the same direction as note travel (toward the hit line).
        // Notes use (note.time - audioTime), which decreases over time => p moves downward.
        let phase = (Float(audioTime) * RhythmVisualTuning.stageScanSpeed).truncatingRemainder(dividingBy: 1)
        let wrappedPhase = phase < 0 ? phase + 1 : phase
        let pulse = 0.5 + 0.5 * sin(Float(audioTime) * 5.0)

        for index in 0..<count {
            let rawLocal = (Float(index) / Float(count) - wrappedPhase).truncatingRemainder(dividingBy: 1)
            let local = rawLocal < 0 ? rawLocal + 1 : rawLocal
            let p = Stage.bottomP + (1 - Stage.bottomP) * local
            let perspectiveWeight = 1 - max(0, min(1, p))
            let thickness = 0.0035 + perspectiveWeight * 0.0045
            let alpha = 0.020 + perspectiveWeight * 0.030 + pulse * 0.006
            stageQuad(
                &vertices,
                fracLeft: -0.98,
                fracRight: 0.98,
                pBottom: max(Stage.bottomP, p - thickness),
                pTop: min(1, p + thickness),
                colorBottom: SIMD4(1, 1, 1, alpha),
                colorTop: SIMD4(tint.x * 0.35 + 0.65, tint.y * 0.35 + 0.65, tint.z * 0.35 + 0.65, alpha * 0.22)
            )
        }

        let anchorAlpha = 0.050 + pulse * 0.018
        for lane in 0..<4 {
            let fracL = -1 + Float(lane) * Stage.laneFracWidth
            let inset = Stage.laneFracWidth * 0.11
            stageQuad(
                &vertices,
                fracLeft: fracL + inset,
                fracRight: fracL + Stage.laneFracWidth - inset,
                pBottom: 0.17,
                pTop: 0.18,
                colorBottom: SIMD4(tint.x * 0.55 + 0.45, tint.y * 0.55 + 0.45, tint.z * 0.55 + 0.45, anchorAlpha),
                colorTop: SIMD4(1, 1, 1, anchorAlpha * 0.42)
            )
        }
    }

    private func drawHoldRibbon(
        _ vertices: inout [RhythmVertex],
        centerFrac: Float,
        headP: Float,
        tailP: Float,
        headFade: Float,
        tailFade: Float,
        active: Bool,
        audioTime: Double,
        tint: SIMD3<Float>
    ) {
        guard tailP > headP else { return }

        let palette = notePalette(for: active ? .holdActive : .holdHead, tint: tint, fade: 1)
        let bodyHalfFrac = Stage.laneFracWidth * 0.5 * 0.58
        let edgeHalfFrac = Stage.laneFracWidth * 0.5 * 0.67
        let spineHalfFrac = Stage.laneFracWidth * 0.5 * 0.13
        let bodyAlpha: Float = active ? 0.64 : 0.46

        stageQuad(
            &vertices,
            fracLeft: centerFrac - edgeHalfFrac,
            fracRight: centerFrac + edgeHalfFrac,
            pBottom: headP,
            pTop: tailP,
            colorBottom: SIMD4(palette.border.x, palette.border.y, palette.border.z, 0.34 * headFade),
            colorTop: SIMD4(palette.border.x * 0.62, palette.border.y * 0.62, palette.border.z * 0.62, 0.14 * tailFade)
        )
        stageQuad(
            &vertices,
            fracLeft: centerFrac - bodyHalfFrac,
            fracRight: centerFrac + bodyHalfFrac,
            pBottom: headP,
            pTop: tailP,
            colorBottom: SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, bodyAlpha * headFade),
            colorTop: SIMD4(palette.bodyBottom.x, palette.bodyBottom.y, palette.bodyBottom.z, bodyAlpha * 0.70 * tailFade),
            emissive: active ? 0.44 : 0.26
        )
        stageQuad(
            &vertices,
            fracLeft: centerFrac - spineHalfFrac,
            fracRight: centerFrac + spineHalfFrac,
            pBottom: headP,
            pTop: tailP,
            colorBottom: SIMD4(1, 1, 1, (active ? 0.72 : 0.42) * headFade),
            colorTop: SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, (active ? 0.38 : 0.20) * tailFade),
            emissive: active ? 0.92 : 0.55
        )

        if RhythmVisualTuning.holdScanStripesEnabled {
            let stripeCount = RhythmVisualTuning.holdScanStripeCount
            let span = tailP - headP
            let phase = Float(audioTime * (active ? 2.5 : 1.7)).truncatingRemainder(dividingBy: 1)
            for index in 0..<stripeCount {
                let local = (Float(index) / Float(stripeCount) + phase).truncatingRemainder(dividingBy: 1)
                let scanP = headP + span * local
                let scanAlpha = (active ? 0.34 : 0.18) * (1 - abs(local - 0.5) * 0.55)
                stageQuad(
                    &vertices,
                    fracLeft: centerFrac - bodyHalfFrac * 0.92,
                    fracRight: centerFrac + bodyHalfFrac * 0.92,
                    pBottom: max(headP, scanP - 0.006),
                    pTop: min(tailP, scanP + 0.006),
                    colorBottom: SIMD4(1, 1, 1, scanAlpha),
                    colorTop: SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, scanAlpha * 0.42),
                    emissive: active ? 0.75 : 0.38
                )
            }
        }
    }

    private func drawJudgement(_ effect: RhythmEffect, audioTime: Double, vertices: inout [RhythmVertex]) {
        let age = max(0, Float(audioTime - effect.startTime))
        let t = min(1, age / Float(effect.duration))
        let pop = 1 + 0.40 * max(0, 1 - age / 0.12)
        let alpha = t < 0.6 ? 1 : max(0, 1 - (t - 0.6) / 0.4)
        var textColor = color(for: effect.type, alpha: alpha)
        if effect.type == .perfect {
            // Quick gold-to-white shimmer on perfects.
            let pulse = (0.5 + 0.5 * sin(age * 24)) * 0.6
            textColor = SIMD4(
                textColor.x + (1 - textColor.x) * pulse,
                textColor.y + (1 - textColor.y) * pulse,
                textColor.z + (1 - textColor.z) * pulse,
                alpha
            )
        }
        drawTextCentered(judgementText(effect.type), y: -0.30, scale: RhythmVisualTuning.judgementTextBaseScale * pop, color: textColor, emissive: effect.type == .miss ? 0.25 : 0.85, vertices: &vertices)
    }

    private func prewarmHitEffectPaths(audioTime: Double) {
        guard !didPrewarmHitEffects else { return }
        didPrewarmHitEffects = true

        var warmupVertices: [RhythmVertex] = []
        warmupVertices.reserveCapacity(2_500)
        let startTime = audioTime - 0.02
        for judgement in [JudgementType.perfect, .great, .good, .miss] {
            let effect = RhythmEffect(
                type: judgement,
                lane: judgement.rawValue % 4,
                startTime: startTime,
                duration: 0.65,
                isHoldNote: false
            )
            var warmupParticles: [RhythmParticleInstance] = []
            drawHitHologram(effect, audioTime: audioTime, vertices: &warmupVertices, particleInstances: &warmupParticles)
            drawJudgement(effect, audioTime: audioTime, vertices: &warmupVertices)
        }
    }

    private func drawHitHologram(
        _ effect: RhythmEffect,
        audioTime: Double,
        vertices: inout [RhythmVertex],
        particleInstances: inout [RhythmParticleInstance]
    ) {
        let age = max(0, Float(audioTime - effect.startTime))
        let t = min(1, age / Float(effect.duration))
        let fade = max(0, 1 - t)
        let fastFlash = max(0, 1 - age / 0.12)

        if effect.type == .miss {
            let enabled = effect.isHoldNote
                ? RhythmVisualTuning.holdMissReceptorFeedbackEnabled
                : RhythmVisualTuning.missReceptorFeedbackEnabled
            if enabled {
                drawMissFeedback(effect, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
            }
            return
        }

        let color = hitHologramColor(for: effect.type)
        let centerFrac = -1 + (Float(effect.lane) + 0.5) * Stage.laneFracWidth
        let origin = project(frac: centerFrac, p: 0)

        drawHitBeam(effect, origin: origin, color: color, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
        drawHitPulse(centerFrac: centerFrac, origin: origin, color: color, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
        drawHitReceptor(centerFrac: centerFrac, color: color, fade: fade, fastFlash: fastFlash, vertices: &vertices)
        hitParticles(&particleInstances, effect: effect, t: t)
    }

    private func drawMissFeedback(
        _ effect: RhythmEffect,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let centerFrac = -1 + (Float(effect.lane) + 0.5) * Stage.laneFracWidth
        let origin = project(frac: centerFrac, p: 0)
        let fracL = -1 + Float(effect.lane) * Stage.laneFracWidth
        let alpha = max(0, fade * 0.55 + fastFlash * 0.26)

        stageQuad(
            &vertices,
            fracLeft: fracL + Stage.laneFracWidth * 0.08,
            fracRight: fracL + Stage.laneFracWidth * 0.92,
            pBottom: Stage.bottomP,
            pTop: 0.62,
            colorBottom: SIMD4(0.95, 0.10, 0.14, alpha * 0.34),
            colorTop: SIMD4(0.28, 0.02, 0.04, 0),
            emissive: 0.25
        )

        let size = (0.085 + 0.035 * t) * visualXScale
        let height = 0.050 + 0.020 * t
        let color = SIMD4<Float>(1, 0.16, 0.18, 0.74 * fade)
        let shadow = SIMD4<Float>(0, 0, 0, 0.44 * fade)
        diagonalBar(&vertices, center: SIMD2(origin.x + 0.004, origin.y - 0.004), halfWidth: size, halfHeight: height, rising: true, color: shadow)
        diagonalBar(&vertices, center: SIMD2(origin.x + 0.004, origin.y - 0.004), halfWidth: size, halfHeight: height, rising: false, color: shadow)
        diagonalBar(&vertices, center: origin, halfWidth: size, halfHeight: height, rising: true, color: color, emissive: 0.90)
        diagonalBar(&vertices, center: origin, halfWidth: size, halfHeight: height, rising: false, color: color, emissive: 0.90)
    }

    private func drawHitBeam(
        _ effect: RhythmEffect,
        origin: SIMD2<Float>,
        color: SIMD3<Float>,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        drawLaneHitHighlight(effect, color: color, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
        drawScreenSpaceHitColumn(origin: origin, color: color, t: t, fade: fade, fastFlash: fastFlash, vertices: &vertices)
    }

    private func drawLaneHitHighlight(
        _ effect: RhythmEffect,
        color: SIMD3<Float>,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let alpha = (fade * fade * 0.18) + (fastFlash * 0.14)
        guard alpha > 0.004 else { return }

        let fracL = -1 + Float(effect.lane) * Stage.laneFracWidth
        stageQuad(
            &vertices,
            fracLeft: fracL + Stage.laneFracWidth * 0.06,
            fracRight: fracL + Stage.laneFracWidth * 0.94,
            pBottom: Stage.bottomP,
            pTop: 1,
            colorBottom: SIMD4(color.x, color.y, color.z, alpha),
            colorTop: SIMD4(color.x, color.y, color.z, alpha * 0.08),
            emissive: 0.35
        )
        stageQuad(
            &vertices,
            fracLeft: fracL + Stage.laneFracWidth * 0.28,
            fracRight: fracL + Stage.laneFracWidth * 0.72,
            pBottom: 0,
            pTop: 1,
            colorBottom: SIMD4(1, 1, 1, alpha * 0.46),
            colorTop: SIMD4(1, 1, 1, 0),
            emissive: 0.70
        )
    }

    private func drawScreenSpaceHitColumn(
        origin: SIMD2<Float>,
        color: SIMD3<Float>,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let columnAlpha = max(0, 1 - t * 1.55)
        guard columnAlpha > 0.004 else { return }

        let laneHalfWidth = Stage.laneFracWidth * Stage.bottomHalfWidth * visualXScale
        let bottomY = origin.y - 0.018
        let topY = min(0.50, origin.y + 0.76 + 0.16 * fastFlash)
        let broadHalfWidth = laneHalfWidth * (0.26 + 0.06 * fastFlash)
        let coreHalfWidth = laneHalfWidth * (0.105 + 0.035 * fastFlash)
        let needleHalfWidth = laneHalfWidth * 0.030

        quadCorners(
            &vertices,
            bl: SIMD2(origin.x - broadHalfWidth, bottomY),
            br: SIMD2(origin.x + broadHalfWidth, bottomY),
            tl: SIMD2(origin.x - broadHalfWidth * 0.28, topY),
            tr: SIMD2(origin.x + broadHalfWidth * 0.28, topY),
            colorBL: SIMD4(color.x, color.y, color.z, 0.18 * columnAlpha + 0.05 * fastFlash),
            colorBR: SIMD4(color.x, color.y, color.z, 0.18 * columnAlpha + 0.05 * fastFlash),
            colorTL: SIMD4(color.x, color.y, color.z, 0.02 * fade),
            colorTR: SIMD4(color.x, color.y, color.z, 0.02 * fade),
            emissive: 0.42
        )
        quadCorners(
            &vertices,
            bl: SIMD2(origin.x - coreHalfWidth, bottomY),
            br: SIMD2(origin.x + coreHalfWidth, bottomY),
            tl: SIMD2(origin.x - coreHalfWidth * 0.42, topY + 0.05),
            tr: SIMD2(origin.x + coreHalfWidth * 0.42, topY + 0.05),
            colorBL: SIMD4(1, 1, 1, 0.58 * columnAlpha + 0.18 * fastFlash),
            colorBR: SIMD4(1, 1, 1, 0.58 * columnAlpha + 0.18 * fastFlash),
            colorTL: SIMD4(1, 1, 1, 0.04 * fade),
            colorTR: SIMD4(1, 1, 1, 0.04 * fade),
            emissive: 1.15
        )
        quadCorners(
            &vertices,
            bl: SIMD2(origin.x - needleHalfWidth, bottomY - 0.012),
            br: SIMD2(origin.x + needleHalfWidth, bottomY - 0.012),
            tl: SIMD2(origin.x - needleHalfWidth * 0.36, topY + 0.11),
            tr: SIMD2(origin.x + needleHalfWidth * 0.36, topY + 0.11),
            colorBL: SIMD4(1, 1, 1, 0.95 * columnAlpha),
            colorBR: SIMD4(1, 1, 1, 0.95 * columnAlpha),
            colorTL: SIMD4(1, 1, 1, 0.06 * fade),
            colorTR: SIMD4(1, 1, 1, 0.06 * fade),
            emissive: 1.65
        )
    }

    private func drawHitPulse(
        centerFrac: Float,
        origin: SIMD2<Float>,
        color: SIMD3<Float>,
        t: Float,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let ringAlpha = fade * fade
        let noteHalfWidth = beatNoteHalfFrac * Stage.bottomHalfWidth

        let outerHalfFrac = beatNoteHalfFrac * (1.34 + 0.64 * t)
        let outerHalfP = stageDiamondHalfP(centerP: 0, halfFrac: outerHalfFrac) * (1.08 + 0.12 * t)
        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: 0,
            halfFrac: outerHalfFrac, halfP: outerHalfP,
            topColor: SIMD4(color.x, color.y, color.z, 0.20 * ringAlpha),
            bottomColor: SIMD4(color.x, color.y, color.z, 0.08 * ringAlpha),
            emissive: 0.58
        )
        let innerHalfFrac = beatNoteHalfFrac * (1.08 + 0.38 * t)
        let innerHalfP = stageDiamondHalfP(centerP: 0, halfFrac: innerHalfFrac) * (0.98 + 0.10 * t)
        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: 0,
            halfFrac: innerHalfFrac, halfP: innerHalfP,
            topColor: SIMD4(1, 1, 1, 0.34 * ringAlpha + 0.20 * fastFlash),
            bottomColor: SIMD4(color.x, color.y, color.z, 0.26 * ringAlpha),
            emissive: 0.90
        )

        let lineWidth = noteHalfWidth * (1.56 + 0.80 * t) * visualXScale
        let scanAlpha = max(0, fade - 0.18 * t)
        quad(
            &vertices,
            x: origin.x - lineWidth,
            y: origin.y - 0.004,
            w: lineWidth * 2,
            h: 0.008,
            color: SIMD4(1, 1, 1, 0.42 * scanAlpha),
            emissive: 1.15
        )
        quad(
            &vertices,
            x: origin.x - lineWidth * 0.70,
            y: origin.y + 0.028 + 0.020 * t,
            w: lineWidth * 1.40,
            h: 0.004,
            color: SIMD4(color.x, color.y, color.z, 0.30 * scanAlpha),
            emissive: 0.80
        )
        quad(
            &vertices,
            x: origin.x - lineWidth * 0.46,
            y: origin.y - 0.034 - 0.012 * t,
            w: lineWidth * 0.92,
            h: 0.004,
            color: SIMD4(1, 1, 1, 0.24 * scanAlpha),
            emissive: 0.80
        )
    }

    private func drawHitReceptor(
        centerFrac: Float,
        color: SIMD3<Float>,
        fade: Float,
        fastFlash: Float,
        vertices: inout [RhythmVertex]
    ) {
        let alpha = max(0, min(1, fade * fade * 0.78 + fastFlash * 0.34))
        guard alpha > 0.004 else { return }

        let halfFrac = beatNoteHalfFrac
        let halfP = stageDiamondHalfP(centerP: 0, halfFrac: halfFrac)
        let coreHalfFrac = halfFrac * 0.34
        let coreP = halfP * 0.10
        let coreHalfP = stageDiamondHalfP(centerP: coreP, halfFrac: coreHalfFrac) * 1.18

        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: 0,
            halfFrac: halfFrac * 1.14, halfP: halfP * 1.14,
            topColor: SIMD4(color.x, color.y, color.z, 0.12 * alpha),
            bottomColor: SIMD4(color.x, color.y, color.z, 0.06 * alpha),
            emissive: 0.45
        )
        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: 0,
            halfFrac: halfFrac, halfP: halfP,
            topColor: SIMD4(1, 0.92, 0.48, 0.40 * alpha),
            bottomColor: SIMD4(color.x, color.y, color.z, 0.34 * alpha),
            emissive: 0.90
        )
        stageDiamond(
            &vertices,
            centerFrac: centerFrac, p: coreP,
            halfFrac: coreHalfFrac, halfP: coreHalfP,
            topColor: SIMD4(1, 1, 1, 0.82 * alpha),
            bottomColor: SIMD4(1, 0.90, 0.58, 0.58 * alpha),
            emissive: 1.35
        )
    }

    private func hitParticles(_ instances: inout [RhythmParticleInstance], effect: RhythmEffect, t: Float) {
        let life = t / 0.55
        guard life < 1 else { return }
        let base = color(for: effect.type, alpha: 1)
        let centerFrac = -1 + (Float(effect.lane) + 0.5) * Stage.laneFracWidth
        let origin = project(frac: centerFrac, p: 0)
        let seed = UInt32(truncatingIfNeeded: effect.lane &+ Int(effect.startTime * 1000))
        for index in 0..<min(22, quality.maxParticlesPerHit) {
            // Deterministic pseudo-random spray derived from the effect identity,
            // so no extra per-particle state needs to live in the session.
            var h = seed &+ UInt32(index) &* 668_265_263
            h = (h ^ (h >> 13)) &* 1_274_126_177
            h = h ^ (h >> 16)
            let r0 = Float(h & 0xFFFF) / 65_535
            let r1 = Float((h >> 16) & 0xFFFF) / 65_535
            let angle = Float.pi * (0.10 + 0.80 * r0)
            let speed = 0.36 + 0.86 * r1
            let dist = speed * life * 0.44
            let px = origin.x + cos(angle) * dist * visualXScale
            let py = origin.y + sin(angle) * dist - 0.12 * life * life
            let size = 0.025 * (1 - life * 0.72) * (0.68 + 0.62 * r1)
            let whiten = 0.45 * (1 - life)
            let sparkColor = SIMD4<Float>(
                base.x + (1 - base.x) * whiten,
                base.y + (1 - base.y) * whiten,
                base.z + (1 - base.z) * whiten,
                (1 - life) * 0.95
            )
            instances.append(
                RhythmParticleInstance(
                    center: SIMD2(px, py),
                    halfSize: SIMD2(size * 0.62 * visualXScale, size),
                    color: sparkColor,
                    emissive: 1.00,
                    rotation: (r0 - 0.5) * 0.72
                )
            )
        }
    }

    private func hitHologramColor(for judgement: JudgementType) -> SIMD3<Float> {
        switch judgement {
        case .perfect: return SIMD3<Float>(1.00, 0.88, 0.28)
        case .great: return SIMD3<Float>(0.35, 1.00, 0.66)
        case .good, .okay: return SIMD3<Float>(0.38, 0.78, 1.00)
        case .miss: return SIMD3<Float>(0.62, 0.62, 0.68)
        }
    }

    private enum NoteStyle {
        case tap
        case accent
        case holdHead
        case holdTail
        case holdActive
    }

    private struct NotePalette {
        let bodyTop: SIMD3<Float>
        let bodyBottom: SIMD3<Float>
        let border: SIMD3<Float>
        let emissive: Float
    }

    private func notePalette(for style: NoteStyle, tint: SIMD3<Float>, fade: Float) -> NotePalette {
        let readableTint = liftedColor(tint, minimumBrightness: 0.48)
        let styleColor: SIMD3<Float>
        let emissive: Float

        switch style {
        case .tap:
            styleColor = mix(readableTint, SIMD3<Float>(0.36, 0.78, 1.00), amount: 0.24)
            emissive = 0.50
        case .accent:
            styleColor = mix(readableTint, SIMD3<Float>(1.00, 0.42, 0.86), amount: 0.28)
            emissive = 0.62
        case .holdHead, .holdTail:
            styleColor = mix(readableTint, SIMD3<Float>(0.38, 1.00, 0.66), amount: 0.22)
            emissive = 0.48
        case .holdActive:
            styleColor = mix(readableTint, SIMD3<Float>(0.70, 1.00, 0.84), amount: 0.30)
            emissive = 0.72
        }

        return NotePalette(
            bodyTop: lighten(styleColor, amount: style == .accent ? 0.30 : 0.24),
            bodyBottom: darken(styleColor, amount: style == .tap ? 0.24 : 0.18),
            border: darken(styleColor, amount: 0.58),
            emissive: emissive * fade
        )
    }

    private func liftedColor(_ color: SIMD3<Float>, minimumBrightness: Float) -> SIMD3<Float> {
        let brightness = max(color.x, max(color.y, color.z))
        guard brightness < minimumBrightness else { return color }
        let boost = brightness < 0.01 ? 1 : minimumBrightness / brightness
        return brightness < 0.01 ? SIMD3<Float>(0.45, 0.55, 1.0) : clampColor(color * boost)
    }

    private func mix(_ lhs: SIMD3<Float>, _ rhs: SIMD3<Float>, amount: Float) -> SIMD3<Float> {
        lhs * (1 - amount) + rhs * amount
    }

    private func lighten(_ color: SIMD3<Float>, amount: Float) -> SIMD3<Float> {
        clampColor(mix(color, SIMD3<Float>(1, 1, 1), amount: amount))
    }

    private func darken(_ color: SIMD3<Float>, amount: Float) -> SIMD3<Float> {
        clampColor(color * (1 - amount))
    }

    private func clampColor(_ color: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3<Float>(
            max(0, min(1, color.x)),
            max(0, min(1, color.y)),
            max(0, min(1, color.z))
        )
    }

    /// Faceted note gem: glow shell + dark rim + colored face + bright core,
    /// projected as a tile on the highway plane.
    private func noteGemInstance(
        _ instances: inout [RhythmDiamondInstance],
        centerFrac: Float,
        p: Float,
        style: NoteStyle,
        fade: Float,
        tint: SIMD3<Float>,
        swipeDirection: SwipeDirection = .none
    ) {
        guard fade > 0.01 else { return }
        let noteGlow = RhythmVisualTuning.noteEmissiveScale
        let centerP = max(Stage.bottomP, min(1, p))
        let halfFrac = beatNoteHalfFrac
        let halfP = stageDiamondHalfP(centerP: centerP, halfFrac: halfFrac)

        let palette = notePalette(for: style, tint: tint, fade: fade)
        let bodyTop = SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, fade)
        let bodyBottom = SIMD4(palette.bodyBottom.x, palette.bodyBottom.y, palette.bodyBottom.z, fade)
        let border = SIMD4(palette.border.x, palette.border.y, palette.border.z, fade)

        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: centerP - halfP * 0.08,
            halfFrac: halfFrac * 1.08,
            halfP: halfP * 0.94,
            topColor: SIMD4(0, 0, 0, fade * 0.08),
            bottomColor: SIMD4(0, 0, 0, fade * 0.18)
        )
        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: centerP,
            halfFrac: halfFrac * RhythmVisualTuning.noteBorderScale,
            halfP: halfP * RhythmVisualTuning.noteBorderScale,
            topColor: border,
            bottomColor: border
        )
        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: centerP,
            halfFrac: halfFrac,
            halfP: halfP,
            topColor: bodyTop,
            bottomColor: bodyBottom,
            emissive: palette.emissive * noteGlow
        )

        let coreP = centerP + halfP * 0.10
        let coreHalfFrac = halfFrac * 0.34
        let coreHalfP = stageDiamondHalfP(centerP: coreP, halfFrac: coreHalfFrac) * 1.18
        let shadeP = centerP - halfP * 0.18
        let shadeHalfFrac = halfFrac * 0.26
        let shadeHalfP = stageDiamondHalfP(centerP: shadeP, halfFrac: shadeHalfFrac)
        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: coreP,
            halfFrac: coreHalfFrac,
            halfP: coreHalfP,
            topColor: SIMD4(1, 1, 1, fade * 0.98),
            bottomColor: SIMD4(1, 1, 1, fade * 0.58),
            emissive: 1.35 * noteGlow
        )
        appendStageDiamondInstance(
            &instances,
            centerFrac: centerFrac,
            p: shadeP,
            halfFrac: shadeHalfFrac,
            halfP: shadeHalfP,
            topColor: SIMD4(0, 0, 0, fade * 0.08),
            bottomColor: SIMD4(0, 0, 0, fade * 0.18)
        )
    }

    private func appendStageDiamondInstance(
        _ instances: inout [RhythmDiamondInstance],
        centerFrac: Float,
        p: Float,
        halfFrac: Float,
        halfP: Float,
        topColor: SIMD4<Float>,
        bottomColor: SIMD4<Float>,
        emissive: Float = 0
    ) {
        guard halfFrac > 0, halfP > 0 else { return }
        let centerP = max(Stage.bottomP, min(1, p))
        let topP = min(1, centerP + halfP)
        let bottomP = max(Stage.bottomP, centerP - halfP)
        let leftFrac = centerFrac - halfFrac
        let rightFrac = centerFrac + halfFrac
        instances.append(
            RhythmDiamondInstance(
                top: project(frac: centerFrac, p: topP),
                left: project(frac: leftFrac, p: centerP),
                right: project(frac: rightFrac, p: centerP),
                bottom: project(frac: centerFrac, p: bottomP),
                topColor: topColor,
                bottomColor: bottomColor,
                emissive: emissive
            )
        )
    }

    private func noteGem(
        _ vertices: inout [RhythmVertex],
        centerFrac: Float,
        p: Float,
        style: NoteStyle,
        fade: Float,
        tint: SIMD3<Float>,
        swipeDirection: SwipeDirection = .none
    ) {
        guard fade > 0.01 else { return }
        let noteGlow = RhythmVisualTuning.noteEmissiveScale
        let centerP = max(Stage.bottomP, min(1, p))
        let halfFrac = beatNoteHalfFrac
        let halfP = stageDiamondHalfP(centerP: centerP, halfFrac: halfFrac)

        let palette = notePalette(for: style, tint: tint, fade: fade)
        let bodyTop = SIMD4(palette.bodyTop.x, palette.bodyTop.y, palette.bodyTop.z, fade)
        let bodyBottom = SIMD4(palette.bodyBottom.x, palette.bodyBottom.y, palette.bodyBottom.z, fade)
        let border = SIMD4(palette.border.x, palette.border.y, palette.border.z, fade)

        stageDiamond(&vertices, centerFrac: centerFrac, p: centerP - halfP * 0.08, halfFrac: halfFrac * 1.08, halfP: halfP * 0.94, topColor: SIMD4(0, 0, 0, fade * 0.08), bottomColor: SIMD4(0, 0, 0, fade * 0.18))
        stageDiamond(&vertices, centerFrac: centerFrac, p: centerP, halfFrac: halfFrac * RhythmVisualTuning.noteBorderScale, halfP: halfP * RhythmVisualTuning.noteBorderScale, topColor: border, bottomColor: border)
        stageDiamond(&vertices, centerFrac: centerFrac, p: centerP, halfFrac: halfFrac, halfP: halfP, topColor: bodyTop, bottomColor: bodyBottom, emissive: palette.emissive * noteGlow)
        let coreP = centerP + halfP * 0.10
        let coreHalfFrac = halfFrac * 0.34
        let coreHalfP = stageDiamondHalfP(centerP: coreP, halfFrac: coreHalfFrac) * 1.18
        let shadeP = centerP - halfP * 0.18
        let shadeHalfFrac = halfFrac * 0.26
        let shadeHalfP = stageDiamondHalfP(centerP: shadeP, halfFrac: shadeHalfFrac)
        stageDiamond(&vertices, centerFrac: centerFrac, p: coreP, halfFrac: coreHalfFrac, halfP: coreHalfP, topColor: SIMD4(1, 1, 1, fade * 0.98), bottomColor: SIMD4(1, 1, 1, fade * 0.58), emissive: 1.35 * noteGlow)
        stageDiamond(&vertices, centerFrac: centerFrac, p: shadeP, halfFrac: shadeHalfFrac, halfP: shadeHalfP, topColor: SIMD4(0, 0, 0, fade * 0.08), bottomColor: SIMD4(0, 0, 0, fade * 0.18))
        if style == .accent {
            drawSwipeMarker(&vertices, centerFrac: centerFrac, p: centerP, halfFrac: halfFrac, halfP: halfP, direction: swipeDirection, fade: fade)
        }
    }

    private func drawSwipeMarker(
        _ vertices: inout [RhythmVertex],
        centerFrac: Float,
        p: Float,
        halfFrac: Float,
        halfP: Float,
        direction: SwipeDirection,
        fade: Float
    ) {
        let center = project(frac: centerFrac, p: p)
        let xHalf = abs(project(frac: centerFrac + halfFrac * 0.45, p: p).x - center.x)
        let yHalf = abs(project(frac: centerFrac, p: p + halfP * 0.56).y - center.y)
        let marker = SIMD4<Float>(1, 1, 1, RhythmVisualTuning.swipeMarkerAlpha * fade)
        let shadow = SIMD4<Float>(0.18, 0.02, 0.22, 0.42 * fade)
        let noteGlow = RhythmVisualTuning.noteEmissiveScale

        func markerTriangle(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, color: SIMD4<Float>) {
            triangle(&vertices, a: a, b: b, c: c, color: color, emissive: color.w > 0.5 ? 0.95 * noteGlow : 0)
        }

        switch direction {
        case .left:
            markerTriangle(
                SIMD2(center.x - xHalf * 0.95, center.y),
                SIMD2(center.x + xHalf * 0.32, center.y + yHalf * 0.76),
                SIMD2(center.x + xHalf * 0.32, center.y - yHalf * 0.76),
                color: shadow
            )
            markerTriangle(
                SIMD2(center.x - xHalf * 0.78, center.y),
                SIMD2(center.x + xHalf * 0.22, center.y + yHalf * 0.58),
                SIMD2(center.x + xHalf * 0.22, center.y - yHalf * 0.58),
                color: marker
            )
        case .right:
            markerTriangle(
                SIMD2(center.x + xHalf * 0.95, center.y),
                SIMD2(center.x - xHalf * 0.32, center.y + yHalf * 0.76),
                SIMD2(center.x - xHalf * 0.32, center.y - yHalf * 0.76),
                color: shadow
            )
            markerTriangle(
                SIMD2(center.x + xHalf * 0.78, center.y),
                SIMD2(center.x - xHalf * 0.22, center.y + yHalf * 0.58),
                SIMD2(center.x - xHalf * 0.22, center.y - yHalf * 0.58),
                color: marker
            )
        case .up:
            markerTriangle(
                SIMD2(center.x, center.y + yHalf * 0.95),
                SIMD2(center.x - xHalf * 0.82, center.y - yHalf * 0.22),
                SIMD2(center.x + xHalf * 0.82, center.y - yHalf * 0.22),
                color: shadow
            )
            markerTriangle(
                SIMD2(center.x, center.y + yHalf * 0.76),
                SIMD2(center.x - xHalf * 0.62, center.y - yHalf * 0.16),
                SIMD2(center.x + xHalf * 0.62, center.y - yHalf * 0.16),
                color: marker
            )
        case .down:
            markerTriangle(
                SIMD2(center.x, center.y - yHalf * 0.95),
                SIMD2(center.x - xHalf * 0.82, center.y + yHalf * 0.22),
                SIMD2(center.x + xHalf * 0.82, center.y + yHalf * 0.22),
                color: shadow
            )
            markerTriangle(
                SIMD2(center.x, center.y - yHalf * 0.76),
                SIMD2(center.x - xHalf * 0.62, center.y + yHalf * 0.16),
                SIMD2(center.x + xHalf * 0.62, center.y + yHalf * 0.16),
                color: marker
            )
        case .none:
            quad(
                &vertices,
                x: center.x - xHalf * 0.62,
                y: center.y - yHalf * 0.10,
                w: xHalf * 1.24,
                h: yHalf * 0.20,
                color: marker,
                emissive: 0.95
            )
        }
    }

    /// Horizontal capsule (rounded-ended bar) with a vertical color gradient.
    private func capsule(_ vertices: inout [RhythmVertex], cx: Float, cy: Float, halfWidth: Float, halfHeight: Float, topColor: SIMD4<Float>, bottomColor: SIMD4<Float>, emissive: Float = 0) {
        guard halfWidth > 0, halfHeight > 0 else { return }
        let straightHalf = max(0, halfWidth - halfHeight)
        quadCorners(
            &vertices,
            bl: SIMD2(cx - straightHalf, cy - halfHeight),
            br: SIMD2(cx + straightHalf, cy - halfHeight),
            tl: SIMD2(cx - straightHalf, cy + halfHeight),
            tr: SIMD2(cx + straightHalf, cy + halfHeight),
            colorBL: bottomColor, colorBR: bottomColor, colorTL: topColor, colorTR: topColor,
            emissive: emissive
        )
        // Rounded end caps as half-disc fans.
        let segments = 8
        for side in [Float(-1), Float(1)] {
            let endX = cx + side * straightHalf
            // Left cap sweeps pi/2 -> 3pi/2, right cap -pi/2 -> pi/2.
            let startAngle = side < 0 ? Float.pi / 2 : -Float.pi / 2
            for index in 0..<segments {
                let a0 = startAngle + Float(index) / Float(segments) * Float.pi
                let a1 = startAngle + Float(index + 1) / Float(segments) * Float.pi
                let midColor = SIMD4<Float>(
                    (topColor.x + bottomColor.x) * 0.5,
                    (topColor.y + bottomColor.y) * 0.5,
                    (topColor.z + bottomColor.z) * 0.5,
                    (topColor.w + bottomColor.w) * 0.5
                )
                let c0 = sin(a0) > 0 ? topColor : bottomColor
                let c1 = sin(a1) > 0 ? topColor : bottomColor
                vertices.append(RhythmVertex(position: SIMD2(endX, cy), color: midColor, emissive: emissive))
                vertices.append(RhythmVertex(position: SIMD2(endX + cos(a0) * halfHeight, cy + sin(a0) * halfHeight), color: c0, emissive: emissive))
                vertices.append(RhythmVertex(position: SIMD2(endX + cos(a1) * halfHeight, cy + sin(a1) * halfHeight), color: c1, emissive: emissive))
            }
        }
    }

    private func diamond(_ vertices: inout [RhythmVertex], cx: Float, cy: Float, radius: Float, color: SIMD4<Float>, emissive: Float = 0) {
        let top = RhythmVertex(position: SIMD2(cx, cy + radius), color: color, emissive: emissive)
        let bottom = RhythmVertex(position: SIMD2(cx, cy - radius), color: color, emissive: emissive)
        let halfWidth = radius * 0.62 * visualXScale
        let left = RhythmVertex(position: SIMD2(cx - halfWidth, cy), color: color, emissive: emissive)
        let right = RhythmVertex(position: SIMD2(cx + halfWidth, cy), color: color, emissive: emissive)
        vertices.append(top)
        vertices.append(left)
        vertices.append(right)
        vertices.append(bottom)
        vertices.append(right)
        vertices.append(left)
    }

    private func gemDiamond(_ vertices: inout [RhythmVertex], cx: Float, cy: Float, halfWidth: Float, halfHeight: Float, topColor: SIMD4<Float>, bottomColor: SIMD4<Float>, emissive: Float = 0) {
        guard halfWidth > 0, halfHeight > 0 else { return }
        let scaledHalfWidth = halfWidth * visualXScale
        let midColor = SIMD4<Float>(
            (topColor.x + bottomColor.x) * 0.5,
            (topColor.y + bottomColor.y) * 0.5,
            (topColor.z + bottomColor.z) * 0.5,
            (topColor.w + bottomColor.w) * 0.5
        )
        let top = RhythmVertex(position: SIMD2(cx, cy + halfHeight), color: topColor, emissive: emissive)
        let bottom = RhythmVertex(position: SIMD2(cx, cy - halfHeight), color: bottomColor, emissive: emissive)
        let left = RhythmVertex(position: SIMD2(cx - scaledHalfWidth, cy), color: midColor, emissive: emissive)
        let right = RhythmVertex(position: SIMD2(cx + scaledHalfWidth, cy), color: midColor, emissive: emissive)
        vertices.append(top)
        vertices.append(left)
        vertices.append(right)
        vertices.append(bottom)
        vertices.append(right)
        vertices.append(left)
    }

    private func stageDiamondHalfP(centerP: Float, halfFrac: Float) -> Float {
        let safeP = max(Stage.bottomP, min(1, centerP))
        let scale = perspectiveScale(safeP)
        let xHalfClip = halfFrac * Stage.bottomHalfWidth * scale * highwayXScale
        let desiredYHalf = xHalfClip * max(0.1, viewportAspect) * 0.62
        let depthDenominator = 1 + Stage.depth * max(safeP, Stage.bottomP)
        let norm = Stage.depth / (1 + Stage.depth)
        let dyDP = (Stage.topY - Stage.hitY) * Stage.depth / (norm * depthDenominator * depthDenominator)
        return min(0.14, max(0.006, desiredYHalf / max(0.001, dyDP)))
    }

    private func stageDiamond(_ vertices: inout [RhythmVertex], centerFrac: Float, p: Float, halfFrac: Float, halfP: Float, topColor: SIMD4<Float>, bottomColor: SIMD4<Float>, emissive: Float = 0) {
        guard halfFrac > 0, halfP > 0 else { return }
        let centerP = max(Stage.bottomP, min(1, p))
        let topP = min(1, centerP + halfP)
        let bottomP = max(Stage.bottomP, centerP - halfP)
        let midColor = SIMD4<Float>(
            (topColor.x + bottomColor.x) * 0.5,
            (topColor.y + bottomColor.y) * 0.5,
            (topColor.z + bottomColor.z) * 0.5,
            (topColor.w + bottomColor.w) * 0.5
        )
        let top = RhythmVertex(position: project(frac: centerFrac, p: topP), color: topColor, emissive: emissive)
        let bottom = RhythmVertex(position: project(frac: centerFrac, p: bottomP), color: bottomColor, emissive: emissive)
        let left = RhythmVertex(position: project(frac: centerFrac - halfFrac, p: centerP), color: midColor, emissive: emissive)
        let right = RhythmVertex(position: project(frac: centerFrac + halfFrac, p: centerP), color: midColor, emissive: emissive)
        vertices.append(top)
        vertices.append(left)
        vertices.append(right)
        vertices.append(bottom)
        vertices.append(right)
        vertices.append(left)
    }

    /// Quad in highway space: lateral fractions + track distances, projected.
    private func stageQuad(_ vertices: inout [RhythmVertex], fracLeft: Float, fracRight: Float, pBottom: Float, pTop: Float, colorBottom: SIMD4<Float>, colorTop: SIMD4<Float>, emissive: Float = 0) {
        stageQuadCorners(
            &vertices,
            fracLeft: fracLeft, fracRight: fracRight, pBottom: pBottom, pTop: pTop,
            colorBL: colorBottom, colorBR: colorBottom, colorTL: colorTop, colorTR: colorTop,
            emissive: emissive
        )
    }

    private func stageQuadCorners(_ vertices: inout [RhythmVertex], fracLeft: Float, fracRight: Float, pBottom: Float, pTop: Float, colorBL: SIMD4<Float>, colorBR: SIMD4<Float>, colorTL: SIMD4<Float>, colorTR: SIMD4<Float>, emissive: Float = 0) {
        quadCorners(
            &vertices,
            bl: project(frac: fracLeft, p: pBottom),
            br: project(frac: fracRight, p: pBottom),
            tl: project(frac: fracLeft, p: pTop),
            tr: project(frac: fracRight, p: pTop),
            colorBL: colorBL, colorBR: colorBR, colorTL: colorTL, colorTR: colorTR,
            emissive: emissive
        )
    }

    private func quadCorners(_ vertices: inout [RhythmVertex], bl: SIMD2<Float>, br: SIMD2<Float>, tl: SIMD2<Float>, tr: SIMD2<Float>, colorBL: SIMD4<Float>, colorBR: SIMD4<Float>, colorTL: SIMD4<Float>, colorTR: SIMD4<Float>, emissive: Float = 0) {
        let a = RhythmVertex(position: bl, color: colorBL, emissive: emissive)
        let b = RhythmVertex(position: br, color: colorBR, emissive: emissive)
        let c = RhythmVertex(position: tl, color: colorTL, emissive: emissive)
        let d = RhythmVertex(position: tr, color: colorTR, emissive: emissive)
        vertices.append(a)
        vertices.append(b)
        vertices.append(c)
        vertices.append(b)
        vertices.append(d)
        vertices.append(c)
    }

    private func textWidth(_ text: String, scale: Float) -> Float {
        var width: Float = 0
        for character in text.uppercased() {
            width += scale * (character == " " ? RhythmTextStyle.spaceAdvance : RhythmTextStyle.characterAdvance)
        }
        return max(0, width - scale * (RhythmTextStyle.characterAdvance - 5 * RhythmTextStyle.cellWidth))
    }

    private func drawTextCentered(_ text: String, y: Float, scale: Float, color: SIMD4<Float>, emissive: Float = 0, vertices: inout [RhythmVertex]) {
        drawText(text, x: -textWidth(text, scale: scale) / 2, y: y, scale: scale, color: color, emissive: emissive, vertices: &vertices)
    }

    private func drawTextRight(_ text: String, rightX: Float, y: Float, scale: Float, color: SIMD4<Float>, emissive: Float = 0, vertices: inout [RhythmVertex]) {
        drawText(text, x: rightX - textWidth(text, scale: scale), y: y, scale: scale, color: color, emissive: emissive, vertices: &vertices)
    }

    private func color(for judgement: JudgementType, alpha: Float) -> SIMD4<Float> {
        switch judgement {
        case .perfect: return SIMD4(1, 0.86, 0.30, alpha)
        case .great: return SIMD4(0.35, 1, 0.55, alpha)
        case .good, .okay: return SIMD4(0.40, 0.72, 1, alpha)
        case .miss: return SIMD4(0.62, 0.62, 0.68, alpha)
        }
    }

    private func judgementText(_ judgement: JudgementType) -> String {
        switch judgement {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .good, .okay: return "GOOD"
        case .miss: return "MISS"
        }
    }

    private func quad(_ vertices: inout [RhythmVertex], x: Float, y: Float, w: Float, h: Float, color: SIMD4<Float>, emissive: Float = 0) {
        let a = RhythmVertex(position: SIMD2(x, y), color: color, emissive: emissive)
        let b = RhythmVertex(position: SIMD2(x + w, y), color: color, emissive: emissive)
        let c = RhythmVertex(position: SIMD2(x, y + h), color: color, emissive: emissive)
        let d = RhythmVertex(position: SIMD2(x + w, y + h), color: color, emissive: emissive)
        vertices.append(a)
        vertices.append(b)
        vertices.append(c)
        vertices.append(b)
        vertices.append(d)
        vertices.append(c)
    }

    private func triangle(_ vertices: inout [RhythmVertex], a: SIMD2<Float>, b: SIMD2<Float>, c: SIMD2<Float>, color: SIMD4<Float>, emissive: Float = 0) {
        vertices.append(RhythmVertex(position: a, color: color, emissive: emissive))
        vertices.append(RhythmVertex(position: b, color: color, emissive: emissive))
        vertices.append(RhythmVertex(position: c, color: color, emissive: emissive))
    }

    private func diagonalBar(
        _ vertices: inout [RhythmVertex],
        center: SIMD2<Float>,
        halfWidth: Float,
        halfHeight: Float,
        rising: Bool,
        color: SIMD4<Float>,
        emissive: Float = 0
    ) {
        let start = SIMD2(center.x - halfWidth, center.y + (rising ? -halfHeight : halfHeight))
        let end = SIMD2(center.x + halfWidth, center.y + (rising ? halfHeight : -halfHeight))
        let direction = end - start
        let length = max(0.001, sqrt(direction.x * direction.x + direction.y * direction.y))
        let normal = SIMD2(-direction.y / length, direction.x / length) * 0.012
        quadCorners(
            &vertices,
            bl: start - normal,
            br: start + normal,
            tl: end - normal,
            tr: end + normal,
            colorBL: color,
            colorBR: color,
            colorTL: color,
            colorTR: color,
            emissive: emissive
        )
    }

    private func drawText(_ text: String, x: Float, y: Float, scale: Float, color: SIMD4<Float>, emissive: Float = 0, vertices: inout [RhythmVertex]) {
        textCache.appendText(text, x: x, y: y, scale: scale, color: color, emissive: emissive, glyphs: glyphs, vertices: &vertices, makeQuad: quad)
    }

    private let glyphs: [Character: [Int]] = [
        "0": [0b11111, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b11111],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b11110, 0b00001, 0b00001, 0b11110, 0b10000, 0b10000, 0b11111],
        "3": [0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110],
        "4": [0b10010, 0b10010, 0b10010, 0b11111, 0b00010, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b10000, 0b11110, 0b00001, 0b00001, 0b11110],
        "6": [0b01111, 0b10000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00001, 0b11110],
        "A": [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "B": [0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110],
        "C": [0b01111, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b01111],
        "D": [0b11110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b11110],
        "E": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
        "F": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000],
        "G": [0b01111, 0b10000, 0b10000, 0b10111, 0b10001, 0b10001, 0b01111],
        "I": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b11111],
        "L": [0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111],
        "M": [0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001],
        "N": [0b10001, 0b11001, 0b10101, 0b10011, 0b10001, 0b10001, 0b10001],
        "O": [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "P": [0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000],
        "R": [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
        "S": [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
        "T": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100],
        "U": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "V": [0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b01010, 0b00100],
        "W": [0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001],
        ".": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b01100, 0b01100],
        "!": [0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00000, 0b00100],
        "%": [0b11001, 0b11010, 0b00100, 0b01000, 0b10110, 0b00110, 0b00000]
    ]
}

```

## FILE: TuneTown/Services/RhythmGameService.swift

```swift
import Foundation
import Supabase

// MARK: - Rhythm Game Service
class RhythmGameService {
    static let shared = RhythmGameService()

    private init() {}

    private struct RhythmRunProbe: Decodable {
        let id: Int64
    }

    struct BeatChartResponse: Codable {
        let dropId: Int
        let trackId: String
        let trackTitle: String?
        let artistName: String?
        let albumTitle: String?
        let imageUrl: String?
        let previewUrl: String?
        let colors: Colors?
        let duration: Double?
        let beats: Beats
        let notes: [Note]?
        let retryAfterMs: Int?

        struct Colors: Codable {
            let background: String?
            let border: String?
        }

        struct Beats: Codable {
            let times: [Double]
            let count: Int
            let tempo: Double?
            let version: String
            let source: String
            let refreshedAt: String
            let wasRefreshed: Bool
            let isProcessing: Bool?
        }

        struct Note: Codable {
            let time: Double
            let lane: Int
            let type: String
            let dir: String?
            let duration: Double
        }

        enum CodingKeys: String, CodingKey {
            case dropId
            case trackId
            case trackTitle
            case artistName
            case albumTitle
            case imageUrl
            case previewUrl
            case colors
            case duration
            case beats
            case notes
            case retryAfterMs
        }
    }

    func getBeatChart(dropId: Int) async throws -> BeatChartResponse {
        print("🎵 [RhythmGameService] getBeatChart called for dropId: \(dropId)")

        struct GetChartRequest: Encodable {
            let dropId: Int
        }

        let response: BeatChartResponse = try await EdgeFunctionClient.call(
            "rhythm-game-get-chart",
            body: GetChartRequest(dropId: dropId)
        )

        print("✅ [RhythmGameService] BeatChartResponse received - processing: \(response.beats.isProcessing ?? false), beats: \(response.beats.times.count), notes: \(response.notes?.count ?? 0), source: \(response.beats.source)")
        return response
    }

    func hasPlayedRhythmGame(userId: String) async throws -> Bool {
        let runs: [RhythmRunProbe] = try await SupabaseManager.client
            .from("rhythm_game_runs")
            .select("id")
            .eq("user_id", value: userId)
            .limit(1)
            .execute()
            .value

        return !runs.isEmpty
    }

    // MARK: - Leaderboard

    struct LeaderboardEntry: Codable, Identifiable {
        let runId: Int64
        let rank: Int64
        let userId: UUID
        let username: String
        let avatarUrl: String?
        let accuracy: Double
        let score: Int
        let maxCombo: Int
        let perfectCount: Int
        let greatCount: Int
        let goodCount: Int
        let missCount: Int
        let createdAt: String

        var id: Int64 { runId }

        enum CodingKeys: String, CodingKey {
            case runId = "run_id"
            case rank
            case userId = "user_id"
            case username
            case avatarUrl = "avatar_url"
            case accuracy
            case score
            case maxCombo = "max_combo"
            case perfectCount = "perfect_count"
            case greatCount = "great_count"
            case goodCount = "good_count"
            case missCount = "miss_count"
            case createdAt = "created_at"
        }
    }

    func getLeaderboard(
        trackId: String,
        limit: Int = 100,
        bestPerUser: Bool = true
    ) async throws -> [LeaderboardEntry] {
        print("🏆 [RhythmGameService] getLeaderboard called for trackId: \(trackId), limit: \(limit), bestPerUser: \(bestPerUser)")

        // Use AnyCodable to handle mixed parameter types
        let entries: [LeaderboardEntry] = try await SupabaseManager.client
            .rpc("get_rhythm_track_leaderboard", params: [
                "p_track_id": AnyCodable(trackId),
                "p_limit": AnyCodable(limit),
                "p_best_per_user": AnyCodable(bestPerUser)
            ])
            .execute()
            .value

        print("✅ [RhythmGameService] Leaderboard fetched successfully - \(entries.count) entries")
        return entries
    }

    // MARK: - Submit Score

    // SECURITY FIX 2: Replay event structure for backend verification
    struct ReplayEvent: Codable {
        let noteTime: Double // Expected note time in seconds
        let inputTime: Double // When user actually tapped in seconds
        let judgement: String // "perfect", "great", "good", or "miss"
        let lane: Int

        enum CodingKeys: String, CodingKey {
            case noteTime = "note_time"
            case inputTime = "input_time"
            case judgement
            case lane
        }
    }

    struct SubmitRunResponse: Codable {
        let coinsAwarded: Double
        let score: Int
        let accuracy: Double
        let noteCount: Int
        let trackId: String
        let maxCombo: Int
        let newBalance: Double?

        enum CodingKeys: String, CodingKey {
            case coinsAwarded = "coins_awarded"
            case score
            case accuracy
            case noteCount = "note_count"
            case trackId = "track_id"
            case maxCombo = "max_combo"
            case newBalance = "new_balance"
        }
    }

    private struct ErrorResponse: Codable {
        let error: String?
        let message: String?
    }

    func submitRun(
        dropId: Int,
        perfect: Int,
        great: Int,
        good: Int,
        miss: Int,
        maxCombo: Int,
        accuracy: Float,
        durationMs: Int? = nil,
        replayData: [ReplayEvent]? = nil,
        attestationKeyId: String? = nil,
        attestationAssertion: String? = nil,
        signedBodyData: Data? = nil,
        isRetry: Bool = false
    ) async throws -> SubmitRunResponse {
        let notesJudged = perfect + great + good + miss
        print("🏆 [RhythmGameService] submitRun called - dropId: \(dropId)")
        print("🏆 [RhythmGameService] Judgements - perfect: \(perfect), great: \(great), good: \(good), miss: \(miss)")
        print("🏆 [RhythmGameService] Total notes judged: \(notesJudged), maxCombo: \(maxCombo), duration: \(durationMs ?? 0)ms")

        var body: [String: AnyCodable] = [
            "drop_id": AnyCodable(dropId),
            "perfect": AnyCodable(perfect),
            "great": AnyCodable(great),
            "good": AnyCodable(good),
            "miss": AnyCodable(miss),
            "max_combo": AnyCodable(maxCombo),
            "accuracy": AnyCodable(Double(accuracy) / 100.0) // DEPRECATED: Server calculates its own, kept for backwards compatibility
        ]

        if let duration = durationMs {
            body["duration_ms"] = AnyCodable(duration)
        }

        // SECURITY FIX 2: Include replay data for backend verification
        if let replayEvents = replayData, !replayEvents.isEmpty {
            // Convert ReplayEvent array to dictionary array for JSON encoding
            let replayDataArray: [[String: AnyCodable]] = replayEvents.map { event in
                [
                    "note_time": AnyCodable(event.noteTime),
                    "input_time": AnyCodable(event.inputTime),
                    "judgement": AnyCodable(event.judgement),
                    "lane": AnyCodable(event.lane)
                ]
            }
            body["replay_data"] = AnyCodable(replayDataArray)
            print("🏆 [RhythmGameService] Including \(replayEvents.count) replay events for verification")
        }

        do {
            // APP ATTESTATION: If attestation data is provided, use custom HTTP request
            // to send exact signed bytes and headers
            if let signedData = signedBodyData, let keyId = attestationKeyId, let assertion = attestationAssertion {
                print("🔐 [RhythmGameService] Using App Attestation - sending signed body with custom request")

                // Get auth token
                let session = try await SupabaseManager.client.auth.session
                let authToken = session.accessToken

                let functionURL = SupabaseManager.url
                    .appendingPathComponent("functions/v1/rhythm-game-submit-run")
                    .absoluteString
                guard let url = URL(string: functionURL) else {
                    throw NSError(domain: "RhythmGameService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid function URL"])
                }

                // Create request
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue(SupabaseManager.anonKey, forHTTPHeaderField: "apikey")
                request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
                request.setValue(keyId, forHTTPHeaderField: "x-attest-key-id")
                request.setValue(assertion, forHTTPHeaderField: "x-attest-assertion")

                // WRAPPER PATTERN: Wrap the signed data in base64 to ensure server receives exact bytes
                // regardless of transport encoding or intermediate proxies.
                // The server will decode this, hash the inner bytes, and verify the signature.
                let base64String = signedData.base64EncodedString()
                let wrapperDict = ["raw_body_base64": base64String]
                let wrapperData = try JSONSerialization.data(withJSONObject: wrapperDict)

                request.httpBody = wrapperData // Send the wrapper

                // Make request
                let (data, urlResponse) = try await URLSession.shared.data(for: request)

                // Check HTTP status
                if let httpResponse = urlResponse as? HTTPURLResponse {
                    if httpResponse.statusCode != 200 {
                        // Parse error response to check for recoverable attestation key drift.
                        if let errorData = try? JSONDecoder().decode(ErrorResponse.self, from: data),
                           isRecoverableDeviceKeyError(errorData) {

                            // Prevent infinite retry loops
                            if isRetry {
                                print("❌ [RhythmGameService] Device registration failed on retry - giving up")
                                throw NSError(domain: "RhythmGameService", code: httpResponse.statusCode, userInfo: [
                                    NSLocalizedDescriptionKey: "Device registration failed after retry. Please restart the app."
                                ])
                            }

                            print("⚠️ [RhythmGameService] Device key rejected - clearing stale key and re-registering")

                            // Clear the stale key from UserDefaults
                            UserDefaults.standard.removeObject(forKey: "TuneTown_Attestation_KeyID")

                            // Get current user ID for re-registration
                            let session = try await SupabaseManager.client.auth.session
                            let userId = session.user.id.uuidString

                            // Re-register device
                            do {
                                try await AttestationService.shared.registerDevice(userId: userId)
                                print("✅ [RhythmGameService] Device re-registered successfully - retrying submission")

                                // Re-sign the request body with the new key
                                let (newKeyId, newAssertion, newSignedBodyData) = try await AttestationService.shared.signRequest(body: body)

                                // Retry the submission with new attestation
                                return try await submitRun(
                                    dropId: dropId,
                                    perfect: perfect,
                                    great: great,
                                    good: good,
                                    miss: miss,
                                    maxCombo: maxCombo,
                                    accuracy: accuracy,
                                    durationMs: durationMs,
                                    replayData: replayData,
                                    attestationKeyId: newKeyId,
                                    attestationAssertion: newAssertion,
                                    signedBodyData: newSignedBodyData,
                                    isRetry: true
                                )
                            } catch {
                                print("❌ [RhythmGameService] Failed to re-register device: \(error)")
                                throw NSError(domain: "RhythmGameService", code: httpResponse.statusCode, userInfo: [
                                    NSLocalizedDescriptionKey: "Device registration failed. Please restart the app."
                                ])
                            }
                        }

                        // For other errors, preserve the server's rejection reason.
                        let serverErrorMessage = serverErrorMessage(from: data) ?? "HTTP error: \(httpResponse.statusCode)"
                        if let errorMessage = String(data: data, encoding: .utf8) {
                            print("❌ [RhythmGameService] HTTP error \(httpResponse.statusCode): \(errorMessage)")
                        }
                        throw NSError(domain: "RhythmGameService", code: httpResponse.statusCode, userInfo: [
                            NSLocalizedDescriptionKey: serverErrorMessage
                        ])
                    }
                }

                // Decode response
                // Note: SubmitRunResponse uses explicit CodingKeys for all fields
                // We should NOT use .convertFromSnakeCase when we have explicit CodingKeys
                // as it can cause conflicts
                let decoder = JSONDecoder()

                // Log raw response for debugging
                if let responseString = String(data: data, encoding: .utf8) {
                    print("🔍 [RhythmGameService] Raw response: \(responseString)")
                    print("🔍 [RhythmGameService] Response data length: \(data.count) bytes")

                    // Try to parse as JSON to verify it's valid
                    if let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        print("🔍 [RhythmGameService] Parsed JSON keys: \(jsonObject.keys.sorted())")
                        if let coinsAwardedValue = jsonObject["coins_awarded"] {
                            print("🔍 [RhythmGameService] coins_awarded value in JSON: \(coinsAwardedValue) (type: \(type(of: coinsAwardedValue)))")
                        } else {
                            print("❌ [RhythmGameService] coins_awarded NOT found in parsed JSON!")
                        }
                    }
                }

                do {
                    let response = try decoder.decode(SubmitRunResponse.self, from: data)
                    print("✅ [RhythmGameService] Score submitted successfully with App Attestation - coinsAwarded: \(response.coinsAwarded), score: \(response.score)")
                    return response
                } catch let decodingError as DecodingError {
                    print("❌ [RhythmGameService] Decoding error: \(decodingError)")
                    if case .keyNotFound(let key, let context) = decodingError {
                        print("❌ [RhythmGameService] Key not found - key: \(key), context: \(context)")
                    }
                    if case .typeMismatch(let type, let context) = decodingError {
                        print("❌ [RhythmGameService] Type mismatch - type: \(type), context: \(context)")
                    }
                    if case .valueNotFound(let type, let context) = decodingError {
                        print("❌ [RhythmGameService] Value not found - type: \(type), context: \(context)")
                    }
                    if case .dataCorrupted(let context) = decodingError {
                        print("❌ [RhythmGameService] Data corrupted - context: \(context)")
                    }
                    throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                        NSLocalizedDescriptionKey: "Failed to decode response: \(decodingError.localizedDescription)"
                    ])
                }
            } else {
                // No attestation - call through Cloudflare proxy instead of direct Supabase
                let response: SubmitRunResponse = try await EdgeFunctionClient.call(
                    "rhythm-game-submit-run",
                    body: body
                )

                print("✅ [RhythmGameService] Score submitted successfully - coinsAwarded: \(response.coinsAwarded), score: \(response.score)")
                return response
            }
        } catch let decodingError as DecodingError {
            // Handle decoding errors - log details
            print("❌ [RhythmGameService] Decoding error: \(decodingError)")
            switch decodingError {
            case .typeMismatch(let type, let context):
                print("❌ [RhythmGameService] Type mismatch - expected: \(type), context: \(context)")
            case .valueNotFound(let type, let context):
                print("❌ [RhythmGameService] Value not found - type: \(type), context: \(context)")
            case .keyNotFound(let key, let context):
                print("❌ [RhythmGameService] Key not found - key: \(key), context: \(context)")
            case .dataCorrupted(let context):
                print("❌ [RhythmGameService] Data corrupted - context: \(context)")
            @unknown default:
                print("❌ [RhythmGameService] Unknown decoding error")
            }

            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Failed to decode response: \(decodingError.localizedDescription)"
            ])
        } catch {
            // Other errors
            print("❌ [RhythmGameService] Error submitting score: \(error)")

            if let nsError = error as NSError? {
                print("❌ [RhythmGameService] Error domain: \(nsError.domain), code: \(nsError.code)")
                print("❌ [RhythmGameService] Error userInfo: \(nsError.userInfo)")
            }

            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Score submission failed. Notes judged: \(notesJudged). Error: \(error.localizedDescription)",
                NSUnderlyingErrorKey: error
            ])
        }
    }

    private func isRecoverableDeviceKeyError(_ error: ErrorResponse) -> Bool {
        let errorCode = error.error?.lowercased() ?? ""
        let message = error.message?.lowercased() ?? ""

        if errorCode == "device_not_registered" || errorCode == "device_key_invalid" {
            return true
        }

        return errorCode == "attestation_verification_failed"
            && (message.contains("device key is invalid")
                || message.contains("invalid device key")
                || message.contains("invalid key"))
    }

    private func serverErrorMessage(from data: Data) -> String? {
        if let errorData = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
            return errorData.message ?? errorData.error
        }

        return String(data: data, encoding: .utf8)
    }

    // MARK: - Deezer API

    struct DeezerTrackResponse: Codable {
        let id: Int64
        let title: String
        let preview: String?
        let error: DeezerError?

        struct DeezerError: Codable {
            let type: String
            let message: String
            let code: Int
        }
    }

    /// Fetches the preview URL for a track from the Deezer API using ISRC
    /// First fetches ISRC from spotify_artist_tracks, then queries Deezer
    /// - Parameter trackId: The Spotify track ID
    /// - Returns: The preview URL string
    /// - Throws: An error if the API call fails or no preview is available
    func fetchDeezerPreviewUrl(trackId: String) async throws -> String {
        print("🎵 [RhythmGameService] fetchDeezerPreviewUrl called for trackId: \(trackId)")

        // First, fetch ISRC from spotify_artist_tracks
        struct TrackISRC: Codable {
            let isrc: String?

            enum CodingKeys: String, CodingKey {
                case isrc
            }
        }

        print("🎵 [RhythmGameService] Fetching ISRC from spotify_artist_tracks for trackId: \(trackId)")
        let trackISRC: TrackISRC? = try? await SupabaseManager.client
            .from("spotify_artist_tracks")
            .select("isrc")
            .eq("track_id", value: trackId)
            .single()
            .execute()
            .value

        guard let isrc = trackISRC?.isrc, !isrc.isEmpty else {
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "No ISRC found for this track"
            ])
        }

        print("✅ [RhythmGameService] Found ISRC: \(isrc), querying Deezer...")

        // Deezer supports ISRC search via: https://api.deezer.com/track/isrc:ISRC_CODE
        guard let url = URL(string: "https://api.deezer.com/track/isrc:\(isrc)") else {
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid ISRC code"
            ])
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "Invalid response from Deezer API"
                ])
            }

            guard httpResponse.statusCode == 200 else {
                throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "Deezer API request failed: \(httpResponse.statusCode)"
                ])
            }

            let decoder = JSONDecoder()
            let trackData = try decoder.decode(DeezerTrackResponse.self, from: data)

            if let error = trackData.error {
                throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: error.message.isEmpty ? "Track not found on Deezer" : error.message
                ])
            }

            guard let previewUrl = trackData.preview, !previewUrl.isEmpty else {
                throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "No preview available for this track on Deezer"
                ])
            }

            print("✅ [RhythmGameService] Successfully fetched Deezer preview URL: \(previewUrl)")
            return previewUrl
        } catch let decodingError as DecodingError {
            print("❌ [RhythmGameService] Failed to decode Deezer API response: \(decodingError)")
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Failed to parse Deezer API response: \(decodingError.localizedDescription)"
            ])
        } catch {
            print("❌ [RhythmGameService] Failed to fetch Deezer preview URL: \(error)")
            throw NSError(domain: "RhythmGameService", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Failed to fetch preview from Deezer: \(error.localizedDescription)"
            ])
        }
    }
}

```

## FILE: TuneTown/Views/RhythmGameLeaderboardView.swift

```swift
import SwiftUI
import Supabase

struct RhythmGameLeaderboardView: View {
    let trackId: String
    let trackTitle: String?
    let artistName: String?
    var onPlay: (() -> Void)? = nil

    @State private var entries: [RhythmGameService.LeaderboardEntry] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var bestPerUser = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isLoading {
                VStack(spacing: 20) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    Text("Loading leaderboard...")
                        .foregroundColor(.white)
                }
            } else if let error = errorMessage {
                VStack(spacing: 20) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 50))
                        .foregroundColor(.red)
                    Text("Error loading leaderboard")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    Button("Retry") {
                        Task {
                            await loadLeaderboard()
                        }
                    }
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.blue)
                    .cornerRadius(8)
                }
            } else {
                VStack(spacing: 0) {
                    VStack(spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(trackTitle ?? "Leaderboard")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)

                                Text(artistName ?? "Rhythm ranking")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.46))
                                    .lineLimit(1)
                            }

                            Spacer()

                            Text("\(entries.count)")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundColor(.white.opacity(0.58))
                                .monospacedDigit()
                        }

                        Picker("View", selection: $bestPerUser) {
                            Text("Best").tag(true)
                            Text("All Runs").tag(false)
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        .onChange(of: bestPerUser) { _ in
                            Task {
                                await loadLeaderboard()
                            }
                        }

                        // Play button (only shown in slide-in mode)
                        if let onPlay = onPlay {
                            Button(action: onPlay) {
                                HStack {
                                    Image(systemName: "play.fill")
                                    Text("Play")
                                        .fontWeight(.semibold)
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Color.white.opacity(0.14))
                                .cornerRadius(8)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color(red: 0.05, green: 0.05, blue: 0.07))

                    // Leaderboard list
                    if entries.isEmpty {
                        VStack(spacing: 20) {
                            Image(systemName: "trophy")
                                .font(.system(size: 60))
                                .foregroundColor(.gray)
                            Text("No scores yet")
                                .font(.headline)
                                .foregroundColor(.white)
                            Text("Be the first to set a score!")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(entries) { entry in
                                    LeaderboardRow(entry: entry)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                        }
                    }
                }
            }
        }
        .onAppear {
            Task {
                await loadLeaderboard()
            }
        }
    }

    private func loadLeaderboard() async {
        isLoading = true
        errorMessage = nil

        do {
            let leaderboard = try await RhythmGameService.shared.getLeaderboard(
                trackId: trackId,
                limit: 100,
                bestPerUser: bestPerUser
            )

            await MainActor.run {
                entries = leaderboard
                isLoading = false
            }
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                isLoading = false
            }
        }
    }
}

struct LeaderboardRow: View {
    let entry: RhythmGameService.LeaderboardEntry

    private var noteCount: Int {
        entry.perfectCount + entry.greatCount + entry.goodCount + entry.missCount
    }

    var body: some View {
        HStack(spacing: 10) {
            Text("\(entry.rank)")
                .font(.system(size: 15, weight: .black, design: .rounded))
                .foregroundColor(rankColor(entry.rank))
                .monospacedDigit()
                .frame(width: 30, alignment: .center)

            avatar

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.username)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    judgementText("P", entry.perfectCount, Color(red: 1, green: 0.82, blue: 0.28))
                    judgementText("G", entry.greatCount, Color(red: 0.43, green: 1, blue: 0.60))
                    judgementText("OK", entry.goodCount, Color(red: 0.48, green: 0.76, blue: 1))
                    judgementText("M", entry.missCount, Color.white.opacity(0.48))
                }
                .lineLimit(1)

                Text("x\(entry.maxCombo) combo  •  \(noteCount) notes")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.38))
                    .lineLimit(1)
                    .monospacedDigit()
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 4) {
                Text("\(entry.score)")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(String(format: "%.2f%%", entry.accuracy * 100))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
                    .monospacedDigit()
            }
            .frame(width: 92, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(rowBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(rankColor(entry.rank).opacity(entry.rank <= 3 ? 0.55 : 0.12), lineWidth: 1)
                )
        )
    }

    @ViewBuilder
    private var avatar: some View {
        if let avatarUrl = entry.avatarUrl, let url = URL(string: avatarUrl) {
            AsyncImage(url: url) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.gray.opacity(0.3))
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.gray.opacity(0.3))
                .frame(width: 36, height: 36)
                .overlay(
                    Text(String(entry.username.prefix(1)).uppercased())
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                )
        }
    }

    private var rowBackground: Color {
        switch entry.rank {
        case 1: return Color(red: 0.15, green: 0.12, blue: 0.05).opacity(0.94)
        case 2: return Color.white.opacity(0.105)
        case 3: return Color(red: 0.16, green: 0.09, blue: 0.04).opacity(0.9)
        default: return Color.white.opacity(0.055)
        }
    }

    private func judgementText(_ label: String, _ count: Int, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .foregroundColor(color)
            Text("\(count)")
                .foregroundColor(.white.opacity(0.66))
                .monospacedDigit()
        }
        .font(.system(size: 10, weight: .black, design: .rounded))
    }

    private func rankColor(_ rank: Int64) -> Color {
        switch rank {
        case 1: return .yellow
        case 2: return .gray
        case 3: return Color(red: 0.8, green: 0.5, blue: 0.2) // Bronze
        default: return .white
        }
    }
}

```

## FILE: TuneTown/Views/LeaderboardSlideInView.swift

```swift
import SwiftUI

struct LeaderboardSlideInView: View {
    let drop: OpenedDrop
    let chartData: RhythmGameService.BeatChartResponse
    let onClose: () -> Void
    let onPlay: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Dimmed overlay to close
                Color.black.opacity(0.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onTapGesture {
                        onClose()
                    }

                // Leaderboard content sliding from left
                VStack(spacing: 0) {
                    // Close button at top
                    HStack {
                        Spacer()
                        Button(action: onClose) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundColor(.white)
                                .padding()
                        }
                    }
                    .background(Color.black.opacity(0.8))

                    RhythmGameLeaderboardView(
                        trackId: chartData.trackId,
                        trackTitle: chartData.trackTitle,
                        artistName: chartData.artistName,
                        onPlay: onPlay
                    )
                }
                .frame(width: min(geometry.size.width * 0.85, 400))
                .background(Color.black)
                .shadow(color: .black.opacity(0.3), radius: 10, x: 5, y: 0)
            }
        }
    }
}


```

## FILE: TuneTown/Views/RhythmGameTutorialView.swift

```swift
import SwiftUI

struct RhythmGameTutorialView: View {
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            // Dimmed background
            Color.black.opacity(0.8)
                .ignoresSafeArea()
                .onTapGesture {
                    onDismiss()
                }

            // Tutorial card
            VStack(spacing: 24) {
                // Title
                Text("How to Play")
                    .font(.title)
                    .fontWeight(.bold)
                    .foregroundColor(.white)

                // Tutorial content
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Objective
                        TutorialSection(
                            icon: "dollarsign.circle.fill",
                            iconColor: Color(red: 1.0, green: 0.84, blue: 0.0),
                            title: "Earn Coins",
                            description: "Complete songs to earn coins based on your accuracy and performance."
                        )

                        // Tap notes
                        TutorialSection(
                            icon: "hand.tap.fill",
                            iconColor: .blue,
                            title: "Tap Notes",
                            description: "Tap notes as they reach the bottom of the lane. Hit them at the right time for better accuracy!"
                        )

                        // Swipe notes
                        TutorialSection(
                            icon: "arrow.up.arrow.down",
                            iconColor: .green,
                            title: "Swipe Notes",
                            description: "Swipe in the direction shown for swipe notes. Follow the arrow direction!"
                        )

                        // Hold notes
                        TutorialSection(
                            icon: "hand.draw.fill",
                            iconColor: .purple,
                            title: "Hold Notes",
                            description: "Hold down and keep your finger on the screen for the entire duration of hold notes."
                        )

                        // Accuracy
                        TutorialSection(
                            icon: "target",
                            iconColor: .yellow,
                            title: "Accuracy Matters",
                            description: "Perfect hits earn more coins! Try to hit notes as accurately as possible for maximum rewards."
                        )
                    }
                    .padding(.horizontal, 8)
                }

                // Dismiss button
                Button(action: onDismiss) {
                    Text("Got it!")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    Color(red: 127/255, green: 108/255, blue: 255/255),
                                    Color(red: 155/255, green: 66/255, blue: 180/255)
                                ]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(12)
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(red: 0.1, green: 0.1, blue: 0.15))
                    .shadow(color: Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.3), radius: 20, x: 0, y: 10)
            )
            .padding(.horizontal, 40)
            .frame(maxHeight: UIScreen.main.bounds.height * 0.75)
        }
    }
}

struct TutorialSection: View {
    let icon: String
    let iconColor: Color
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            // Icon
            Image(systemName: icon)
                .font(.system(size: 32))
                .foregroundColor(iconColor)
                .frame(width: 50, height: 50)
                .background(iconColor.opacity(0.2))
                .clipShape(Circle())

            // Text content
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.white)

                Text(description)
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()
        }
    }
}

#Preview {
    RhythmGameTutorialView(onDismiss: {})
}

```

## FILE: TuneTown/Views/CoinRewardPopupView.swift

```swift
import SwiftUI

// MARK: - Coin Reward Popup

struct CoinRewardPopupView: View {
    // Modern Minimalist color coding: White text with colored stroke based on magnitude
    private func coinStrokeColor(for amount: Double) -> Color {
        if amount >= 100000 {
            // Vault tier (100,000+): Amethyst/Purple stroke
            return Color(red: 0xD5/255.0, green: 0x00/255.0, blue: 0xF9/255.0) // #D500F9
        } else if amount >= 10000 {
            // Bank tier (10,000+): Emerald/Mint stroke
            return Color(red: 0x00/255.0, green: 0xE6/255.0, blue: 0x76/255.0) // #00E676
        } else if amount >= 1000 {
            // Stack tier (1,000+): Gold/Yellow stroke
            return Color(red: 0xFF/255.0, green: 0xC1/255.0, blue: 0x07/255.0) // #FFC107
        } else {
            // Pocket Change tier (0-999): Black outline/shadow
            return Color.black
        }
    }

    // Helper function to create text with stroke effect
    @ViewBuilder
    private func strokedText(_ text: String, fontSize: CGFloat, amount: Double) -> some View {
        let strokeWidth: CGFloat = max(1, fontSize * 0.08) // Proportional stroke width
        ZStack {
            // Stroke layer (multiple offsets to create outline)
            ForEach([-1, 0, 1], id: \.self) { x in
                ForEach([-1, 0, 1], id: \.self) { y in
                    if x != 0 || y != 0 {
                        Text(text)
                            .font(.system(size: fontSize, weight: .bold))
                            .foregroundColor(coinStrokeColor(for: amount))
                            .offset(x: CGFloat(x) * strokeWidth, y: CGFloat(y) * strokeWidth)
                    }
                }
            }
            // White text on top
            Text(text)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundColor(.white)
        }
    }
    let coinsAwarded: Double
    let previousBalance: Double
    let newBalance: Double
    let onDismiss: () -> Void

    @State private var displayedBalance: Double
    @State private var animationProgress: Double = 0.0

    init(coinsAwarded: Double, previousBalance: Double, newBalance: Double, onDismiss: @escaping () -> Void) {
        self.coinsAwarded = coinsAwarded
        self.previousBalance = previousBalance
        self.newBalance = newBalance
        self.onDismiss = onDismiss
        _displayedBalance = State(initialValue: previousBalance)
    }

    var body: some View {
        GeometryReader { geometry in
            let isCompactLandscape = geometry.size.width > geometry.size.height && geometry.size.height < 430
            let cardWidth = min(geometry.size.width - (isCompactLandscape ? 48 : 80), isCompactLandscape ? 420 : 360)
            let cardPadding: CGFloat = isCompactLandscape ? 18 : 24
            let contentSpacing: CGFloat = isCompactLandscape ? 12 : 20
            let heroIconSize: CGFloat = isCompactLandscape ? 44 : 60
            let amountIconSize: CGFloat = isCompactLandscape ? 34 : 48
            let amountFontSize: CGFloat = isCompactLandscape ? 34 : 48
            let balanceFontSize: CGFloat = isCompactLandscape ? 20 : 24
            let balanceIconSize: CGFloat = isCompactLandscape ? 17 : 20
            let buttonVerticalPadding: CGFloat = isCompactLandscape ? 11 : 16

            ZStack {
                // Dimmed background
                Color.black.opacity(0.7)
                    .ignoresSafeArea()
                    .onTapGesture {
                        onDismiss()
                    }

                // Popup card
                VStack(spacing: contentSpacing) {
                    // Coin icon
                    AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } placeholder: {
                        Image(systemName: "dollarsign.circle.fill")
                            .resizable()
                            .foregroundColor(coinStrokeColor(for: coinsAwarded))
                    }
                    .frame(width: heroIconSize, height: heroIconSize)
                    .scaleEffect(1.0 + animationProgress * 0.2)
                    .animation(.easeInOut(duration: 0.3).repeatCount(3, autoreverses: true), value: animationProgress)

                    // Title
                    Text("Coins Earned!")
                        .font(isCompactLandscape ? .headline : .title2)
                        .fontWeight(.bold)
                        .foregroundColor(.white)

                    // Coins awarded
                    HStack(spacing: 8) {
                        AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                        } placeholder: {
                            Image(systemName: "dollarsign.circle.fill")
                                .resizable()
                                .foregroundColor(coinStrokeColor(for: coinsAwarded))
                        }
                        .frame(width: amountIconSize, height: amountIconSize)

                        strokedText("+\(String(format: "%.2f", coinsAwarded))", fontSize: amountFontSize, amount: coinsAwarded)
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                    }

                    // Balance animation
                    VStack(spacing: isCompactLandscape ? 5 : 8) {
                        Text("Balance")
                            .font(.caption)
                            .foregroundColor(.gray)

                        HStack(spacing: 4) {
                            strokedText("\(String(format: "%.2f", displayedBalance))", fontSize: balanceFontSize, amount: displayedBalance)
                                .contentTransition(.numericText())
                                .lineLimit(1)
                                .minimumScaleFactor(0.74)

                            AsyncImage(url: Bundle.main.url(forResource: "currency-icon", withExtension: "png")) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                            } placeholder: {
                                Image(systemName: "dollarsign.circle.fill")
                                    .resizable()
                                    .foregroundColor(coinStrokeColor(for: displayedBalance))
                            }
                            .frame(width: balanceIconSize, height: balanceIconSize)
                        }
                    }

                    // Dismiss button
                    Button(action: onDismiss) {
                        Text("Continue")
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, buttonVerticalPadding)
                            .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                            .cornerRadius(12)
                    }
                }
                .padding(cardPadding)
                .frame(width: max(280, cardWidth))
                .background(
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color(red: 0.1, green: 0.1, blue: 0.15))
                        .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
                )
            }
        }
        .onAppear {
            // Start coin animation
            withAnimation(.easeInOut(duration: 0.3)) {
                animationProgress = 1.0
            }

            // Animate balance update
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                withAnimation(.easeOut(duration: 1.0)) {
                    displayedBalance = newBalance
                }
            }
        }
    }
}

```

# Backend Rhythm Game Implementation

## FILE: tune64/supabase/functions/rhythm-game-get-chart/index.ts

```ts
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, SupabaseClient } from "jsr:@supabase/supabase-js@2";

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};

type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[];

interface GetChartRequestBody {
  drop_id?: number;
  isrc?: string;
  force_refresh?: boolean;
}

interface DropRecord {
  id: number;
  spotify_track_id: string;
  track_name: string | null;
  artist_name: string | null;
  album_name: string | null;
  image_url: string | null;
  source_data: Json;
}

interface TrackMetadata {
  track_id: string;
  title: string | null;
  album_title: string | null;
  preview_url: string | null;
  cover_url: string | null;
  background_color: string | null;
  border_color: string | null;
  duration: number | null;
}

interface BeatRow {
  track_id: string;
  beat_times: Json;
  tempo: number | null;
  beat_version: string;
  source: string;
  beat_count: number;
  notes: Json | null;
  last_fetched_at: string;
  processing_status?: string | null;
  runpod_job_id?: string | null;
  generation_requested_at?: string | null;
  generation_error?: string | null;
}

interface Note {
  time: number;
  lane: number;
  type: "tap" | "hold" | "swipe";
  dir: "up" | "down" | "left" | "right" | null;
  duration: number;
}

interface BeatPayload {
  beatTimes: number[];
  tempo?: number;
  notes?: Note[];
  analysisMs?: number;
}

interface SanitizedBeatPayload {
  beatTimes: number[];
  tempo: number | null;
  notes: Note[] | null;
  analysisMs: number | null;
}

interface RunpodJobResponse {
  id?: string;
  status?: string;
  output?: unknown;
  error?: unknown;
}

interface DeezerTrackResponse {
  preview?: unknown;
  error?: unknown;
}

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const RUNPOD_API_KEY = Deno.env.get("RUNPOD_API_KEY") ?? "";
const RUNPOD_ENDPOINT_ID = Deno.env.get("RUNPOD_ENDPOINT_ID") ?? "";
const RUNPOD_API_BASE_URL = Deno.env.get("RUNPOD_API_BASE_URL") ?? "https://api.runpod.ai/v2";
const RUNPOD_WEBHOOK_SECRET = Deno.env.get("RUNPOD_WEBHOOK_SECRET") ?? "";
const RUNPOD_CALLBACK_URL = Deno.env.get("RUNPOD_CALLBACK_URL") ?? "";

const CURRENT_BEAT_SOURCE = Deno.env.get("BEAT_SOURCE") ?? "mapperatorinator-runpod";
const MAX_CACHE_AGE_MS = 1000 * 60 * 60 * 24 * 30; // 30 days
const BEAT_ROW_SELECT = "track_id, beat_times, tempo, beat_version, source, beat_count, notes, last_fetched_at, processing_status, runpod_job_id, generation_requested_at, generation_error";

function createUserClient(authHeader: string | null): SupabaseClient {
  if (!authHeader) {
    throw new Error("missing_auth_header");
  }
  return createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    global: { headers: { Authorization: authHeader } },
  });
}

function createServiceClient(): SupabaseClient {
  return createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

function ensureNumberArray(value: Json): number[] {
  if (!Array.isArray(value)) {
    return [];
  }
  return value.filter((entry): entry is number => typeof entry === "number" && Number.isFinite(entry));
}

function extractPreviewFromPayload(payload: unknown): string | null {
  if (!payload || typeof payload !== "object") {
    return null;
  }
  const record = payload as Record<string, unknown>;
  const candidate = record.preview_url ?? record.preview;
  return typeof candidate === "string" ? candidate : null;
}

async function fetchDeezerPreviewUrl(isrc: string): Promise<string | null> {
  const trimmedIsrc = isrc.trim();
  if (!trimmedIsrc) {
    return null;
  }

  try {
    const response = await fetch(`https://api.deezer.com/track/isrc:${encodeURIComponent(trimmedIsrc)}`);
    if (!response.ok) {
      console.warn(`Deezer preview lookup failed for ISRC ${trimmedIsrc}: ${response.status}`);
      return null;
    }

    const data = (await response.json()) as DeezerTrackResponse;
    if (data.error) {
      console.warn(`Deezer preview lookup returned error for ISRC ${trimmedIsrc}: ${JSON.stringify(data.error)}`);
      return null;
    }

    return typeof data.preview === "string" && data.preview.length > 0 ? data.preview : null;
  } catch (error) {
    console.warn(`Deezer preview lookup threw for ISRC ${trimmedIsrc}`, error);
    return null;
  }
}

function getPreviewFromSource(sourceData: Json): string | null {
  if (!sourceData || typeof sourceData !== "object") {
    return null;
  }
  const record = sourceData as Record<string, unknown>;
  const directPreview = extractPreviewFromPayload(record);
  if (directPreview) {
    return directPreview;
  }
  if (record.drop_payload) {
    return extractPreviewFromPayload(record.drop_payload);
  }
  return null;
}

function isNote(value: unknown): value is Note {
  if (!value || typeof value !== "object") {
    return false;
  }
  const note = value as Record<string, unknown>;
  return (
    typeof note.time === "number" &&
    typeof note.lane === "number" &&
    typeof note.type === "string" &&
    typeof note.duration === "number"
  );
}

function extractNotes(value: Json | null | undefined): Note[] | null {
  if (!value || !Array.isArray(value)) {
    return null;
  }
  const notes = (value as unknown[]).filter(isNote);
  return notes.length > 0 ? notes : null;
}

function runpodUrl(path: string): string {
  if (!RUNPOD_API_KEY || !RUNPOD_ENDPOINT_ID) {
    throw new Error("runpod_not_configured");
  }
  return `${RUNPOD_API_BASE_URL.replace(/\/$/, "")}/${RUNPOD_ENDPOINT_ID}${path}`;
}

function runpodHeaders(): Record<string, string> {
  if (!RUNPOD_API_KEY) {
    throw new Error("runpod_api_key_missing");
  }
  return {
    "Authorization": `Bearer ${RUNPOD_API_KEY}`,
    "Content-Type": "application/json",
  };
}

function runpodWebhookUrl(): string | null {
  if (RUNPOD_CALLBACK_URL) {
    return RUNPOD_CALLBACK_URL;
  }
  if (!SUPABASE_URL || !RUNPOD_WEBHOOK_SECRET) {
    return null;
  }
  const url = new URL("/functions/v1/rhythm-game-runpod-callback", SUPABASE_URL);
  url.searchParams.set("token", RUNPOD_WEBHOOK_SECRET);
  return url.toString();
}

function recordFrom(value: unknown): Record<string, unknown> | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) {
    return null;
  }
  return value as Record<string, unknown>;
}

function numberArrayFrom(value: unknown): number[] {
  if (!Array.isArray(value)) {
    return [];
  }
  return value.filter((entry): entry is number => typeof entry === "number" && Number.isFinite(entry));
}

function extractBeatPayload(value: unknown): BeatPayload | null {
  const candidates: unknown[] = [value];
  const root = recordFrom(value);
  if (root) {
    candidates.push(root.output, root.result, root.data, root.beatmap);
  }

  for (const candidate of candidates) {
    const record = recordFrom(candidate);
    if (!record) {
      continue;
    }
    const beatTimes = numberArrayFrom(record.beatTimes ?? record.beat_times ?? record.beats);
    if (beatTimes.length === 0) {
      continue;
    }
    const notes = Array.isArray(record.notes) ? record.notes.filter(isNote) : undefined;
    const tempo = typeof record.tempo === "number" && Number.isFinite(record.tempo) ? record.tempo : undefined;
    const analysisMsValue = record.analysisMs ?? record.analysis_ms;
    const analysisMs = typeof analysisMsValue === "number" && Number.isFinite(analysisMsValue)
      ? analysisMsValue
      : undefined;

    return {
      beatTimes,
      tempo,
      notes,
      analysisMs,
    };
  }

  return null;
}

function sanitizeBeatPayload(beatPayload: BeatPayload): SanitizedBeatPayload {
  const sanitizedBeats = beatPayload.beatTimes
    .filter((time) => typeof time === "number" && Number.isFinite(time))
    .sort((a, b) => a - b);

  if (sanitizedBeats.length === 0) {
    throw new Error("beat_payload_empty_after_sanitize");
  }

  let sanitizedNotes: Note[] | null = null;
  if (beatPayload.notes && Array.isArray(beatPayload.notes)) {
    sanitizedNotes = beatPayload.notes.filter((note): note is Note => {
      return (
        typeof note === "object" &&
        note !== null &&
        typeof note.time === "number" &&
        Number.isFinite(note.time) &&
        typeof note.lane === "number" &&
        Number.isInteger(note.lane) &&
        typeof note.type === "string" &&
        ["tap", "hold", "swipe"].includes(note.type) &&
        (note.dir === null || ["up", "down", "left", "right"].includes(note.dir)) &&
        typeof note.duration === "number" &&
        Number.isFinite(note.duration)
      );
    });
    sanitizedNotes.sort((a, b) => a.time - b.time);
  }

  return {
    beatTimes: sanitizedBeats,
    tempo: beatPayload.tempo ?? null,
    notes: sanitizedNotes,
    analysisMs: beatPayload.analysisMs ?? null,
  };
}

async function startRunpodBeatJob(isrc: string, previewUrl: string): Promise<RunpodJobResponse> {
  const headers: Record<string, string> = {
    ...runpodHeaders(),
  };
  const webhook = runpodWebhookUrl();
  const body: Record<string, unknown> = {
    input: {
      isrc,
      preview_url: previewUrl,
    },
  };
  if (webhook) {
    body.webhook = webhook;
  }

  const response = await fetch(runpodUrl("/run"), {
    method: "POST",
    headers,
    body: JSON.stringify(body),
  });

  if (!response.ok) {
    const errorText = await response.text();
    throw new Error(`runpod_start_error:${response.status}:${errorText}`);
  }

  return (await response.json()) as RunpodJobResponse;
}

async function fetchRunpodJobStatus(jobId: string): Promise<RunpodJobResponse> {
  const response = await fetch(runpodUrl(`/status/${jobId}`), {
    method: "GET",
    headers: runpodHeaders(),
  });

  if (!response.ok) {
    const errorText = await response.text();
    throw new Error(`runpod_status_error:${response.status}:${errorText}`);
  }

  return (await response.json()) as RunpodJobResponse;
}

function isRunpodComplete(status: string | undefined): boolean {
  return status === "COMPLETED";
}

function isRunpodFailed(status: string | undefined): boolean {
  return status === "FAILED" || status === "CANCELLED" || status === "TIMED_OUT";
}

async function cacheCompletedBeatPayload(
  serviceClient: SupabaseClient,
  trackId: string,
  runpodJobId: string | null,
  beatPayload: BeatPayload,
): Promise<BeatRow> {
  const sanitized = sanitizeBeatPayload(beatPayload);
  const { data: upsertedBeat, error: upsertError } = await serviceClient
    .from("track_rhythm_data")
    .upsert(
      {
        track_id: trackId,
        beat_times: sanitized.beatTimes,
        tempo: sanitized.tempo,
        beat_version: "v1",
        source: CURRENT_BEAT_SOURCE,
        analysis_ms: sanitized.analysisMs,
        notes: sanitized.notes,
        processing_status: null,
        runpod_job_id: runpodJobId,
        generation_error: null,
        last_fetched_at: new Date().toISOString(),
      },
      { onConflict: "track_id" }
    )
    .select(BEAT_ROW_SELECT)
    .maybeSingle();

  if (upsertError || !upsertedBeat) {
    throw upsertError ?? new Error("failed_to_cache_beats");
  }

  return upsertedBeat;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "method_not_allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  let body: GetChartRequestBody;
  try {
    body = await req.json();
    console.log("rhythm-game-get-chart called with body:", JSON.stringify(body));
  } catch (_error) {
    console.error("Failed to parse request body:", _error);
    return new Response(JSON.stringify({ error: "invalid_json" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  // Support both drop_id (legacy) and isrc (new)
  if (!body?.drop_id && !body?.isrc) {
    return new Response(JSON.stringify({ error: "drop_id_or_isrc_required" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  // If drop_id is provided, validate it's a number
  if (body.drop_id !== undefined && (typeof body.drop_id !== "number" || !Number.isFinite(body.drop_id))) {
    return new Response(JSON.stringify({ error: "invalid_drop_id" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  // Check if this is a service role call (from RPC function) or user call
  const authHeader = req.headers.get("Authorization");
  const apikeyHeader = req.headers.get("apikey");
  const userAgent = req.headers.get("user-agent") || "";

  // Detect service role call:
  // 1. apikey matches service role key
  // 2. Authorization header contains service role key
  // 3. Request is from pg_net (RPC function calls) - these are trusted internal calls
  const isServiceRoleCall =
    (apikeyHeader === SUPABASE_SERVICE_ROLE_KEY) ||
    (authHeader && authHeader.replace("Bearer ", "") === SUPABASE_SERVICE_ROLE_KEY) ||
    (userAgent.includes("pg_net")); // pg_net calls from RPC function are trusted

  let userClient: SupabaseClient;
  let userId: string | null = null;

  if (isServiceRoleCall) {
    // Service role call from RPC function - use service client
    userClient = createServiceClient();
    // For service role calls, we don't need to verify user - the drop_id is sufficient
  } else {
    // User call - verify authentication
    try {
      userClient = createUserClient(authHeader);
    } catch (_authError) {
      return new Response(JSON.stringify({ error: "unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData?.user) {
      return new Response(JSON.stringify({ error: "unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
    userId = userData.user.id;
  }

  const serviceClient = createServiceClient();
  let trackId: string;
  let drop: DropRecord | null = null;
  let track: TrackMetadata | null = null;
  let isrc: string | null = null;

  // Handle ISRC path (new) or drop_id path (legacy)
  if (body.isrc) {
    // ISRC path: Look up track by ISRC
    // Note: There may be duplicate ISRCs, so we take the first result
    isrc = body.isrc;
    const { data: tracksByIsrc, error: trackError } = await serviceClient
      .from("spotify_artist_tracks")
      .select("track_id, title, album_title, preview_url, cover_url, background_color, border_color, duration_ms, isrc")
      .eq("isrc", isrc)
      .limit(1);

    if (trackError) {
      console.error("Error querying spotify_artist_tracks by ISRC:", trackError);
      return new Response(JSON.stringify({ error: "database_error", details: trackError.message }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (tracksByIsrc && tracksByIsrc.length > 1) {
      console.warn(`Multiple tracks found for ISRC ${isrc}, using first result (found ${tracksByIsrc.length} duplicates)`);
    }

    const trackByIsrc = tracksByIsrc && tracksByIsrc.length > 0 ? tracksByIsrc[0] : null;
    if (!trackByIsrc) {
      console.log(`Track not found by ISRC: isrc=${isrc}`);
      return new Response(JSON.stringify({ error: "track_not_found_by_isrc" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    trackId = trackByIsrc.track_id;
    track = {
      track_id: trackByIsrc.track_id,
      title: trackByIsrc.title,
      album_title: trackByIsrc.album_title,
      preview_url: trackByIsrc.preview_url,
      cover_url: trackByIsrc.cover_url,
      background_color: trackByIsrc.background_color,
      border_color: trackByIsrc.border_color,
      duration: trackByIsrc.duration_ms,
    };
  } else if (body.drop_id) {
    // Legacy drop_id path: Look up drop, then track
    const clientToUse = isServiceRoleCall ? createServiceClient() : userClient;

    const { data: dropData, error: dropError } = await clientToUse
      .from("user_drops")
      .select("id, spotify_track_id, track_name, artist_name, album_name, image_url, source_data, user_id")
      .eq("id", body.drop_id)
      .maybeSingle();

    if (dropError) {
      console.error("Error querying user_drops:", dropError);
      return new Response(JSON.stringify({ error: "database_error", details: dropError.message }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (!dropData) {
      console.log(`Drop not found: drop_id=${body.drop_id}, isServiceRoleCall=${isServiceRoleCall}, userId=${userId}`);
      return new Response(JSON.stringify({ error: "drop_not_found" }), {
        status: 404,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // For user calls, verify ownership
    if (!isServiceRoleCall && userId && dropData.user_id !== userId) {
      return new Response(JSON.stringify({ error: "unauthorized" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (!dropData.spotify_track_id) {
      return new Response(JSON.stringify({ error: "drop_missing_track" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    drop = dropData;
    trackId = dropData.spotify_track_id;

    const { data: trackData, error: trackError } = await serviceClient
      .from("spotify_artist_tracks")
      .select(
        "track_id, title, album_title, preview_url, cover_url, background_color, border_color, duration_ms, isrc"
      )
      .eq("track_id", trackId)
      .maybeSingle();

    if (trackError) {
      console.error("Failed to fetch track metadata", trackError);
    }

    if (trackData) {
      track = {
        track_id: trackData.track_id,
        title: trackData.title,
        album_title: trackData.album_title,
        preview_url: trackData.preview_url,
        cover_url: trackData.cover_url,
        background_color: trackData.background_color,
        border_color: trackData.border_color,
        duration: trackData.duration_ms,
      };
      isrc = trackData.isrc;
    }

  } else {
    return new Response(JSON.stringify({ error: "drop_id_or_isrc_required" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const previewUrl = track?.preview_url ?? (drop ? getPreviewFromSource(drop.source_data) : null);
  // Preview URL is not required - Lambda fetches it independently

  const { data: cachedBeats, error: beatError } = await serviceClient
    .from("track_rhythm_data")
    .select(BEAT_ROW_SELECT)
    .eq("track_id", trackId)
    .maybeSingle();

  if (beatError) {
    console.error("Failed to read cached beat data", beatError);
  }

  const now = Date.now();
  const lastFetchedAt = cachedBeats?.last_fetched_at ? Date.parse(cachedBeats.last_fetched_at) : 0;
  const isStale = !lastFetchedAt || now - lastFetchedAt > MAX_CACHE_AGE_MS;
  const isProcessing = cachedBeats?.processing_status === 'processing';
  const cachedNotes = extractNotes(cachedBeats?.notes);
  const needsGeneratedNotes = Boolean(cachedBeats) && !cachedNotes;
  const hasOutdatedSource = Boolean(cachedBeats) && cachedBeats?.source !== CURRENT_BEAT_SOURCE;
  const shouldRefresh = (
    !cachedBeats ||
    isStale ||
    needsGeneratedNotes ||
    hasOutdatedSource ||
    Boolean(body.force_refresh)
  ) && !isProcessing;

  let beatRow: BeatRow | null = cachedBeats ?? null;

  // If already processing, poll the Runpod job before returning.
  if (isProcessing && !body.force_refresh) {
    if (cachedBeats?.runpod_job_id) {
      try {
        const runpodStatus = await fetchRunpodJobStatus(cachedBeats.runpod_job_id);
        if (isRunpodComplete(runpodStatus.status)) {
          const beatPayload = extractBeatPayload(runpodStatus.output ?? runpodStatus);
          if (!beatPayload) {
            throw new Error("runpod_completed_without_beat_payload");
          }
          beatRow = await cacheCompletedBeatPayload(serviceClient, trackId, cachedBeats.runpod_job_id, beatPayload);
        } else if (isRunpodFailed(runpodStatus.status)) {
          const generationError = typeof runpodStatus.error === "string"
            ? runpodStatus.error
            : JSON.stringify(runpodStatus.error ?? { status: runpodStatus.status });
          await serviceClient
            .from("track_rhythm_data")
            .update({
              processing_status: "failed",
              generation_error: generationError,
              last_fetched_at: new Date().toISOString(),
            })
            .eq("track_id", trackId);
          return new Response(JSON.stringify({ error: "beat_generation_failed", details: generationError }), {
            status: 502,
            headers: { ...corsHeaders, "Content-Type": "application/json" },
          });
        }
      } catch (pollError) {
        console.error("Runpod status poll failed", pollError);
      }
    }
  }

  if (shouldRefresh) {
    try {
      if (!isrc) {
        throw new Error("isrc_required_for_beat_generation");
      }
      const freshPreviewUrl = await fetchDeezerPreviewUrl(isrc);
      if (!freshPreviewUrl) {
        throw new Error("deezer_preview_url_unavailable");
      }

      // Insert or update a "processing" row to prevent duplicate generation
      const { data: processingBeat, error: processingError } = await serviceClient
        .from("track_rhythm_data")
        .upsert(
          {
            track_id: trackId,
            beat_times: [], // Empty array for processing
            beat_version: "v1",
            source: CURRENT_BEAT_SOURCE,
            notes: null,
            processing_status: "processing",
            runpod_job_id: null,
            generation_requested_at: new Date().toISOString(),
            generation_error: null,
            last_fetched_at: new Date().toISOString(),
          },
          { onConflict: "track_id" }
        )
        .select(BEAT_ROW_SELECT)
        .maybeSingle();

      if (processingError) {
        console.error("Failed to mark track as processing", processingError);
      }
      if (processingBeat) {
        beatRow = processingBeat;
      }

      const runpodJob = await startRunpodBeatJob(isrc, freshPreviewUrl);
      const runpodJobId = runpodJob.id ?? null;
      if (!runpodJobId && !isRunpodComplete(runpodJob.status)) {
        throw new Error("runpod_missing_job_id");
      }

      if (isRunpodComplete(runpodJob.status)) {
        const beatPayload = extractBeatPayload(runpodJob.output ?? runpodJob);
        if (!beatPayload) {
          throw new Error("runpod_completed_without_beat_payload");
        }
        beatRow = await cacheCompletedBeatPayload(serviceClient, trackId, runpodJobId, beatPayload);
      } else if (isRunpodFailed(runpodJob.status)) {
        throw new Error(`runpod_job_failed:${JSON.stringify(runpodJob.error ?? runpodJob.status)}`);
      } else {
        const { data: runpodBeat, error: runpodUpdateError } = await serviceClient
          .from("track_rhythm_data")
          .update({
            runpod_job_id: runpodJobId,
            generation_requested_at: new Date().toISOString(),
            generation_error: null,
            last_fetched_at: new Date().toISOString(),
          })
          .eq("track_id", trackId)
          .select(BEAT_ROW_SELECT)
          .maybeSingle();

        if (runpodUpdateError) {
          console.error("Failed to store Runpod job id", runpodUpdateError);
        }
        if (runpodBeat) {
          beatRow = runpodBeat;
        }
      }
    } catch (error) {
      console.error("Beat refresh failed", error);
      const generationError = error instanceof Error ? error.message : String(error);

      // Mark as failed in the database
      try {
        await serviceClient
          .from("track_rhythm_data")
          .upsert(
            {
              track_id: trackId,
              beat_times: [], // Keep empty array
              beat_version: "v1",
              source: CURRENT_BEAT_SOURCE,
              notes: null,
              processing_status: "failed",
              generation_error: generationError,
              last_fetched_at: new Date().toISOString(),
            },
            { onConflict: "track_id" }
          );
        console.log("Marked track as failed in database");
      } catch (updateError) {
        console.error("Failed to mark track as failed", updateError);
      }

      return new Response(JSON.stringify({ error: "beat_generation_failed", details: generationError }), {
        status: 502,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
  }

  if (beatRow?.processing_status === "processing" && beatRow.runpod_job_id) {
    try {
      const runpodStatus = await fetchRunpodJobStatus(beatRow.runpod_job_id);
      if (isRunpodComplete(runpodStatus.status)) {
        const beatPayload = extractBeatPayload(runpodStatus.output ?? runpodStatus);
        if (!beatPayload) {
          throw new Error("runpod_completed_without_beat_payload");
        }
        beatRow = await cacheCompletedBeatPayload(serviceClient, trackId, beatRow.runpod_job_id, beatPayload);
      } else if (isRunpodFailed(runpodStatus.status)) {
        const generationError = typeof runpodStatus.error === "string"
          ? runpodStatus.error
          : JSON.stringify(runpodStatus.error ?? { status: runpodStatus.status });
        await serviceClient
          .from("track_rhythm_data")
          .update({
            processing_status: "failed",
            generation_error: generationError,
            last_fetched_at: new Date().toISOString(),
          })
          .eq("track_id", trackId);
        return new Response(JSON.stringify({ error: "beat_generation_failed", details: generationError }), {
          status: 502,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
    } catch (pollError) {
      console.error("Runpod status poll failed", pollError);
    }
  }

  if (beatRow?.processing_status === "failed" && beatRow.generation_error) {
    return new Response(JSON.stringify({ error: "beat_generation_failed", details: beatRow.generation_error }), {
      status: 502,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  if (!beatRow) {
    return new Response(JSON.stringify({ error: "beat_data_missing" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const beatTimes = ensureNumberArray(beatRow.beat_times);

  // Extract notes from JSON
  const notes = extractNotes(beatRow.notes);

  return new Response(
    JSON.stringify({
      dropId: drop?.id ?? null,
      trackId: trackId,
      trackTitle: track?.title ?? drop?.track_name ?? null,
      artistName: drop?.artist_name ?? null,
      albumTitle: track?.album_title ?? drop?.album_name ?? null,
      imageUrl: track?.cover_url ?? drop?.image_url ?? null,
      previewUrl,
      colors: {
        background: track?.background_color ?? null,
        border: track?.border_color ?? null,
      },
      duration: track?.duration ?? null,
      beats: {
        times: beatTimes,
        count: beatRow.beat_count,
        tempo: beatRow.tempo,
        version: beatRow.beat_version,
        source: beatRow.source,
        refreshedAt: beatRow.last_fetched_at,
        wasRefreshed: shouldRefresh,
        isProcessing: beatRow.processing_status === 'processing',
      },
      notes: notes,
    }),
    {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    }
  );
});

```

## FILE: tune64/supabase/functions/rhythm-game-submit-run/index.ts

```ts
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient, SupabaseClient } from "jsr:@supabase/supabase-js@2";
import { decode as base64Decode } from "https://deno.land/std@0.177.0/encoding/base64.ts";
import { verifyAssertion } from "./_verify_assertion.ts";
import { scoreReplayData } from "./_scoring.ts";
import { calculateRhythmCoinsAwarded } from "./_rewards.ts";

// Inline CORS headers (shared module not available in deployment)
const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-attest-key-id, x-attest-assertion',
  'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
};

type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[];

interface ReplayEvent {
  note_time: number; // Expected note time in seconds
  input_time: number; // When user actually tapped in seconds
  judgement: "perfect" | "great" | "good" | "miss";
  lane: number;
}

interface SubmitRunRequestBody {
  drop_id: number;
  perfect: number;
  great: number;
  good: number;
  miss: number;
  max_combo: number;
  accuracy?: number; // DEPRECATED: No longer trusted, always calculated server-side. Kept for backwards compatibility.
  duration_ms?: number;
  hit_windows?: Json;
  metadata?: Json;
  replay_data?: ReplayEvent[]; // SECURITY FIX 2: Replay data for verification
}

interface DropRecord {
  id: number;
  spotify_track_id: string;
  track_name: string | null;
}

interface BeatRow {
  track_id: string;
  beat_count: number;
  beat_version: string;
  beat_times: Json | null;
  notes: Json | null;
}

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const MAX_REWARD_COOLDOWN_MS = 10_000;
const MIN_NOTES_FOR_REWARD = 5;
const MAX_DURATION_MS = 10 * 60 * 1000; // 10 minutes safety cap

/**
 * Score, accuracy, combo, and base coins are computed in _scoring.ts from
 * replay_data and chart data. Client-provided summary counts are accepted only
 * for backwards-compatible request shape and are not persisted as authority.
 */

function createUserClient(authHeader: string | null): SupabaseClient {
  if (!authHeader) {
    throw new Error("missing_auth_header");
  }
  return createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    global: { headers: { Authorization: authHeader } },
  });
}

function createServiceClient(): SupabaseClient {
  return createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

function clampDuration(duration: number | undefined): number | null {
  if (duration === undefined || duration === null) {
    return null;
  }
  if (Number.isNaN(duration) || !Number.isFinite(duration)) {
    return null;
  }
  const clamped = Math.max(0, Math.min(Math.round(duration), MAX_DURATION_MS));
  return clamped;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "method_not_allowed" }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  // CRITICAL: Read raw body text FIRST before parsing JSON
  // This is needed for App Attestation verification - we must hash the exact bytes sent
  let rawBodyText = await req.text();
  let verificationBody: string | Uint8Array = rawBodyText; // Use this for verification

  let body: SubmitRunRequestBody;
  try {
    const parsedBody = JSON.parse(rawBodyText);

    // Check if body is wrapped in base64 (for cases where client can't send raw bytes directly)
    // Format: { "raw_body_base64": "...", ... }
    if (parsedBody && typeof parsedBody === "object" && parsedBody.raw_body_base64 && typeof parsedBody.raw_body_base64 === "string") {
      // Body is base64-wrapped - decode it to get the actual signed bytes
      console.log("🔐 [rhythm-game-submit-run] Body is base64-wrapped, decoding...");
      try {
        // Decode base64 to get the actual JSON bytes that were signed
        const decodedBytes = base64Decode(parsedBody.raw_body_base64);

        // CRITICAL: Use the decoded bytes DIRECTLY for verification to avoid UTF-8 roundtrip issues
        verificationBody = decodedBytes;

        // Decode to string for JSON parsing only
        rawBodyText = new TextDecoder().decode(decodedBytes);
        body = JSON.parse(rawBodyText);
        console.log("🔐 [rhythm-game-submit-run] Decoded wrapped body successfully");
      } catch (decodeError) {
        console.error("❌ [rhythm-game-submit-run] Failed to decode base64 body:", decodeError);
        return new Response(JSON.stringify({ error: "invalid_base64_body" }), {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
    } else {
      // Body is sent directly (normal case)
      body = parsedBody;
    }
  } catch (_error) {
    return new Response(JSON.stringify({ error: "invalid_json" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  if (!body?.drop_id || Number.isNaN(body.drop_id)) {
    return new Response(JSON.stringify({ error: "drop_id_required" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  let userClient: SupabaseClient;
  try {
    userClient = createUserClient(req.headers.get("Authorization"));
  } catch (_authError) {
    return new Response(JSON.stringify({ error: "unauthorized" }), {
      status: 401,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const { data: userData, error: userError } = await userClient.auth.getUser();
  if (userError || !userData?.user) {
    return new Response(JSON.stringify({ error: "unauthorized" }), {
      status: 401,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const serviceClient = createServiceClient();

  // APP ATTESTATION VERIFICATION (Phase 1)
  // Extract attestation headers
  const keyId = req.headers.get("x-attest-key-id");
  const assertionB64 = req.headers.get("x-attest-assertion");

  if (keyId) {
      console.log(`🔐 [rhythm-game-submit-run] Received Key ID (Header): ${keyId}`);
      console.log(`🔐 [rhythm-game-submit-run] Length: ${keyId.length}`);
  }

  // Verify assertion if provided (attestation is always required)
  if (keyId && assertionB64) {
    // ============================================================================
    // CRITICAL: VALIDATE DEVICE EXISTS IN SUPABASE BEFORE CALLING FLY.IO
    // ============================================================================
    // We check Supabase first. If device doesn't exist here, we don't call Fly.io.
    // This prevents unnecessary calls and ensures we only verify registered devices.

    const { data: keyData, error: keyError } = await serviceClient
      .from("user_device_keys")
      .select("public_key, counter, key_id") // Select key_id to confirm match
      .eq("key_id", keyId)
      .eq("user_id", userData.user.id)
      .maybeSingle();

    if (keyError || !keyData) {
      console.error("❌ [rhythm-game-submit-run] Device not registered:", keyError);
      console.error(`❌ [rhythm-game-submit-run] KeyID: ${keyId} not found for user: ${userData.user.id}`);
      console.error(`❌ [rhythm-game-submit-run] Skipping Fly.io call - device not in database`);
      return new Response(JSON.stringify({ error: "device_not_registered" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    console.log(`✅ [rhythm-game-submit-run] Device found in Supabase database`);
    console.log(`🔐 [rhythm-game-submit-run] Key Record ID: ${keyData.key_id}`);
    console.log(`🔐 [rhythm-game-submit-run] Stored Public Key (first 50 chars): ${keyData.public_key.substring(0, 50)}...`);
    console.log(`🔐 [rhythm-game-submit-run] Delegating cryptographic verification to Fly.io service`);

    // Verify the assertion using the EXACT raw body text
    if (typeof verificationBody === 'string') {
      console.log(`🔐 [rhythm-game-submit-run] Raw body text length: ${verificationBody.length} characters`);
      console.log(`🔐 [rhythm-game-submit-run] Raw body preview: ${verificationBody.substring(0, 200)}...`);
    } else {
      console.log(`🔐 [rhythm-game-submit-run] Raw body bytes length: ${verificationBody.length} bytes`);
    }

    // Call Fly.io service for cryptographic verification
    // Pass the public key from Supabase database (trusted server, not client)
    const verificationResult = await verifyAssertion(
      assertionB64,
      verificationBody, // CRITICAL: Use raw body (bytes or string), not parsed/re-stringified
      keyData.public_key,  // From Supabase database (trusted server)
      keyData.counter      // From Supabase database (trusted server)
    );

    if (!verificationResult.valid) {
      console.error("Assertion verification failed:", verificationResult.error);
      const verificationError = verificationResult.error ?? "invalid_assertion";
      const lowerVerificationError = verificationError.toLowerCase();
      const isInvalidDeviceKey =
        lowerVerificationError.includes("device key is invalid") ||
        lowerVerificationError.includes("invalid device key") ||
        lowerVerificationError.includes("invalid key");

      return new Response(
        JSON.stringify({
          error: isInvalidDeviceKey ? "device_key_invalid" : "attestation_verification_failed",
          message: verificationError,
        }),
        {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // Update counter in Supabase database (prevent replay attacks)
    if (verificationResult.newCounter !== undefined) {
      console.log(`💾 [rhythm-game-submit-run] Updating counter: ${keyData.counter} -> ${verificationResult.newCounter}`);
      await serviceClient
        .from("user_device_keys")
        .update({ counter: verificationResult.newCounter })
        .eq("key_id", keyId);
      console.log(`✅ [rhythm-game-submit-run] Counter updated in Supabase database`);
    }
  } else {
    // No attestation provided or simulator detected - REJECT for security
    if (keyId === "SIMULATOR" || assertionB64 === "SIMULATOR") {
      console.error("❌ Simulator attestation not allowed - rejecting submission");
    } else {
      console.error("❌ No attestation provided - rejecting submission");
    }
    return new Response(
      JSON.stringify({
        error: "attestation_required",
        message: "App Attestation is required for score submissions",
      }),
      {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  }

  const { data: drop, error: dropError } = await userClient
    .from("user_drops")
    .select("id, spotify_track_id, track_name")
    .eq("id", body.drop_id)
    .maybeSingle();

  if (dropError || !drop) {
    return new Response(JSON.stringify({ error: "drop_not_found" }), {
      status: 404,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  if (!drop.spotify_track_id) {
    return new Response(JSON.stringify({ error: "drop_missing_track" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  let { data: beatRow, error: beatError } = await serviceClient
    .from("track_rhythm_data")
    .select("track_id, beat_count, beat_version, beat_times, notes")
    .eq("track_id", drop.spotify_track_id)
    .maybeSingle();

  if (beatError || !beatRow) {
    const { data: trackRow } = await serviceClient
      .from("spotify_artist_tracks")
      .select("isrc")
      .eq("track_id", drop.spotify_track_id)
      .maybeSingle();

    const isrc = typeof trackRow?.isrc === "string" ? trackRow.isrc : null;
    if (isrc) {
      const { data: sameIsrcTracks } = await serviceClient
        .from("spotify_artist_tracks")
        .select("track_id")
        .eq("isrc", isrc);

      const sameIsrcTrackIds = Array.isArray(sameIsrcTracks)
        ? sameIsrcTracks
          .map((track) => typeof track.track_id === "string" ? track.track_id : null)
          .filter((trackId): trackId is string => Boolean(trackId))
        : [];

      if (sameIsrcTrackIds.length > 0) {
        const { data: fallbackBeatRows, error: fallbackBeatError } = await serviceClient
          .from("track_rhythm_data")
          .select("track_id, beat_count, beat_version, beat_times, notes")
          .in("track_id", sameIsrcTrackIds)
          .limit(1);

        if (!fallbackBeatError && Array.isArray(fallbackBeatRows) && fallbackBeatRows.length > 0) {
          beatRow = fallbackBeatRows[0];
          beatError = null;
          console.log(
            `[rhythm-game-submit-run] Using ISRC fallback rhythm data: drop track ${drop.spotify_track_id}, rhythm track ${beatRow.track_id}, isrc ${isrc}`,
          );
        }
      }
    }

    if (beatError || !beatRow) {
      return new Response(JSON.stringify({ error: "beat_data_missing" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
  }

  let scoredRun;
  try {
    scoredRun = scoreReplayData(body.replay_data, beatRow.notes, beatRow.beat_times);
  } catch (scoringError) {
    return new Response(JSON.stringify({ error: (scoringError as Error).message }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const expectedNoteCount = scoredRun.noteCount;
  const notesJudged = scoredRun.perfect + scoredRun.great + scoredRun.good + scoredRun.miss;
  if (notesJudged === 0 || notesJudged < Math.min(MIN_NOTES_FOR_REWARD, expectedNoteCount)) {
    return new Response(JSON.stringify({ error: "not_enough_notes" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  // SECURITY FIX: Tightened tolerance from 110% to 105% to reduce wiggle room for cheaters
  // Still allows for network/frame drops but prevents generic packets
  const maxAllowedNotes = Math.ceil(expectedNoteCount * 1.05);
  if (notesJudged > maxAllowedNotes) {
    return new Response(JSON.stringify({ error: "note_count_invalid" }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const perfect = scoredRun.perfect;
  const great = scoredRun.great;
  const good = scoredRun.good;
  const miss = scoredRun.miss;
  const maxCombo = scoredRun.maxCombo;
  const accuracy = scoredRun.accuracy;
  const score = scoredRun.score;
  const baseCoins = scoredRun.baseCoins;

  // Get user entitlements to determine coin rate multiplier.
  // Rates: Free = 1x, Boost = 1.5x, Pro = 2x, Pro+Boost = 3x.
  const { data: userAccess, error: accessError } = await serviceClient
    .from("user_current_access")
    .select("is_pro, boost_expires_at")
    .eq("user_id", userData.user.id)
    .maybeSingle();

  const durationMs = clampDuration(body.duration_ms);

  const { data: lastRewardedRun } = await serviceClient
    .from("rhythm_game_runs")
    .select("created_at")
    .eq("user_id", userData.user.id)
    .eq("track_id", beatRow.track_id)
    .gt("coins_awarded", 0)
    .order("created_at", { ascending: false })
    .limit(1)
    .maybeSingle();

  const rewardCooldownActive = Boolean(
    lastRewardedRun?.created_at &&
    Date.now() - Date.parse(lastRewardedRun.created_at) < MAX_REWARD_COOLDOWN_MS
  );
  const runCoinsAwarded = calculateRhythmCoinsAwarded(
    baseCoins,
    {
      isPro: !accessError ? userAccess?.is_pro : false,
      boostExpiresAt: !accessError ? userAccess?.boost_expires_at : null,
    },
    rewardCooldownActive,
  );

  const insertPayload = {
    user_id: userData.user.id,
    user_drop_id: drop.id,
    track_id: beatRow.track_id,
    beat_version: beatRow.beat_version,
    note_count: expectedNoteCount,
    perfect_count: perfect,
    great_count: great,
    good_count: good,
    miss_count: miss,
    score,
    accuracy,
    max_combo: Math.min(maxCombo, expectedNoteCount),
    play_duration_ms: durationMs,
    hit_windows: body.hit_windows ?? null,
    coins_awarded: runCoinsAwarded,
    run_metadata: body.metadata ?? null,
  };

  const { data: insertedRun, error: insertError } = await serviceClient
    .from("rhythm_game_runs")
    .insert(insertPayload)
    .select("id")
    .single();
  if (insertError) {
    console.error("Failed to insert rhythm run", insertError);
    return new Response(JSON.stringify({ error: "run_persist_failed" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  if (runCoinsAwarded > 0) {
    const { error: coinError } = await serviceClient.rpc("add_user_coins", {
      p_user_id: userData.user.id,
      p_amount: runCoinsAwarded,
    });

    if (coinError) {
      console.error("Failed to award coins", coinError);
      if (insertedRun?.id) {
        await serviceClient.from("rhythm_game_runs").delete().eq("id", insertedRun.id);
      }
      return new Response(JSON.stringify({ error: "coin_award_failed" }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }
  }

  const { data: profile, error: profileError } = await serviceClient
    .from("profiles")
    .select("in_game_currency")
    .eq("id", userData.user.id)
    .maybeSingle();

  if (profileError) {
    console.error("Failed to fetch updated profile", profileError);
  }

  // Ensure coinsAwarded is always a valid number
  const finalCoinsAwarded = typeof runCoinsAwarded === 'number' && !Number.isNaN(runCoinsAwarded)
    ? runCoinsAwarded
    : 0;

  const responseBody = {
    coins_awarded: finalCoinsAwarded,
    score,
    accuracy,
    note_count: expectedNoteCount,
    track_id: beatRow.track_id,
    drop_track_id: drop.spotify_track_id,
    max_combo: insertPayload.max_combo,
    new_balance: profile?.in_game_currency ?? null,
  };

  console.log("✅ [rhythm-game-submit-run] Returning success response:", JSON.stringify(responseBody));
  console.log("🔍 [rhythm-game-submit-run] coins_awarded value:", finalCoinsAwarded, "type:", typeof finalCoinsAwarded);

  return new Response(
    JSON.stringify(responseBody),
    {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    }
  );
});

```

## FILE: tune64/supabase/functions/rhythm-game-submit-run/_scoring.ts

```ts
export interface ReplayEvent {
  note_time: number;
  input_time: number;
  judgement?: "perfect" | "great" | "good" | "miss";
  lane: number;
}

export interface ChartNote {
  time: number;
  lane: number;
  type?: string;
  duration?: number;
}

export interface ServerScoredRun {
  perfect: number;
  great: number;
  good: number;
  miss: number;
  score: number;
  accuracy: number;
  maxCombo: number;
  noteCount: number;
  baseCoins: number;
}

const PERFECT_POINTS = 300;
const GREAT_POINTS = 200;
const GOOD_POINTS = 100;
const COMBO_BONUS_DIVISOR = 25;
const COINS_PER_BEAT = 0.125;
const LANE_COUNT = 4;
const NOTE_MATCH_TOLERANCE_SECONDS = 0.001;
const MAX_INPUT_BEFORE_FIRST_NOTE_SECONDS = 1;
const MAX_INPUT_AFTER_LAST_NOTE_SECONDS = 10;

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null;
}

function parseChartNotes(chartNotes: unknown, beatTimes: unknown): ChartNote[] {
  if (Array.isArray(chartNotes) && chartNotes.length > 0) {
    return chartNotes.map((raw, index) => {
      if (!isRecord(raw) || typeof raw.time !== "number" || typeof raw.lane !== "number") {
        throw new Error(`chart_note_invalid:${index}`);
      }
      if (!Number.isInteger(raw.lane) || raw.lane < 0 || raw.lane >= LANE_COUNT) {
        throw new Error(`chart_note_invalid_lane:${index}`);
      }

      const type = typeof raw.type === "string" ? raw.type.toLowerCase() : "tap";
      if (type !== "tap" && type !== "hold") {
        throw new Error(`chart_note_invalid_type:${index}`);
      }

      return {
        time: raw.time,
        lane: raw.lane,
        type,
        duration: typeof raw.duration === "number" ? raw.duration : 0,
      };
    }).sort((a, b) => judgementTime(a) - judgementTime(b));
  }

  if (Array.isArray(beatTimes) && beatTimes.length > 0) {
    return beatTimes.map((time, index) => {
      if (typeof time !== "number" || !Number.isFinite(time)) {
        throw new Error(`beat_time_invalid:${index}`);
      }

      return {
        time,
        lane: Math.floor(time * LANE_COUNT) % LANE_COUNT,
        type: "tap",
        duration: 0,
      };
    }).sort((a, b) => judgementTime(a) - judgementTime(b));
  }

  throw new Error("chart_notes_required");
}

function judgementTime(note: ChartNote): number {
  const type = note.type?.toLowerCase() ?? "tap";
  if (type === "hold") {
    return note.time + Math.max(note.duration ?? 0, 0);
  }
  return note.time;
}

function recomputeJudgement(deltaSeconds: number): "perfect" | "great" | "good" | "miss" {
  const absDelta = Math.abs(deltaSeconds);
  if (absDelta <= 0.050) return "perfect";
  if (absDelta <= 0.100) return "great";
  if (absDelta <= 0.150) return "good";
  return "miss";
}

function judgementWeight(judgement: "perfect" | "great" | "good" | "miss"): number {
  switch (judgement) {
    case "perfect":
      return 1.0;
    case "great":
      return 0.8;
    case "good":
      return 0.5;
    case "miss":
      return 0.0;
  }
}

function pointsForJudgement(judgement: "perfect" | "great" | "good" | "miss"): number {
  switch (judgement) {
    case "perfect":
      return PERFECT_POINTS;
    case "great":
      return GREAT_POINTS;
    case "good":
      return GOOD_POINTS;
    case "miss":
      return 0;
  }
}

function scoreForJudgement(judgement: "perfect" | "great" | "good" | "miss", currentCombo: number): number {
  const basePoints = pointsForJudgement(judgement);
  if (basePoints === 0) {
    return 0;
  }
  return Math.floor(basePoints * (1 + currentCombo / COMBO_BONUS_DIVISOR));
}

function validateReplayEvent(event: ReplayEvent, index: number, maxInputTime: number) {
  if (typeof event.note_time !== "number" || !Number.isFinite(event.note_time)) {
    throw new Error(`replay_invalid_note_time:${index}`);
  }
  if (typeof event.input_time !== "number" || !Number.isFinite(event.input_time)) {
    throw new Error(`replay_invalid_input_time:${index}`);
  }
  if (event.input_time < -MAX_INPUT_BEFORE_FIRST_NOTE_SECONDS || event.input_time > maxInputTime) {
    throw new Error(`replay_input_time_out_of_range:${index}`);
  }
  if (typeof event.lane !== "number" || !Number.isInteger(event.lane) || event.lane < 0 || event.lane >= LANE_COUNT) {
    throw new Error(`replay_invalid_lane:${index}`);
  }
}

export function scoreReplayData(
  replayData: ReplayEvent[] | undefined,
  chartNotesRaw: unknown,
  beatTimesRaw: unknown,
): ServerScoredRun {
  if (!Array.isArray(replayData) || replayData.length === 0) {
    throw new Error("replay_data_required");
  }

  const chartNotes = parseChartNotes(chartNotesRaw, beatTimesRaw);
  const orderedReplayData = [...replayData].sort((a, b) => {
    const noteDelta = a.note_time - b.note_time;
    if (Math.abs(noteDelta) > NOTE_MATCH_TOLERANCE_SECONDS) {
      return noteDelta;
    }
    return a.lane - b.lane;
  });
  const maxInputTime = judgementTime(chartNotes[chartNotes.length - 1]) + MAX_INPUT_AFTER_LAST_NOTE_SECONDS;
  const usedNoteIndexes = new Set<number>();
  let lastMatchedTime = -Infinity;
  let perfect = 0;
  let great = 0;
  let good = 0;
  let miss = 0;
  let score = 0;
  let totalWeight = 0;
  let currentCombo = 0;
  let maxCombo = 0;
  let baseCoins = 0;

  for (let index = 0; index < orderedReplayData.length; index++) {
    const event = orderedReplayData[index];
    validateReplayEvent(event, index, maxInputTime);

    const noteIndex = chartNotes.findIndex((note, candidateIndex) => {
      if (usedNoteIndexes.has(candidateIndex)) return false;
      if (note.lane !== event.lane) return false;
      return Math.abs(judgementTime(note) - event.note_time) <= NOTE_MATCH_TOLERANCE_SECONDS;
    });

    if (noteIndex < 0) {
      throw new Error(`replay_note_not_found:${index}`);
    }

    usedNoteIndexes.add(noteIndex);
    const note = chartNotes[noteIndex];
    const matchedTime = judgementTime(note);
    if (matchedTime < lastMatchedTime - NOTE_MATCH_TOLERANCE_SECONDS) {
      throw new Error(`replay_out_of_order:${index}`);
    }
    lastMatchedTime = matchedTime;

    const deltaSeconds = event.input_time - judgementTime(note);
    const judgement = recomputeJudgement(deltaSeconds);

    const comboBeforeHit = currentCombo;
    switch (judgement) {
      case "perfect":
        perfect++;
        currentCombo++;
        break;
      case "great":
        great++;
        currentCombo++;
        break;
      case "good":
        good++;
        currentCombo++;
        break;
      case "miss":
        miss++;
        currentCombo = 0;
        break;
    }

    maxCombo = Math.max(maxCombo, currentCombo);
    score += scoreForJudgement(judgement, comboBeforeHit);
    const weight = judgementWeight(judgement);
    totalWeight += weight;
    baseCoins += COINS_PER_BEAT * weight;
  }

  return {
    perfect,
    great,
    good,
    miss,
    score,
    accuracy: orderedReplayData.length > 0 ? totalWeight / orderedReplayData.length : 0,
    maxCombo,
    noteCount: orderedReplayData.length,
    baseCoins: Math.round(baseCoins * 100) / 100,
  };
}

```

## FILE: tune64/supabase/functions/rhythm-game-submit-run/_rewards.ts

```ts
export interface RhythmRewardEntitlements {
  isPro?: boolean | null;
  boostExpiresAt?: string | null;
}

const COMPLETION_FLOOR_COINS = 5;

export function rhythmRewardMultiplier(entitlements: RhythmRewardEntitlements): number {
  const isPro = entitlements.isPro ?? false;
  const hasActiveBoost = entitlements.boostExpiresAt
    ? new Date(entitlements.boostExpiresAt) > new Date()
    : false;

  if (isPro && hasActiveBoost) {
    return 3.0;
  }
  if (isPro) {
    return 2.0;
  }
  if (hasActiveBoost) {
    return 1.5;
  }
  return 1.0;
}

export function calculateRhythmCoinsAwarded(
  baseCoins: number,
  entitlements: RhythmRewardEntitlements,
  rewardCooldownActive: boolean,
): number {
  if (rewardCooldownActive) {
    return 0;
  }

  const eligibleBaseCoins = Math.max(baseCoins, COMPLETION_FLOOR_COINS);
  return roundCoins(eligibleBaseCoins * rhythmRewardMultiplier(entitlements));
}

function roundCoins(value: number): number {
  return Math.round(value * 100) / 100;
}

```

## FILE: tune64/supabase/functions/rhythm-game-submit-run/_verify_assertion.ts

```ts
import { encode as base64Encode } from "https://deno.land/std@0.177.0/encoding/base64.ts";

// Configuration
// Fallback to standard Fly.io domain if env var not set
const ATTESTATION_SERVER_URL = Deno.env.get("ATTESTATION_SERVER_URL") || "https://tunetown-attestation.fly.dev";

interface VerifyAssertionResult {
  valid: boolean;
  error?: string;
  newCounter?: number;
}

function bytesToArrayBuffer(bytes: Uint8Array): ArrayBuffer {
  const copy = new Uint8Array(bytes.byteLength);
  copy.set(bytes);
  return copy.buffer;
}

/**
 * Convert JWK format public key to PEM format
 * Handles migration from old JWK storage to new PEM format
 */
function convertJwkToPem(jwkJson: string): string | null {
  try {
    const jwk = JSON.parse(jwkJson);

    // Check if it's already PEM format
    if (typeof jwk === 'string' && jwk.includes('BEGIN PUBLIC KEY')) {
      return jwk;
    }

    // Check if it's JWK format
    if (jwk.kty === 'EC' && jwk.crv === 'P-256' && jwk.x && jwk.y) {
      // Convert JWK to PEM
      // This is a simplified conversion - in production you might want to use a library
      // For now, we'll need to construct the PEM from the JWK coordinates

      // Decode base64url coordinates
      const base64UrlDecode = (str: string): Uint8Array => {
        // Convert base64url to base64
        let base64 = str.replace(/-/g, '+').replace(/_/g, '/');
        // Add padding if needed
        while (base64.length % 4) {
          base64 += '=';
        }
        // Decode
        const binary = atob(base64);
        const bytes = new Uint8Array(binary.length);
        for (let i = 0; i < binary.length; i++) {
          bytes[i] = binary.charCodeAt(i);
        }
        return bytes;
      };

      const xBytes = base64UrlDecode(jwk.x);
      const yBytes = base64UrlDecode(jwk.y);

      // Construct DER-encoded SubjectPublicKeyInfo for P-256
      // This is complex - for now, return null and let the service handle it
      // OR we can call a conversion endpoint
      console.log("⚠️ [verifyAssertion] JWK format detected - needs conversion to PEM");
      return null; // Will trigger error, forcing re-registration with PEM
    }

    return null;
  } catch (e) {
    console.error("❌ [verifyAssertion] Failed to parse public key:", e);
    return null;
  }
}

/**
 * Verify an App Attestation assertion using external Node.js service
 *
 * STATELESS SERVICE: Fly.io doesn't store keys. We pass the public key from
 * Supabase database (trusted server) to Fly.io for cryptographic verification.
 *
 * SECURITY: The public key comes from Supabase database, not from the client.
 * Supabase validates user ownership before calling this function.
 */
export async function verifyAssertion(
  assertionB64: string,
  requestBody: string | Uint8Array,
  publicKeyPem: string,  // Public key from Supabase database (trusted server)
  lastCounter: number    // Counter from Supabase database (trusted server)
): Promise<VerifyAssertionResult> {
  try {
    console.log(`🔐 [verifyAssertion] Delegating to external service: ${ATTESTATION_SERVER_URL}`);
    console.log(`🔐 [verifyAssertion] Public key from Supabase (first 50 chars): ${publicKeyPem.substring(0, 50)}...`);
    console.log(`🔐 [verifyAssertion] Last counter from Supabase: ${lastCounter}`);

    // Convert requestBody to Base64 string to send over JSON
    let payloadB64: string;
    if (typeof requestBody === 'string') {
        const encoder = new TextEncoder();
        payloadB64 = base64Encode(bytesToArrayBuffer(encoder.encode(requestBody)));
    } else if (requestBody instanceof Uint8Array) {
        payloadB64 = base64Encode(bytesToArrayBuffer(requestBody));
    } else {
        // Fallback
        payloadB64 = base64Encode(bytesToArrayBuffer(new TextEncoder().encode(String(requestBody))));
    }

    const response = await fetch(`${ATTESTATION_SERVER_URL}/verify/assertion`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            assertion_base64: assertionB64,
            payload_base64: payloadB64,
            public_key_pem: publicKeyPem,  // From Supabase database (trusted server, not client)
            last_counter: lastCounter       // From Supabase database (trusted server, not client)
        })
    });

    if (!response.ok) {
        const errorText = await response.text();
        console.error(`❌ [verifyAssertion] Service error ${response.status}: ${errorText}`);
        return { valid: false, error: errorText || `service_error_${response.status}` };
    }

    const result = await response.json();

    if (result.valid) {
        console.log(`✅ [verifyAssertion] Success! New counter: ${result.newCounter}`);
        return {
            valid: true,
            newCounter: result.newCounter  // Return new counter for Supabase to store
        };
    } else {
        console.error("❌ [verifyAssertion] Verification invalid:", result.error);
        return { valid: false, error: result.error || "invalid_assertion" };
    }

  } catch (error) {
    const errorMessage = error instanceof Error ? error.message : String(error);
    console.error("❌ [verifyAssertion] Network/System failed:", errorMessage);
    return { valid: false, error: errorMessage };
  }
}

```

## FILE: tune64/supabase/functions/rhythm-game-submit-run/_scoring_test.ts

```ts
import { assertEquals, assertThrows } from "https://deno.land/std@0.177.0/testing/asserts.ts";
import { scoreReplayData } from "./_scoring.ts";

const notes = [
  { time: 1.0, lane: 0, type: "tap", duration: 0 },
  { time: 2.0, lane: 1, type: "tap", duration: 0 },
  { time: 3.0, lane: 2, type: "hold", duration: 1.0 },
];

Deno.test("scoreReplayData computes counts, score, combo, accuracy, and coins", () => {
  const scored = scoreReplayData(
    [
      { note_time: 1.0, input_time: 1.02, judgement: "miss", lane: 0 },
      { note_time: 2.0, input_time: 2.08, judgement: "miss", lane: 1 },
      { note_time: 4.0, input_time: 4.20, judgement: "perfect", lane: 2 },
    ],
    notes,
    null,
  );

  assertEquals(scored.perfect, 1);
  assertEquals(scored.great, 1);
  assertEquals(scored.good, 0);
  assertEquals(scored.miss, 1);
  assertEquals(scored.score, 508);
  assertEquals(scored.maxCombo, 2);
  assertEquals(scored.accuracy, 0.6);
  assertEquals(scored.baseCoins, 0.23);
});

Deno.test("scoreReplayData ignores forged client judgement labels", () => {
  const scored = scoreReplayData(
    [
      { note_time: 1.0, input_time: 1.20, judgement: "perfect", lane: 0 },
      { note_time: 2.0, input_time: 2.20, judgement: "perfect", lane: 1 },
      { note_time: 4.0, input_time: 4.20, judgement: "perfect", lane: 2 },
    ],
    notes,
    null,
  );

  assertEquals(scored.perfect, 0);
  assertEquals(scored.miss, 3);
  assertEquals(scored.score, 0);
  assertEquals(scored.baseCoins, 0);
});

Deno.test("scoreReplayData rejects duplicate note events", () => {
  assertThrows(
    () => scoreReplayData(
      [
        { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 0 },
        { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 0 },
        { note_time: 4.0, input_time: 4.0, judgement: "perfect", lane: 2 },
      ],
      notes,
      null,
    ),
    Error,
    "replay_note_not_found",
  );
});

Deno.test("scoreReplayData sorts replay events into chart order before scoring", () => {
  const scored = scoreReplayData(
    [
      { note_time: 2.0, input_time: 2.0, judgement: "perfect", lane: 1 },
      { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 0 },
      { note_time: 4.0, input_time: 4.0, judgement: "perfect", lane: 2 },
    ],
    notes,
    null,
  );

  assertEquals(scored.perfect, 3);
  assertEquals(scored.maxCombo, 3);
  assertEquals(scored.noteCount, 3);
});

Deno.test("scoreReplayData rejects missing replay data", () => {
  assertThrows(
    () => scoreReplayData(undefined, notes, null),
    Error,
    "replay_data_required",
  );
});

Deno.test("scoreReplayData accepts osu!mania 4K lane 3", () => {
  const scored = scoreReplayData(
    [
      { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 3 },
    ],
    [{ time: 1.0, lane: 3, type: "tap", duration: 0 }],
    null,
  );

  assertEquals(scored.perfect, 1);
  assertEquals(scored.noteCount, 1);
});

Deno.test("scoreReplayData rejects replay lane 4", () => {
  assertThrows(
    () => scoreReplayData(
      [
        { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 4 },
      ],
      [{ time: 1.0, lane: 0, type: "tap", duration: 0 }],
      null,
    ),
    Error,
    "replay_invalid_lane",
  );
});

Deno.test("scoreReplayData scores 4-lane chords", () => {
  const scored = scoreReplayData(
    [
      { note_time: 1.0, input_time: 1.0, judgement: "miss", lane: 0 },
      { note_time: 1.0, input_time: 1.0, judgement: "miss", lane: 1 },
      { note_time: 1.0, input_time: 1.0, judgement: "miss", lane: 2 },
      { note_time: 1.0, input_time: 1.0, judgement: "miss", lane: 3 },
    ],
    [
      { time: 1.0, lane: 0, type: "tap", duration: 0 },
      { time: 1.0, lane: 1, type: "tap", duration: 0 },
      { time: 1.0, lane: 2, type: "tap", duration: 0 },
      { time: 1.0, lane: 3, type: "tap", duration: 0 },
    ],
    null,
  );

  assertEquals(scored.perfect, 4);
  assertEquals(scored.maxCombo, 4);
  assertEquals(scored.noteCount, 4);
});

Deno.test("scoreReplayData rejects non-mania chart note types", () => {
  assertThrows(
    () => scoreReplayData(
      [
        { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 0 },
      ],
      [{ time: 1.0, lane: 0, type: "swipe", duration: 0 }],
      null,
    ),
    Error,
    "chart_note_invalid_type",
  );
});

Deno.test("scoreReplayData accepts a validated preview-length subset", () => {
  const scored = scoreReplayData(
    [
      { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 0 },
      { note_time: 2.0, input_time: 2.08, judgement: "perfect", lane: 1 },
    ],
    notes,
    null,
  );

  assertEquals(scored.perfect, 1);
  assertEquals(scored.great, 1);
  assertEquals(scored.noteCount, 2);
  assertEquals(scored.score, 508);
  assertEquals(scored.baseCoins, 0.23);
});

Deno.test("scoreReplayData awards osu-style combo score bonus", () => {
  const scored = scoreReplayData(
    [
      { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 0 },
      { note_time: 2.0, input_time: 2.0, judgement: "perfect", lane: 1 },
      { note_time: 4.0, input_time: 4.0, judgement: "perfect", lane: 2 },
    ],
    notes,
    null,
  );

  assertEquals(scored.score, 936);
  assertEquals(scored.maxCombo, 3);
});

Deno.test("scoreReplayData can score beat-times fallback charts", () => {
  const scored = scoreReplayData(
    [
      { note_time: 1.0, input_time: 1.0, judgement: "perfect", lane: 0 },
      { note_time: 2.0, input_time: 2.06, judgement: "perfect", lane: 0 },
    ],
    null,
    [1.0, 2.0],
  );

  assertEquals(scored.perfect, 1);
  assertEquals(scored.great, 1);
  assertEquals(scored.noteCount, 2);
});

Deno.test("scoreReplayData accepts bounded early input before audio zero", () => {
  const scored = scoreReplayData(
    [
      { note_time: 0.06965986394557823, input_time: -0.02, judgement: "miss", lane: 0 },
    ],
    [{ time: 0.06965986394557823, lane: 0, type: "tap", duration: 0 }],
    null,
  );

  assertEquals(scored.great, 1);
  assertEquals(scored.noteCount, 1);
});

```

## FILE: tune64/supabase/functions/rhythm-game-submit-run/_rewards_test.ts

```ts
import { assertEquals } from "https://deno.land/std@0.177.0/testing/asserts.ts";
import { calculateRhythmCoinsAwarded, rhythmRewardMultiplier } from "./_rewards.ts";

Deno.test("calculateRhythmCoinsAwarded applies free completion floor", () => {
  assertEquals(calculateRhythmCoinsAwarded(2.3, {}, false), 5);
});

Deno.test("calculateRhythmCoinsAwarded keeps average free rewards unchanged above floor", () => {
  assertEquals(calculateRhythmCoinsAwarded(11.5, {}, false), 11.5);
});

Deno.test("calculateRhythmCoinsAwarded applies boost multiplier", () => {
  const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
  assertEquals(calculateRhythmCoinsAwarded(11.5, { boostExpiresAt: tomorrow }, false), 17.25);
});

Deno.test("calculateRhythmCoinsAwarded applies pro multiplier", () => {
  assertEquals(calculateRhythmCoinsAwarded(11.5, { isPro: true }, false), 23);
});

Deno.test("calculateRhythmCoinsAwarded applies pro plus boost multiplier", () => {
  const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
  assertEquals(calculateRhythmCoinsAwarded(11.5, { isPro: true, boostExpiresAt: tomorrow }, false), 34.5);
});

Deno.test("calculateRhythmCoinsAwarded returns zero during cooldown", () => {
  assertEquals(calculateRhythmCoinsAwarded(11.5, { isPro: true }, true), 0);
});

Deno.test("calculateRhythmCoinsAwarded rounds to two decimals", () => {
  const tomorrow = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();
  assertEquals(calculateRhythmCoinsAwarded(10.335, { boostExpiresAt: tomorrow }, false), 15.5);
});

Deno.test("rhythmRewardMultiplier ignores expired boost", () => {
  const yesterday = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
  assertEquals(rhythmRewardMultiplier({ boostExpiresAt: yesterday }), 1);
});

```

## FILE: tune64/supabase/functions/process-high-score/index.ts

```ts
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

/**
 * This function is triggered by a database webhook when a new rhythm_game_runs record is inserted.
 * It checks if the new score beats the previous high score for that track,
 * and if so, sends a push notification to the user who was dethroned.
 */
Deno.serve(async (req) => {
  try {
    const payload = await req.json();
    const newRun = payload.record; // The row just inserted

    if (!newRun || !newRun.track_id || !newRun.user_id || !newRun.score) {
      console.error("Invalid payload structure:", payload);
      return new Response(
        JSON.stringify({ error: "Invalid payload" }),
        { status: 400, headers: { "Content-Type": "application/json" } }
      );
    }

    const supabase = createClient(
      SUPABASE_URL,
      SUPABASE_SERVICE_ROLE_KEY,
      { auth: { autoRefreshToken: false, persistSession: false } }
    );

    // Find the previous high score for this track (excluding the current user)
    const { data: previousHighScore, error: queryError } = await supabase
      .from("rhythm_game_runs")
      .select("user_id, score, id")
      .eq("track_id", newRun.track_id)
      .neq("user_id", newRun.user_id) // Don't notify self
      .order("score", { ascending: false })
      .limit(1)
      .maybeSingle();

    if (queryError) {
      console.error("Error querying previous high score:", queryError);
      return new Response(
        JSON.stringify({ error: "Database query failed" }),
        { status: 500, headers: { "Content-Type": "application/json" } }
      );
    }

    // Check if the new score actually beats the previous high score
    if (previousHighScore && newRun.score > previousHighScore.score) {
      // Get the username of the person who just beat the score (optional, for personalization)
      const { data: newChampionProfile } = await supabase
        .from("profiles")
        .select("username")
        .eq("id", newRun.user_id)
        .maybeSingle();

      const championName = newChampionProfile?.username || "Someone";

      // Get track name for the notification
      const { data: dropData } = await supabase
        .from("user_drops")
        .select("track_name")
        .eq("id", newRun.user_drop_id)
        .maybeSingle();

      const trackName = dropData?.track_name || "this track";

      // Send notification to the dethroned user
      const notificationResponse = await fetch(
        `${SUPABASE_URL}/functions/v1/send-push`,
        {
          method: "POST",
          headers: {
            "Authorization": `Bearer ${SUPABASE_SERVICE_ROLE_KEY}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            userIds: [previousHighScore.user_id],
            title: "👑 You've been dethroned!",
            message: `${championName} just beat your high score on ${trackName}!`,
            data: {
              drop_id: newRun.user_drop_id,
              track_id: newRun.track_id,
              new_score: newRun.score,
              previous_score: previousHighScore.score,
            },
          }),
        }
      );

      if (!notificationResponse.ok) {
        const errorText = await notificationResponse.text();
        console.error("Failed to send notification:", errorText);
        // Don't fail the webhook - notification failure shouldn't break the flow
      } else {
        console.log(
          `✅ Sent dethroned notification to user ${previousHighScore.user_id} for track ${newRun.track_id}`
        );
      }
    } else {
      console.log(
        `ℹ️ New score ${newRun.score} for track ${newRun.track_id} did not beat previous high score (${previousHighScore?.score || "none"})`
      );
    }

    return new Response(
      JSON.stringify({ message: "High score check completed" }),
      { status: 200, headers: { "Content-Type": "application/json" } }
    );
  } catch (error) {
    console.error("Error in process-high-score:", error);
    return new Response(
      JSON.stringify({
        error: error instanceof Error ? error.message : "Unknown error",
      }),
      { status: 500, headers: { "Content-Type": "application/json" } }
    );
  }
});

```

## FILE: tune64/supabase/functions/_utils/supabase.ts

```ts
import { Database } from "./db_types.ts";
import { stripe } from "./stripe.ts";
// Import Supabase client
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.0.0";

// WARNING: The service role key has admin priviliges and should only be used in secure server environments!
const supabaseAdmin = createClient<Database>(
  Deno.env.get("SUPABASE_URL") ?? "",
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""
);

export const fetchSpotifyClientCredentialsToken = async () => {
  const clientId = Deno.env.get("SPOTIFY_CLIENT_ID");
  const clientSecret = Deno.env.get("SPOTIFY_CLIENT_SECRET");

  if (!clientId || !clientSecret) {
    throw new Error("Spotify credentials not configured");
  }

  const response = await fetch("https://accounts.spotify.com/api/token", {
    method: "POST",
    headers: {
      "Content-Type": "application/x-www-form-urlencoded",
      Authorization: `Basic ${btoa(`${clientId}:${clientSecret}`)}`,
    },
    body: "grant_type=client_credentials",
  });

  if (!response.ok) {
    throw new Error(`Failed to get Spotify token: ${response.statusText}`);
  }

  const data = await response.json();
  return data.access_token as string;
};

export const createOrRetrieveCustomer = async (authHeader: string) => {
  // Get JWT from auth header
  const jwt = authHeader.replace("Bearer ", "");
  // Get the user object
  const {
    data: { user },
  } = await supabaseAdmin.auth.getUser(jwt);
  if (!user) throw new Error("No user found for JWT!");

  // Check if the user already has a Stripe customer ID in the Database.
  const { data, error } = await supabaseAdmin
    .from("customers")
    .select("stripe_customer_id")
    .eq("id", user?.id);
  // console.log(
  if (error) throw error;
  if (data?.length === 1) {
    // Exactly one customer found, return it.
    const customer = data[0].stripe_customer_id;
    // console.log(
    return customer;
  }
  if (data?.length === 0) {
    // Create customer object in Stripe.
    const customer = await stripe.customers.create({
      email: user.email,
      metadata: { uid: user.id },
    });
    // console.log(
    // Insert new customer into DB
    await supabaseAdmin
      .from("customers")
      .insert({ id: user.id, stripe_customer_id: customer.id })
      .throwOnError();
    return customer.id;
  } else throw new Error(`Unexpected count of customer rows: ${data?.length}`);
};
```

## FILE: tune64/supabase/migrations/20251117090000_add_rhythm_game_tables.sql

```sql
-- Cache beat data + track rhythm gameplay runs
set check_function_bodies = off;

create table if not exists public.track_rhythm_data (
  track_id text primary key references public.deezer_artist_tracks(track_id) on delete cascade,
  beat_times jsonb not null check (jsonb_typeof(beat_times) = 'array'),
  tempo numeric,
  beat_version text not null default 'v1',
  source text not null default 'lambda',
  analysis_ms integer,
  beat_count integer generated always as (jsonb_array_length(beat_times)) stored,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  last_fetched_at timestamptz not null default timezone('utc'::text, now())
);

comment on table public.track_rhythm_data is 'Caches beat maps for Deezer tracks so rhythm gameplay can load instantly.';
comment on column public.track_rhythm_data.beat_times is 'Array of beat timestamps (in seconds) in ascending order.';
comment on column public.track_rhythm_data.tempo is 'Detected tempo reported by the beat extraction Lambda (BPM).';
comment on column public.track_rhythm_data.source is 'Identifier describing where the beat data was generated (lambda, manual, etc).';
comment on column public.track_rhythm_data.analysis_ms is 'Total analysis runtime reported by the Lambda in milliseconds, useful for diagnostics.';
comment on column public.track_rhythm_data.last_fetched_at is 'Tracks when the beat data was last refreshed from Lambda so stale charts can be reprocessed.';

do $$
begin
  if exists (
    select 1
    from pg_trigger
    where tgname = 'track_rhythm_data_set_updated_at'
      and tgrelid = 'public.track_rhythm_data'::regclass
  ) then
    execute 'drop trigger track_rhythm_data_set_updated_at on public.track_rhythm_data';
  end if;
end;
$$;

create trigger track_rhythm_data_set_updated_at
before update on public.track_rhythm_data
for each row execute function public.update_updated_at_column();

alter table public.track_rhythm_data enable row level security;

create table if not exists public.rhythm_game_runs (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  user_drop_id bigint not null references public.user_drops(id) on delete restrict,
  track_id text not null references public.track_rhythm_data(track_id) on delete restrict,
  beat_version text not null default 'v1',
  note_count integer not null default 0,
  perfect_count integer not null default 0,
  great_count integer not null default 0,
  good_count integer not null default 0,
  miss_count integer not null default 0,
  score integer not null default 0,
  accuracy numeric(6,4) not null default 0,
  max_combo integer not null default 0,
  play_duration_ms integer,
  hit_windows jsonb,
  coins_awarded integer not null default 0,
  run_metadata jsonb,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint rhythm_game_runs_positive_counts check (
    note_count >= 0
    and perfect_count >= 0
    and great_count >= 0
    and good_count >= 0
    and miss_count >= 0
  ),
  constraint rhythm_game_runs_note_totals check (
    note_count >= perfect_count + great_count + good_count + miss_count
  ),
  constraint rhythm_game_runs_non_negative_score check (score >= 0),
  constraint rhythm_game_runs_non_negative_coins check (coins_awarded >= 0),
  constraint rhythm_game_runs_accuracy_range check (accuracy >= 0 and accuracy <= 1.0000),
  constraint rhythm_game_runs_duration_positive check (play_duration_ms is null or play_duration_ms >= 0)
);

comment on table public.rhythm_game_runs is 'Stores every rhythm gameplay attempt so we can audit rewards and show performance history.';
comment on column public.rhythm_game_runs.hit_windows is 'Optional payload describing the hit windows used on the client (perfect/great/etc).';
comment on column public.rhythm_game_runs.run_metadata is 'Free-form JSON for debug data such as device latency, calibration offsets, etc.';

do $$
begin
  if exists (
    select 1
    from pg_trigger
    where tgname = 'rhythm_game_runs_set_updated_at'
      and tgrelid = 'public.rhythm_game_runs'::regclass
  ) then
    execute 'drop trigger rhythm_game_runs_set_updated_at on public.rhythm_game_runs';
  end if;
end;
$$;

create trigger rhythm_game_runs_set_updated_at
before update on public.rhythm_game_runs
for each row execute function public.update_updated_at_column();

create index if not exists idx_rhythm_game_runs_user on public.rhythm_game_runs (user_id, created_at desc);
create index if not exists idx_rhythm_game_runs_track on public.rhythm_game_runs (track_id, created_at desc);

alter table public.rhythm_game_runs enable row level security;

do $$
begin
  if exists (
    select 1
    from pg_policies
    where policyname = 'Users can read their own rhythm runs'
      and tablename = 'rhythm_game_runs'
      and schemaname = 'public'
  ) then
    execute 'drop policy "Users can read their own rhythm runs" on public.rhythm_game_runs';
  end if;
end;
$$;

create policy "Users can read their own rhythm runs" on public.rhythm_game_runs
  for select
  using (auth.uid() = user_id);

```

## FILE: tune64/supabase/migrations/20260612030000_update_rhythm_leaderboard_score_order.sql

```sql
create or replace function public.get_rhythm_track_leaderboard(
  p_track_id text,
  p_limit integer default 100,
  p_best_per_user boolean default true
)
returns table(
  rank bigint,
  user_id uuid,
  username text,
  avatar_url text,
  accuracy numeric,
  score integer,
  max_combo integer,
  perfect_count integer,
  great_count integer,
  good_count integer,
  miss_count integer,
  created_at timestamptz
)
language plpgsql
set search_path to 'public'
as $function$
begin
  if p_best_per_user then
    return query
    with best_runs as (
      select distinct on (r.user_id)
        r.user_id,
        r.accuracy,
        r.score,
        r.max_combo,
        r.perfect_count,
        r.great_count,
        r.good_count,
        r.miss_count,
        r.created_at
      from public.rhythm_game_runs r
      where r.track_id = p_track_id
      order by r.user_id, r.score desc, r.accuracy desc, r.max_combo desc, r.created_at desc
    )
    select row_number() over (
             order by br.score desc, br.accuracy desc, br.max_combo desc, br.created_at desc
           )::bigint,
           br.user_id,
           coalesce(p.username, p.full_name, 'Anonymous') as username,
           p.avatar_url,
           br.accuracy,
           br.score,
           br.max_combo,
           br.perfect_count,
           br.great_count,
           br.good_count,
           br.miss_count,
           br.created_at
    from best_runs br
    left join public.profiles p on p.id = br.user_id
    order by br.score desc, br.accuracy desc, br.max_combo desc, br.created_at desc
    limit p_limit;
  else
    return query
    select row_number() over (
             order by r.score desc, r.accuracy desc, r.max_combo desc, r.created_at desc
           )::bigint,
           r.user_id,
           coalesce(p.username, p.full_name, 'Anonymous') as username,
           p.avatar_url,
           r.accuracy,
           r.score,
           r.max_combo,
           r.perfect_count,
           r.great_count,
           r.good_count,
           r.miss_count,
           r.created_at
    from public.rhythm_game_runs r
    left join public.profiles p on p.id = r.user_id
    where r.track_id = p_track_id
    order by r.score desc, r.accuracy desc, r.max_combo desc, r.created_at desc
    limit p_limit;
  end if;
end;
$function$;

```

## FILE: tune64/supabase/migrations/20260612031500_add_run_id_to_rhythm_leaderboard.sql

```sql
drop function if exists public.get_rhythm_track_leaderboard(text, integer, boolean);

create function public.get_rhythm_track_leaderboard(
  p_track_id text,
  p_limit integer default 100,
  p_best_per_user boolean default true
)
returns table(
  run_id bigint,
  rank bigint,
  user_id uuid,
  username text,
  avatar_url text,
  accuracy numeric,
  score integer,
  max_combo integer,
  perfect_count integer,
  great_count integer,
  good_count integer,
  miss_count integer,
  created_at timestamptz
)
language plpgsql
set search_path to 'public'
as $function$
begin
  if p_best_per_user then
    return query
    with best_runs as (
      select distinct on (r.user_id)
        r.id,
        r.user_id,
        r.accuracy,
        r.score,
        r.max_combo,
        r.perfect_count,
        r.great_count,
        r.good_count,
        r.miss_count,
        r.created_at
      from public.rhythm_game_runs r
      where r.track_id = p_track_id
      order by r.user_id, r.score desc, r.accuracy desc, r.max_combo desc, r.created_at desc
    )
    select br.id as run_id,
           row_number() over (
             order by br.score desc, br.accuracy desc, br.max_combo desc, br.created_at desc
           )::bigint,
           br.user_id,
           coalesce(p.username, p.full_name, 'Anonymous') as username,
           p.avatar_url,
           br.accuracy,
           br.score,
           br.max_combo,
           br.perfect_count,
           br.great_count,
           br.good_count,
           br.miss_count,
           br.created_at
    from best_runs br
    left join public.profiles p on p.id = br.user_id
    order by br.score desc, br.accuracy desc, br.max_combo desc, br.created_at desc
    limit p_limit;
  else
    return query
    select r.id as run_id,
           row_number() over (
             order by r.score desc, r.accuracy desc, r.max_combo desc, r.created_at desc
           )::bigint,
           r.user_id,
           coalesce(p.username, p.full_name, 'Anonymous') as username,
           p.avatar_url,
           r.accuracy,
           r.score,
           r.max_combo,
           r.perfect_count,
           r.great_count,
           r.good_count,
           r.miss_count,
           r.created_at
    from public.rhythm_game_runs r
    left join public.profiles p on p.id = r.user_id
    where r.track_id = p_track_id
    order by r.score desc, r.accuracy desc, r.max_combo desc, r.created_at desc
    limit p_limit;
  end if;
end;
$function$;

grant execute on function public.get_rhythm_track_leaderboard(text, integer, boolean) to authenticated;

```

# Sample Chart Data

## FILE: assets/beats/tunetown-notes.json

```json
{
  "notes": [
    {
      "time": 0.43,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 0.43,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 0.67,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 0.91,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 0.91,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 1.398,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 1.398,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 1.642,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 1.886,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 1.886,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 2.13,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 2.374,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 2.374,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 2.862,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 2.862,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 3.351,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 3.351,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 3.595,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 3.839,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 3.839,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 4.327,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 4.327,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 4.571,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 4.815,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 4.815,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 5.303,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 5.303,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 5.547,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 5.792,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 5.792,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 6.036,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 6.28,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 6.28,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 6.768,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 6.768,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 7.256,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 7.256,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 7.5,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 7.744,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 7.744,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 8.233,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 8.233,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 8.477,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 8.721,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 8.721,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 9.209,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 9.209,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 9.453,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 9.697,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 9.697,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 9.941,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 10.185,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 10.185,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 10.674,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 10.674,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 11.162,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 11.162,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 11.65,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 11.65,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 12.138,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 12.138,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 12.626,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 12.626,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 13.115,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 13.115,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 13.603,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 13.603,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 13.847,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 13.847,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 14.091,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 14.091,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 14.579,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 14.579,
      "lane": 3,
      "type": "hold",
      "dir": null,
      "duration": 0.488
    },
    {
      "time": 15.067,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 15.067,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 15.556,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 15.556,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 15.8,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 16.044,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 16.044,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 16.288,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 16.532,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 16.532,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 16.776,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 17.02,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 17.02,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 17.264,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 17.508,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 17.508,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 17.752,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 17.997,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 17.997,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 18.241,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 18.485,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 18.485,
      "lane": 3,
      "type": "hold",
      "dir": null,
      "duration": 0.488
    },
    {
      "time": 18.973,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 18.973,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 19.461,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 19.461,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 19.949,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 19.949,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 20.438,
      "lane": 2,
      "type": "hold",
      "dir": null,
      "duration": 0.488
    },
    {
      "time": 20.438,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 20.926,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 20.926,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 21.17,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 21.414,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 21.414,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 21.658,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 21.902,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 21.902,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 22.39,
      "lane": 0,
      "type": "hold",
      "dir": null,
      "duration": 0.489
    },
    {
      "time": 22.39,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 22.879,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 22.879,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 23.367,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 23.367,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 23.611,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 23.855,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 23.855,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 24.099,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 24.343,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 24.343,
      "lane": 2,
      "type": "hold",
      "dir": null,
      "duration": 0.488
    },
    {
      "time": 24.831,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 24.831,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 25.32,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 25.32,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 25.564,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 25.808,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 25.808,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 26.052,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 26.296,
      "lane": 1,
      "type": "hold",
      "dir": null,
      "duration": 0.488
    },
    {
      "time": 26.296,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 26.784,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 26.784,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 27.272,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 27.272,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 27.761,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 27.761,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 28.249,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 28.249,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 28.737,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 28.737,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 28.981,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 29.225,
      "lane": 0,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 29.225,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 29.469,
      "lane": 1,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 29.713,
      "lane": 2,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    },
    {
      "time": 29.713,
      "lane": 3,
      "type": "tap",
      "dir": null,
      "duration": 0.0
    }
  ],
  "beat_times": [
    0.43,
    0.67,
    0.91,
    1.398,
    1.642,
    1.886,
    2.13,
    2.374,
    2.862,
    3.351,
    3.595,
    3.839,
    4.327,
    4.571,
    4.815,
    5.303,
    5.547,
    5.792,
    6.036,
    6.28,
    6.768,
    7.256,
    7.5,
    7.744,
    8.233,
    8.477,
    8.721,
    9.209,
    9.453,
    9.697,
    9.941,
    10.185,
    10.674,
    11.162,
    11.65,
    12.138,
    12.626,
    13.115,
    13.603,
    13.847,
    14.091,
    14.579,
    15.067,
    15.556,
    15.8,
    16.044,
    16.288,
    16.532,
    16.776,
    17.02,
    17.264,
    17.508,
    17.752,
    17.997,
    18.241,
    18.485,
    18.973,
    19.461,
    19.949,
    20.438,
    20.926,
    21.17,
    21.414,
    21.658,
    21.902,
    22.39,
    22.879,
    23.367,
    23.611,
    23.855,
    24.099,
    24.343,
    24.831,
    25.32,
    25.564,
    25.808,
    26.052,
    26.296,
    26.784,
    27.272,
    27.761,
    28.249,
    28.737,
    28.981,
    29.225,
    29.469,
    29.713
  ],
  "tempo": 122.95,
  "beat_count": 149,
  "source": "mapperatorinator",
  "keycount": 4,
  "duration": 30.0
}

```

# Legacy / Reference Implementations

These files are not the primary active iOS path, but they may be useful for migration history, native-engine comparison, or Android parity review.

## FILE: TuneTown/Native/RhythmGameEngine.swift

```swift
import Foundation

enum JudgementType: Int {
    case perfect = 4
    case great = 3
    case good = 2
    case okay = 1
    case miss = 0
}

enum SwipeDirection: Int {
    case none = 0
    case up = 1
    case down = 2
    case left = 3
    case right = 4
}

struct JudgementEvent {
    let type: JudgementType
    let lane: Int
    let noteTimeSeconds: Double
    let inputTimeSeconds: Double
    let deltaSeconds: Double
    let coverage: Float
    let detectedDirection: SwipeDirection
}

enum NoteType: Int {
    case tap = 0
    case hold = 1
    case swipe = 2
}

struct ChartNote {
    let timeSeconds: Double
    let lane: Int
    let type: NoteType
    let durationSeconds: Double
    let swipeDirection: SwipeDirection
}

```

## FILE: TuneTown/Native/RhythmGameEngine.h

```cpp
#pragma once

#include <OpenGLES/ES2/gl.h>
#include <array>
#include <vector>
#include <map>

enum class NoteType {
    Tap,
    Hold,
    Swipe,
};

enum class SwipeDirection {
    None,
    Up,
    Down,
    Left,
    Right
};

struct ChartNote {
    double timeSeconds = 0.0;
    int lane = 0;
    double durationSeconds = 0.0;
    NoteType type = NoteType::Tap;
    SwipeDirection swipeDirection = SwipeDirection::None;
};

struct ChartData {
    std::vector<ChartNote> notes;
};

struct GameOptions {
    float travelTimeSeconds = 2.2f;
};

struct NoteState {
    bool hit = false;
    bool missed = false;
    bool isHolding = false;
    double fadeStartSeconds = 0.0;
    double missTimeSeconds = 0.0;
    double holdStartSeconds = 0.0;
    double holdReleaseTargetSeconds = 0.0;
    float holdStartCoverage = 0.0f;
    int holdingPointerId = -1;
};

struct LaneVisualState {
    float hitTimer = 0.0f;
    float missTimer = 0.0f;
};

struct Color {
    float r = 1.0f;
    float g = 1.0f;
    float b = 1.0f;
    float a = 1.0f;
};

struct Vertex {
    float x;
    float y;
    float r;
    float g;
    float b;
    float a;
};

enum class JudgementType {
    Perfect,
    Great,
    Good,
    Okay,
    Miss
};

struct JudgementEvent {
    JudgementType type;
    int lane;
    double noteTimeSeconds;
    double inputTimeSeconds;
    double deltaSeconds;
    float coverage;
    SwipeDirection detectedDirection = SwipeDirection::None;
};

struct TouchState {
    float startX;
    float startY;
    double startTime;
    bool processed; // If true, this touch has already triggered a hit (e.g. Tap)
    int lane = -1;
    int holdNoteIndex = -1;
    bool holdActive = false;
};

class RhythmGameEngine {
public:
    static constexpr int kLaneCount = 4;

    RhythmGameEngine(int width, int height);
    ~RhythmGameEngine();

    void resize(int width, int height);

    void setChart(const ChartData& chart);
    void setOptions(const GameOptions& options);

    void start();
    void stop();

    void update(double audioTimeSeconds);
    void render();

    // Replaces onTouch with more detailed input handling
    // action: 0=DOWN, 1=UP, 2=MOVE (matching Android constants roughly, or custom)
    void onInput(int action, int pointerId, float x, float y, double timeSeconds);

    int pollEvents(JudgementEvent* out, int maxEvents);
    float getAverageAccuracy() const;
    bool isFinished() const;

private:
    void initializeChart();
    void initializeGlResources();
    void releaseGlResources();
    void buildBackground();
    void updateLaneMetrics();
    void drawBackground() const;
    void drawLanes();
    void drawLanePads();
    void drawHitLine();
    void drawHitCircles();
    void drawNotes();
    void drawVertices(const std::vector<Vertex>& vertices, GLenum mode) const;
    void rebuildLaneLookups();
    void advanceLaneCursor(int lane);

    // Input helpers
    int handleTap(int lane, double timeSeconds, float x, float y, int pointerId);
    void handleSwipe(int lane, double timeSeconds, float startX, float startY, float endX, float endY);
    void handleHoldRelease(int noteIndex, int pointerId, double timeSeconds);
    int pickLaneFromX(float normalizedX) const;
    float timeToY(double noteTime) const;
    float overlapRatio(float distance) const;
    void highlightLane(int lane, bool hit);
    void processMisses();
    void enqueueJudgement(JudgementType type, int lane, double noteTime, double inputTime, double delta, float coverage, SwipeDirection detectedDirection = SwipeDirection::None);

    static void addGradientQuad(std::vector<Vertex>& buffer, float left, float top, float right, float bottom, const Color& topColor, const Color& bottomColor);
    static void addSolidQuad(std::vector<Vertex>& buffer, float left, float top, float right, float bottom, const Color& color);
    static void addCircle(std::vector<Vertex>& buffer, float centerX, float centerY, float radius, const Color& color, int segments = 32);
    static void addArrow(std::vector<Vertex>& buffer, float centerX, float centerY, float size, SwipeDirection dir, const Color& color);

    int width_ = 0;
    int height_ = 0;
    bool running_ = false;
    ChartData chart_;
    GameOptions options_;

    // State
    double currentAudioTimeSeconds_ = 0.0;
    double lastUpdateSeconds_ = 0.0;
    bool hasUpdatedOnce_ = false;
    int score_ = 0;
    int combo_ = 0;
    int maxCombo_ = 0;
    float totalAccuracy_ = 0.0f;
    int noteCount_ = 0;

    std::vector<NoteState> noteStates_;
    std::array<LaneVisualState, kLaneCount> laneVisuals_;
    std::vector<JudgementEvent> pendingEvents_;
    std::array<std::vector<size_t>, kLaneCount> laneNoteIndices_;
    std::array<size_t, kLaneCount> laneNextCursor_;
    std::map<int, TouchState> activeTouches_;
    std::array<int, kLaneCount> laneTouchCounts_{};

    // Graphics
    GLuint program_ = 0;
    GLuint vertexBuffer_ = 0;
    GLint positionHandle_ = -1;
    GLint colorHandle_ = -1;
    GLint aspectRatioHandle_ = -1;

    std::vector<Vertex> backgroundVertices_;
    std::vector<Vertex> tempVertices_;

    // Layout metrics
    float laneWidth_ = 0.0f;
    float circleRadius_ = 0.0f;
    float hitCircleCenterY_ = 0.0f;
    std::vector<std::pair<float, float>> laneBounds_;
    std::vector<float> laneCenters_;

    // Constants/Settings
    const float laneAreaWidth_ = 1.8f; // Total width of lanes in normalized coords (unscaled)
    const float laneSpacing_ = 0.02f;
    const float hitLineY_ = -0.6f;
    const float spawnY_ = 1.2f;
    const float lanePadHeight_ = 0.3f;
    const Color backgroundTop_{0.1f, 0.1f, 0.2f, 1.0f};
    const Color backgroundBottom_{0.05f, 0.05f, 0.1f, 1.0f};
    const Color laneBaseColor_{0.2f, 0.2f, 0.25f, 0.6f}; // Visible lane background
    const Color laneHighlightColor_{1.0f, 1.0f, 1.0f, 0.6f}; // Match hit circle highlight color (white)
    const Color laneMissColor_{0.8f, 0.2f, 0.2f, 0.8f};
    const Color laneHoldColor_{1.0f, 1.0f, 1.0f, 0.5f}; // White for hold, matching hit circles
    const Color laneBorderColor_{0.4f, 0.4f, 0.5f, 0.8f}; // Border color for lane dividers - more visible
    const Color hitLineColor_{1.0f, 1.0f, 1.0f, 0.8f};
    const Color noteBodyColor_{0.4f, 0.8f, 1.0f, 1.0f};
    const Color noteOutlineColor_{1.0f, 1.0f, 1.0f, 1.0f};
    const Color hitCircleBase_{1.0f, 1.0f, 1.0f, 0.2f};
    const Color hitCircleHighlight_{1.0f, 1.0f, 1.0f, 0.6f};

    // Judgement Windows (seconds)
    const double missWindow_ = 0.200;

    // Coverage Thresholds (overlap ratio 0.0 to 1.0)
    const float minimumTapCoverage_ = 0.2f;
    const float okayCoverageMin_ = 0.3f;
    const float goodCoverageMin_ = 0.5f;
    const float greatCoverageMin_ = 0.7f;
    const float perfectCoverageMin_ = 0.85f;

    // Swipe constants
    const float minSwipeDistance_ = 0.05f; // Normalized coordinates

    float travelTimeSeconds_ = 2.2f;
};

```

## FILE: TuneTown/Native/RhythmGameEngine.cpp

```cpp
#include "RhythmGameEngine.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <string>
#include <utility>

namespace {
constexpr const char* kTag = "RhythmGameEngine";
constexpr float kHighlightDuration = 0.35f;
constexpr float kMissFlashDuration = 0.4f;
constexpr float kNoteFadeDuration = 0.3f;
constexpr float kPi = 3.1415926535f;
constexpr float kMinSelectionCoverage = 0.05f;
constexpr double kPerfectWindow = 0.050;
constexpr double kGreatWindow = 0.100;
constexpr double kGoodWindow = 0.150;

// Pre-calculated Sin/Cos table for circles (Performance Optimization)
constexpr int kCircleSegments = 24;
std::array<std::pair<float, float>, kCircleSegments + 1> kUnitCircleTable;
bool kTableInitialized = false;

void initMathTables() {
    if (kTableInitialized) return;
    const float step = (2.0f * kPi) / static_cast<float>(kCircleSegments);
    for (int i = 0; i <= kCircleSegments; ++i) {
        float angle = step * static_cast<float>(i);
        kUnitCircleTable[i] = {std::cos(angle), std::sin(angle)};
    }
    kTableInitialized = true;
}

Color mixColor(const Color& from, const Color& to, float t) {
    const float clamped = std::max(0.0f, std::min(1.0f, t));
    Color result{};
    result.r = from.r + (to.r - from.r) * clamped;
    result.g = from.g + (to.g - from.g) * clamped;
    result.b = from.b + (to.b - from.b) * clamped;
    result.a = from.a + (to.a - from.a) * clamped;
    return result;
}

JudgementType judgementForDelta(double deltaSeconds) {
    const double absDelta = std::abs(deltaSeconds);
    if (absDelta <= kPerfectWindow) return JudgementType::Perfect;
    if (absDelta <= kGreatWindow) return JudgementType::Great;
    if (absDelta <= kGoodWindow) return JudgementType::Good;
    return JudgementType::Miss;
}

int pointsForJudgement(JudgementType judgement) {
    switch (judgement) {
        case JudgementType::Perfect: return 300;
        case JudgementType::Great: return 200;
        case JudgementType::Good: return 100;
        case JudgementType::Okay:
        case JudgementType::Miss: return 0;
    }
}

float accuracyForJudgement(JudgementType judgement) {
    switch (judgement) {
        case JudgementType::Perfect: return 1.0f;
        case JudgementType::Great: return 0.8f;
        case JudgementType::Good: return 0.5f;
        case JudgementType::Okay:
        case JudgementType::Miss: return 0.0f;
    }
}

GLuint compileShader(GLenum type, const char* source) {
    GLuint shader = glCreateShader(type);
    glShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    GLint compiled = 0;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
    if (compiled == GL_FALSE) {
        GLint infoLen = 0;
        glGetShaderiv(shader, GL_INFO_LOG_LENGTH, &infoLen);
        std::string info(infoLen, '\0');
        if (infoLen > 1) {
            glGetShaderInfoLog(shader, infoLen, nullptr, info.data());
        }
        fprintf(stderr, "[%s] Shader compile error: %s\n", kTag, info.c_str());
        glDeleteShader(shader);
        return 0;
    }
    return shader;
}

GLuint buildProgram(const char* vertexSrc, const char* fragmentSrc) {
    GLuint vertexShader = compileShader(GL_VERTEX_SHADER, vertexSrc);
    GLuint fragmentShader = compileShader(GL_FRAGMENT_SHADER, fragmentSrc);
    if (vertexShader == 0 || fragmentShader == 0) {
        glDeleteShader(vertexShader);
        glDeleteShader(fragmentShader);
        return 0;
    }

    GLuint program = glCreateProgram();
    glAttachShader(program, vertexShader);
    glAttachShader(program, fragmentShader);
    glLinkProgram(program);

    GLint linked = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (linked == GL_FALSE) {
        GLint infoLen = 0;
        glGetProgramiv(program, GL_INFO_LOG_LENGTH, &infoLen);
        std::string info(infoLen, '\0');
        if (infoLen > 1) {
            glGetProgramInfoLog(program, infoLen, nullptr, info.data());
        }
        fprintf(stderr, "[%s] Program link error: %s\n", kTag, info.c_str());
        glDeleteProgram(program);
        program = 0;
    }

    glDeleteShader(vertexShader);
    glDeleteShader(fragmentShader);
    return program;
}
}  // namespace

RhythmGameEngine::RhythmGameEngine(int width, int height) : width_(width), height_(height) {
    fprintf(stderr, "[%s] Constructor called with width=%d, height=%d\n", kTag, width, height);

    // Initialize pre-calculated math tables for performance
    initMathTables();

    initializeChart();
    fprintf(stderr, "[%s] Chart initialized with %zu notes\n", kTag, chart_.notes.size());
    noteStates_ = std::vector<NoteState>(chart_.notes.size());

    // Performance: Reserve memory to avoid reallocations during gameplay
    pendingEvents_.reserve(128);
    tempVertices_.reserve(4096);
    backgroundVertices_.reserve(6);

    // Don't initialize GL resources here - wait until OpenGL context is ready
    // initializeGlResources() will be called explicitly after context setup
    program_ = 0; // Mark as uninitialized
    buildBackground();
    updateLaneMetrics();
    fprintf(stderr, "[%s] Constructor completed\n", kTag);
}

RhythmGameEngine::~RhythmGameEngine() {
    releaseGlResources();
}

void RhythmGameEngine::initializeChart() {
    chart_.notes.clear();
    // Basic chart for testing if none provided
    double time = 1.0;
    const double beat = 0.4;
    for (int i = 0; i < 48; ++i) {
        ChartNote note{};
        note.timeSeconds = time;
        note.lane = i % kLaneCount;
        note.type = (i % 7 == 0) ? NoteType::Hold : NoteType::Tap;

        if (note.type == NoteType::Hold) {
            note.durationSeconds = 0.8 + 0.15 * (i % 3);
        }
        chart_.notes.push_back(note);
        time += beat;
    }
}

void RhythmGameEngine::initializeGlResources() {
    fprintf(stderr, "[%s] initializeGlResources() called\n", kTag);
    const char* vertexShader = R"(
        attribute vec2 aPosition;
        attribute vec4 aColor;
        uniform float uAspectRatio;
        varying vec4 vColor;
        void main() {
            vec2 pos = aPosition;
            pos.x /= uAspectRatio;
            gl_Position = vec4(pos, 0.0, 1.0);
            vColor = aColor;
        }
    )";

    const char* fragmentShader = R"(
        precision mediump float;
        varying vec4 vColor;
        void main() {
            gl_FragColor = vColor;
        }
    )";

    fprintf(stderr, "[%s] Compiling shaders...\n", kTag);
    program_ = buildProgram(vertexShader, fragmentShader);
    if (program_ == 0) {
        fprintf(stderr, "[%s] ❌ ERROR: Failed to build shader program\n", kTag);
        return;
    }
    fprintf(stderr, "[%s] ✅ Shader program built successfully (program_=%u)\n", kTag, program_);

    positionHandle_ = glGetAttribLocation(program_, "aPosition");
    colorHandle_ = glGetAttribLocation(program_, "aColor");
    aspectRatioHandle_ = glGetUniformLocation(program_, "uAspectRatio");

    glGenBuffers(1, &vertexBuffer_);
}

void RhythmGameEngine::releaseGlResources() {
    if (vertexBuffer_ != 0) {
        glDeleteBuffers(1, &vertexBuffer_);
        vertexBuffer_ = 0;
    }
    if (program_ != 0) {
        glDeleteProgram(program_);
        program_ = 0;
    }
}

void RhythmGameEngine::buildBackground() {
    backgroundVertices_.clear();
    addGradientQuad(backgroundVertices_, -1.0f, 1.0f, 1.0f, -1.0f, backgroundTop_, backgroundBottom_);
}

void RhythmGameEngine::resize(int width, int height) {
    width_ = width;
    height_ = height;
    updateLaneMetrics();
}

void RhythmGameEngine::setChart(const ChartData& chart) {
    fprintf(stderr, "[%s] setChart() called with %zu notes\n", kTag, chart.notes.size());
    chart_ = chart;
    for (auto& note : chart_.notes) {
        note.lane = std::max(0, std::min(kLaneCount - 1, note.lane));
        if (note.type == NoteType::Swipe) {
            note.type = NoteType::Tap;
            note.swipeDirection = SwipeDirection::None;
        }
        if (note.type == NoteType::Hold && note.durationSeconds <= 0.01) {
            note.type = NoteType::Tap;
            note.durationSeconds = 0.0;
        }
    }
    std::sort(chart_.notes.begin(), chart_.notes.end(),
              [](const ChartNote& a, const ChartNote& b) { return a.timeSeconds < b.timeSeconds; });
    noteStates_ = std::vector<NoteState>(chart_.notes.size());
    rebuildLaneLookups();
    pendingEvents_.clear();
    fprintf(stderr, "[%s] setChart() completed\n", kTag);
}

void RhythmGameEngine::setOptions(const GameOptions& options) {
    fprintf(stderr, "[%s] setOptions() called with travelTimeSeconds=%f\n", kTag, options.travelTimeSeconds);
    options_ = options;
    travelTimeSeconds_ = std::max(0.5f, options.travelTimeSeconds);
    fprintf(stderr, "[%s] setOptions() completed, travelTimeSeconds_=%f\n", kTag, travelTimeSeconds_);
}

void RhythmGameEngine::start() {
    running_ = true;
    currentAudioTimeSeconds_ = 0.0;
    lastUpdateSeconds_ = 0.0;
    hasUpdatedOnce_ = false;
    score_ = 0;
    combo_ = 0;
    maxCombo_ = 0;
    totalAccuracy_ = 0.0f;
    noteCount_ = 0;
    for (auto& state : noteStates_) {
        state = {};
    }
    for (auto& lane : laneVisuals_) {
        lane = {};
    }
    for (auto& cursor : laneNextCursor_) {
        cursor = 0;
    }
    for (auto& count : laneTouchCounts_) {
        count = 0;
    }
    pendingEvents_.clear();
    activeTouches_.clear();
}

void RhythmGameEngine::stop() {
    running_ = false;
}

void RhythmGameEngine::update(double audioTimeSeconds) {
    if (!running_) {
        return;
    }
    const double deltaSeconds = hasUpdatedOnce_ ? (audioTimeSeconds - lastUpdateSeconds_) : 0.0;
    hasUpdatedOnce_ = true;
    lastUpdateSeconds_ = audioTimeSeconds;
    currentAudioTimeSeconds_ = audioTimeSeconds;

    const float dt = static_cast<float>(std::max(0.0, deltaSeconds));
    for (auto& lane : laneVisuals_) {
        lane.hitTimer = std::max(0.0f, lane.hitTimer - dt);
        lane.missTimer = std::max(0.0f, lane.missTimer - dt);
    }

    processMisses();
}

void RhythmGameEngine::render() {
    // Lazy initialization: Initialize GL resources when OpenGL context is ready
    if (program_ == 0) {
        fprintf(stderr, "[%s] render() called but program_ is 0, initializing GL resources...\n", kTag);
        initializeGlResources();
        if (program_ == 0) {
            fprintf(stderr, "[%s] ❌ ERROR: Failed to initialize GL resources, skipping render\n", kTag);
            return; // Failed to initialize, skip rendering
        }
        fprintf(stderr, "[%s] ✅ GL resources initialized, proceeding with render\n", kTag);
    }

    glViewport(0, 0, width_, height_);
    glClearColor(backgroundBottom_.r, backgroundBottom_.g, backgroundBottom_.b, backgroundBottom_.a);
    glClear(GL_COLOR_BUFFER_BIT);

    glUseProgram(program_);
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    if (aspectRatioHandle_ >= 0) {
        glUniform1f(aspectRatioHandle_, aspectRatio);
    }
    drawBackground();

    // Batch all dynamic geometry into one draw call
    tempVertices_.clear();

    drawLanes();      // Adds to tempVertices_
    drawHitCircles(); // Adds to tempVertices_
    drawNotes();      // Adds to tempVertices_

    // Draw everything except background in one go
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawBackground() const {
    drawVertices(backgroundVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawLanes() {
    // Note: tempVertices_ is cleared once per frame in render(), not here
    const float top = 1.0f;
    // Extend lanes down to include hit circles with padding
    const float bottom = hitCircleCenterY_ - circleRadius_ - 0.1f;
    const float borderWidth = 0.01f; // Border for lane dividers - more visible

    for (int i = 0; i < kLaneCount; ++i) {
        const auto bounds = laneBounds_[i];
        Color color = laneBaseColor_;
        if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            color = mixColor(color, laneMissColor_, t);
        }
        if (laneVisuals_[i].hitTimer > 0.0f) {
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            // Use hit circle highlight color when tapped
            color = mixColor(color, laneHighlightColor_, t);
        }
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.4f + 0.2f * laneTouchCounts_[i]);
            color = mixColor(color, laneHoldColor_, holdIntensity);
        }
        // Draw the lane background
        addSolidQuad(tempVertices_, bounds.first, top, bounds.second, bottom, color);

        // Draw left border (except for first lane)
        if (i > 0) {
            addSolidQuad(tempVertices_, bounds.first - borderWidth, top, bounds.first, bottom, laneBorderColor_);
        }

        // Draw right border (except for last lane)
        if (i < kLaneCount - 1) {
            addSolidQuad(tempVertices_, bounds.second, top, bounds.second + borderWidth, bottom, laneBorderColor_);
        }
    }

    // Note: drawVertices is called once per frame in render() for all tempVertices_
}

void RhythmGameEngine::drawLanePads() {
    tempVertices_.clear();
    const float padTop = hitLineY_ - 0.02f;
    const float padBottom = std::max(-1.0f, padTop - lanePadHeight_);
    for (int i = 0; i < kLaneCount; ++i) {
        auto bounds = laneBounds_[i];
        Color color = mixColor(laneBaseColor_, laneHighlightColor_, 0.25f);
        if (laneVisuals_[i].hitTimer > 0.0f) {
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            color = mixColor(color, laneHighlightColor_, t);
        } else if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            color = mixColor(color, laneMissColor_, t);
        }
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.5f + 0.15f * laneTouchCounts_[i]);
            color = mixColor(color, laneHoldColor_, holdIntensity);
        }
        addSolidQuad(tempVertices_, bounds.first, padTop, bounds.second, padBottom, color);
    }
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawHitLine() {
    tempVertices_.clear();
    const float lineThickness = 0.01f;
    const float top = hitLineY_;
    const float bottom = hitLineY_ - lineThickness;
    // Use scaled lane width to match the actual lane area
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    const float scaledLaneWidth = laneAreaWidth_ * aspectRatio;
    addSolidQuad(tempVertices_, -scaledLaneWidth * 0.55f, top, scaledLaneWidth * 0.55f, bottom, hitLineColor_);
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawNotes() {
    // Note: tempVertices_ is cleared once per frame in render(), not here
    const float viewTop = spawnY_ + 0.2f;
    const float viewBottom = hitCircleCenterY_ - 1.2f;

    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        const auto& note = chart_.notes[i];
        const auto& state = noteStates_[i];

        // Culling: Skip if hit fade-out animation is done
        if (state.hit && state.fadeStartSeconds > 0.0) {
            const float elapsed = static_cast<float>(currentAudioTimeSeconds_ - state.fadeStartSeconds);
            if (elapsed > kNoteFadeDuration) {
                continue;
            }
        }

        // Culling: Skip if missed animation is done
        if (state.missed &&
            (currentAudioTimeSeconds_ - state.missTimeSeconds > kNoteFadeDuration)) {
            continue;
        }

        const bool isHold = (note.type == NoteType::Hold);
        const float centerY = timeToY(note.timeSeconds);
        float tailY = centerY;
        if (isHold) {
            tailY = timeToY(note.timeSeconds + note.durationSeconds);
        }

        const float maxY = std::max(centerY, tailY);
        const float minY = std::min(centerY, tailY);

        // Culling: Frustum check
        if (maxY < viewBottom) continue; // Passed screen
        if (minY > viewTop) {
            // Because notes are sorted by time, if we see one way above screen, we can stop drawing
            // Optimization: Break early
            break;
        }

        float alpha = 1.0f;
        Color fillColor = noteBodyColor_;

        if (note.type == NoteType::Swipe) {
            fillColor = {0.8f, 0.4f, 1.0f, 1.0f}; // Purple for swipes
        } else if (isHold) {
            fillColor = {1.0f, 0.8f, 0.4f, 1.0f}; // Orange for holds
        }

        // Handle hit notes fade-out
        if (state.hit && state.fadeStartSeconds > 0.0) {
            const float elapsed = static_cast<float>(currentAudioTimeSeconds_ - state.fadeStartSeconds);
            if (elapsed <= kNoteFadeDuration) {
                const float t = 1.0f - (elapsed / kNoteFadeDuration);
                alpha = std::max(0.0f, t);
                // Fade to white/highlight color for successful hits
                fillColor = mixColor(fillColor, laneHighlightColor_, 0.5f * (1.0f - t));
            }
        }

        // Handle missed notes fade-out
        if (state.missed) {
            const float elapsed = static_cast<float>(currentAudioTimeSeconds_ - state.missTimeSeconds);
            if (elapsed > kNoteFadeDuration) {
                continue;
            }
            const float t = 1.0f - (elapsed / kNoteFadeDuration);
            alpha = std::max(0.0f, t);
            fillColor = mixColor(fillColor, laneMissColor_, 0.8f);
        }

        if (isHold && state.isHolding && !state.hit && !state.missed) {
            fillColor = mixColor(fillColor, laneHighlightColor_, 0.3f);
        }

        fillColor.a *= alpha;
        Color outlineColor = noteOutlineColor_;
        outlineColor.a *= alpha;

        const float centerX = laneCenters_[note.lane];
        const float outlineRadius = circleRadius_ * 1.1f;

        if (isHold) {
            const float left = centerX - laneWidth_ * 0.35f;
            const float right = centerX + laneWidth_ * 0.35f;
            addSolidQuad(tempVertices_, left, maxY, right, minY, fillColor);
            addCircle(tempVertices_, centerX, tailY, circleRadius_ * 0.8f, fillColor);
        }

        addCircle(tempVertices_, centerX, centerY, outlineRadius, outlineColor);
        addCircle(tempVertices_, centerX, centerY, circleRadius_, fillColor);

        // Draw Arrow for Swipe Notes (fade out with the note)
        if (note.type == NoteType::Swipe) {
            addArrow(tempVertices_, centerX, centerY, circleRadius_ * 0.7f, note.swipeDirection, outlineColor);
        }
    }
    // Note: drawVertices is called once per frame in render() for all tempVertices_
}

void RhythmGameEngine::drawHitCircles() {
    // Note: tempVertices_ is cleared once per frame in render(), not here
    for (int i = 0; i < kLaneCount; ++i) {
        const float centerX = laneCenters_[i];

        Color baseColor = hitCircleBase_;
        Color outlineColor = noteOutlineColor_;

        // Default scale for the stationary anchor
        float baseScale = 1.0f;

        // --- HANDLE HIT ANIMATION ---
        if (laneVisuals_[i].hitTimer > 0.0f) {
            // t goes from 1.0 (just tapped) down to 0.0 (finished)
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            const float progress = 1.0f - t; // 0.0 -> 1.0

            // 1. THE RIPPLE (The "Fade Out" Effect)
            // Expand from 1.0x to 1.6x size
            const float rippleScale = 1.0f + (0.6f * progress);

            // Fade Alpha from 0.8 to 0.0
            Color rippleColor = hitCircleHighlight_;
            rippleColor.a = 0.8f * t;

            // Draw the ripple (on top for punchier effect)
            addCircle(tempVertices_, centerX, hitCircleCenterY_,
                      circleRadius_ * rippleScale, rippleColor);

            // 2. THE BASE CIRCLE REACTION
            // Flash the base color towards white/highlight
            baseColor = mixColor(baseColor, hitCircleHighlight_, t * 0.5f);

            // Slight recoil: Shrink to 90% size immediately, then grow back to 100%
            baseScale = 0.9f + (0.1f * progress);
        }
        // --- HANDLE MISS ANIMATION ---
        else if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            baseColor = mixColor(baseColor, laneMissColor_, t);
            // Shake effect or slight offset could go here if desired
        }

        // --- HANDLE HOLD PRESSURE ---
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.6f + 0.2f * laneTouchCounts_[i]);
            baseColor = mixColor(baseColor, laneHoldColor_, holdIntensity);
            // While holding, keep it slightly compressed
            if (laneVisuals_[i].hitTimer <= 0.0f) {
                baseScale = 0.95f;
            }
        }

        // Draw the Stationary Anchor Circle
        // We scale the radius by baseScale to give it that "tactile" feel
        addCircle(tempVertices_, centerX, hitCircleCenterY_,
                  circleRadius_ * 1.15f * baseScale, outlineColor);

        addCircle(tempVertices_, centerX, hitCircleCenterY_,
                  circleRadius_ * baseScale, baseColor);
    }
    // Note: drawVertices is called once per frame in render() for all tempVertices_
}

void RhythmGameEngine::addGradientQuad(std::vector<Vertex>& buffer,
                                       float left,
                                       float top,
                                       float right,
                                       float bottom,
                                       const Color& topColor,
                                       const Color& bottomColor) {
    const Vertex v1{left, top, topColor.r, topColor.g, topColor.b, topColor.a};
    const Vertex v2{left, bottom, bottomColor.r, bottomColor.g, bottomColor.b, bottomColor.a};
    const Vertex v3{right, bottom, bottomColor.r, bottomColor.g, bottomColor.b, bottomColor.a};
    const Vertex v4{right, top, topColor.r, topColor.g, topColor.b, topColor.a};

    buffer.insert(buffer.end(), {v1, v2, v3, v1, v3, v4});
}

void RhythmGameEngine::addSolidQuad(std::vector<Vertex>& buffer,
                                    float left,
                                    float top,
                                    float right,
                                    float bottom,
                                    const Color& color) {
    addGradientQuad(buffer, left, top, right, bottom, color, color);
}

void RhythmGameEngine::addCircle(std::vector<Vertex>& buffer,
                                 float centerX,
                                 float centerY,
                                 float radius,
                                 const Color& color,
                                 int segments) {
    if (radius <= 0.0f) {
        return;
    }

    // Optimization: Use pre-calculated table for standard segments, fallback to calculation for custom
    const Vertex center{centerX, centerY, color.r, color.g, color.b, color.a};

    if (segments == 32 || segments == kCircleSegments) {
        // Use pre-calculated table (faster)
        for (int i = 0; i < kCircleSegments; ++i) {
            const Vertex v0{
                centerX + radius * kUnitCircleTable[i].first,
                centerY + radius * kUnitCircleTable[i].second,
                color.r, color.g, color.b, color.a
            };
            const Vertex v1{
                centerX + radius * kUnitCircleTable[i + 1].first,
                centerY + radius * kUnitCircleTable[i + 1].second,
                color.r, color.g, color.b, color.a
            };
            buffer.push_back(center);
            buffer.push_back(v0);
            buffer.push_back(v1);
        }
    } else {
        // Fallback: Calculate for custom segment count
        segments = std::max(segments, 12);
        const float step = (2.0f * kPi) / static_cast<float>(segments);
        for (int i = 0; i < segments; ++i) {
            const float angle0 = step * static_cast<float>(i);
            const float angle1 = step * static_cast<float>(i + 1);
            const Vertex v0{centerX + radius * std::cos(angle0), centerY + radius * std::sin(angle0),
                            color.r, color.g, color.b, color.a};
            const Vertex v1{centerX + radius * std::cos(angle1), centerY + radius * std::sin(angle1),
                            color.r, color.g, color.b, color.a};
            buffer.push_back(center);
            buffer.push_back(v0);
            buffer.push_back(v1);
        }
    }
}

void RhythmGameEngine::addArrow(std::vector<Vertex>& buffer, float centerX, float centerY, float size, SwipeDirection dir, const Color& color) {
    float angle = 0.0f;
    switch (dir) {
        case SwipeDirection::Up: angle = 0.0f; break;
        case SwipeDirection::Down: angle = kPi; break;
        case SwipeDirection::Left: angle = -kPi * 0.5f; break; // -90 degrees points Left (-X)
        case SwipeDirection::Right: angle = kPi * 0.5f; break; // 90 degrees points Right (+X)
        default: return;
    }

    // Simple triangle arrow
    const float cosA = std::cos(angle);
    const float sinA = std::sin(angle);
    const float cosA90 = std::cos(angle + kPi * 0.5f);
    const float sinA90 = std::sin(angle + kPi * 0.5f);

    // Tip
    const float x1 = centerX + size * sinA;
    const float y1 = centerY + size * cosA;
    // Base left
    const float x2 = centerX - size * 0.5f * sinA + size * 0.5f * sinA90;
    const float y2 = centerY - size * 0.5f * cosA + size * 0.5f * cosA90;
    // Base right
    const float x3 = centerX - size * 0.5f * sinA - size * 0.5f * sinA90;
    const float y3 = centerY - size * 0.5f * cosA - size * 0.5f * cosA90;

    const Vertex v1{x1, y1, color.r, color.g, color.b, color.a};
    const Vertex v2{x2, y2, color.r, color.g, color.b, color.a};
    const Vertex v3{x3, y3, color.r, color.g, color.b, color.a};

    buffer.push_back(v1);
    buffer.push_back(v2);
    buffer.push_back(v3);
}

void RhythmGameEngine::highlightLane(int lane, bool hit) {
    if (lane < 0 || lane >= kLaneCount) {
        return;
    }
    if (hit) {
        laneVisuals_[lane].hitTimer = kHighlightDuration;
    } else {
        laneVisuals_[lane].missTimer = kMissFlashDuration;
    }
}

void RhythmGameEngine::processMisses() {
    // Optimization: Use laneNextCursor_ to avoid checking every note every frame
    for (int lane = 0; lane < kLaneCount; ++lane) {
        auto& cursor = laneNextCursor_[lane];
        const auto& indices = laneNoteIndices_[lane];

        // Only check notes starting from the cursor
        for (size_t i = cursor; i < indices.size(); ++i) {
            size_t noteIdx = indices[i];
            const auto& note = chart_.notes[noteIdx];
            auto& state = noteStates_[noteIdx];

            if (state.hit || state.missed) continue;

            // If we find a note in the future, we can stop checking this lane
            if (note.timeSeconds > currentAudioTimeSeconds_ + missWindow_) break;

            if (note.type == NoteType::Hold) {
            if (!state.isHolding) {
                if (currentAudioTimeSeconds_ - note.timeSeconds > missWindow_) {
                    state.missed = true;
                    state.missTimeSeconds = currentAudioTimeSeconds_;
                    combo_ = 0;
                    highlightLane(note.lane, false);
                    totalAccuracy_ += 0.0f;
                    noteCount_++;
                    enqueueJudgement(JudgementType::Miss, note.lane, note.timeSeconds, currentAudioTimeSeconds_,
                                     currentAudioTimeSeconds_ - note.timeSeconds, 0.0f);
                    advanceLaneCursor(note.lane);
                }
            } else {
                const double releaseTarget = (state.holdReleaseTargetSeconds > 0.0)
                                                  ? state.holdReleaseTargetSeconds
                                                  : (note.timeSeconds + note.durationSeconds);
                const int pointerId = state.holdingPointerId;
                const bool pointerActive = (pointerId >= 0) && (activeTouches_.find(pointerId) != activeTouches_.end());
                if (pointerActive && currentAudioTimeSeconds_ >= releaseTarget) {
                    handleHoldRelease(static_cast<int>(noteIdx), pointerId, currentAudioTimeSeconds_);
                    auto touchIt = activeTouches_.find(pointerId);
                    if (touchIt != activeTouches_.end()) {
                        touchIt->second.holdActive = false;
                        touchIt->second.holdNoteIndex = -1;
                        touchIt->second.processed = false;
                    }
                } else if (currentAudioTimeSeconds_ > releaseTarget + missWindow_) {
                    // Gameplay Fix: Only miss if held WAY too long (lenient release)
                    // Allow holding past the end (standard rhythm game behavior)
                    state.isHolding = false;
                    state.holdingPointerId = -1;
                    state.missed = true;
                    state.missTimeSeconds = currentAudioTimeSeconds_;
                    combo_ = 0;
                    highlightLane(note.lane, false);
                    totalAccuracy_ += 0.0f;
                    noteCount_++;
                    enqueueJudgement(JudgementType::Miss, note.lane, releaseTarget, currentAudioTimeSeconds_,
                                     currentAudioTimeSeconds_ - releaseTarget, 0.0f);
                    advanceLaneCursor(note.lane);

                    if (pointerId >= 0) {
                        auto touchIt = activeTouches_.find(pointerId);
                        if (touchIt != activeTouches_.end()) {
                            touchIt->second.holdActive = false;
                            touchIt->second.holdNoteIndex = -1;
                            touchIt->second.processed = false;
                        }
                    }
                }
            }
            continue;
        }

        // Tap/Swipe miss
        if (currentAudioTimeSeconds_ - note.timeSeconds > missWindow_) {
            state.missed = true;
            state.missTimeSeconds = currentAudioTimeSeconds_;
            combo_ = 0;
            highlightLane(note.lane, false);
            // Track missed notes with 0% accuracy
            totalAccuracy_ += 0.0f;
            noteCount_++;
            enqueueJudgement(JudgementType::Miss, note.lane, note.timeSeconds, currentAudioTimeSeconds_,
                             currentAudioTimeSeconds_ - note.timeSeconds, 0.0f);
            advanceLaneCursor(note.lane);
        }
        }
    }
}

float RhythmGameEngine::timeToY(double noteTime) const {
    const double relative = noteTime - currentAudioTimeSeconds_;
    const float travelDistance = spawnY_ - hitCircleCenterY_;
    return hitCircleCenterY_ + static_cast<float>((relative / travelTimeSeconds_) * travelDistance);
}

int RhythmGameEngine::pickLaneFromX(float normalizedX) const {
    for (int i = 0; i < static_cast<int>(laneBounds_.size()); ++i) {
        if (normalizedX >= laneBounds_[i].first && normalizedX <= laneBounds_[i].second) {
            return i;
        }
    }
    return -1;
}

float RhythmGameEngine::overlapRatio(float distance) const {
    const float radius = circleRadius_;
    if (radius <= 0.0f) {
        return 0.0f;
    }
    const float r = radius;
    const float clamped = std::max(0.0f, std::min(distance, r * 2.0f));
    if (clamped <= 0.0f) {
        return 1.0f;
    }
    if (clamped >= r * 2.0f) {
        return 0.0f;
    }
    const float term1 = 2.0f * r * r * std::acos(clamped / (2.0f * r));
    const float term2 = 0.5f * clamped * std::sqrt(std::max(0.0f, 4.0f * r * r - clamped * clamped));
    const float overlapArea = term1 - term2;
    const float circleArea = kPi * r * r;
    return overlapArea / circleArea;
}

void RhythmGameEngine::drawVertices(const std::vector<Vertex>& vertices, GLenum mode) const {
    if (vertices.empty() || program_ == 0 || vertexBuffer_ == 0) {
        return;
    }

    glBindBuffer(GL_ARRAY_BUFFER, vertexBuffer_);
    glBufferData(GL_ARRAY_BUFFER, vertices.size() * sizeof(Vertex), vertices.data(), GL_DYNAMIC_DRAW);
    glEnableVertexAttribArray(positionHandle_);
    glVertexAttribPointer(positionHandle_, 2, GL_FLOAT, GL_FALSE, sizeof(Vertex), reinterpret_cast<void*>(0));
    glEnableVertexAttribArray(colorHandle_);
    glVertexAttribPointer(colorHandle_, 4, GL_FLOAT, GL_FALSE, sizeof(Vertex), reinterpret_cast<void*>(sizeof(float) * 2));
    glDrawArrays(mode, 0, static_cast<GLsizei>(vertices.size()));
    glDisableVertexAttribArray(positionHandle_);
    glDisableVertexAttribArray(colorHandle_);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

float RhythmGameEngine::getAverageAccuracy() const {
    if (noteCount_ == 0) {
        return 0.0f;
    }
    return (totalAccuracy_ / static_cast<float>(noteCount_)) * 100.0f;
}

bool RhythmGameEngine::isFinished() const {
    if (chart_.notes.empty()) {
        return false; // Or true if empty chart means finished immediately
    }
    // Get the last note's time (assuming sorted)
    const double lastNoteTime = chart_.notes.back().timeSeconds;
    // Add some buffer (e.g. 2 seconds) after the last note
    return currentAudioTimeSeconds_ > (lastNoteTime + 2.0);
}

void RhythmGameEngine::updateLaneMetrics() {
    laneBounds_.clear();
    laneCenters_.clear();
    // Scale lane area width by aspect ratio to account for shader transformation
    // The shader divides X by aspectRatio, so we need to scale down for portrait screens
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    const float scaledLaneWidth = laneAreaWidth_ * aspectRatio;
    const float totalWidth = scaledLaneWidth;
    laneWidth_ = (totalWidth - laneSpacing_ * (kLaneCount - 1)) / kLaneCount;
    const float start = -totalWidth * 0.5f;
    for (int i = 0; i < kLaneCount; ++i) {
        const float left = start + i * (laneWidth_ + laneSpacing_);
        const float right = left + laneWidth_;
        laneBounds_.push_back({left, right});
        laneCenters_.push_back((left + right) * 0.5f);
    }
    circleRadius_ = laneWidth_ * 0.35f;
    // Position hit circles at the hit line, centered on the lanes
    hitCircleCenterY_ = hitLineY_;
}

void RhythmGameEngine::onInput(int action, int pointerId, float x, float y, double timeSeconds) {
    if (!running_ || width_ <= 0 || height_ <= 0) {
        return;
    }

    // Normalize X coordinate and account for aspect ratio transformation in shader
    // The shader divides X by aspectRatio, so we need to multiply by aspectRatio here
    const float aspectRatio = static_cast<float>(width_) / static_cast<float>(height_);
    const float normalizedX = ((x / static_cast<float>(width_)) * 2.0f - 1.0f) * aspectRatio;
    // Normalize Y: 0 (top) to height (bottom) -> 1.0 to -1.0
    const float normalizedY = 1.0f - (y / static_cast<float>(height_)) * 2.0f;

    if (action == 0) { // ACTION_DOWN
        TouchState touch{normalizedX, normalizedY, timeSeconds, false};
        touch.lane = pickLaneFromX(normalizedX);
        if (touch.lane < 0) {
            combo_ = 0;
        } else {
            laneTouchCounts_[touch.lane] += 1;
            const int holdIndex = handleTap(touch.lane, timeSeconds, normalizedX, normalizedY, pointerId);
            if (holdIndex >= 0) {
                touch.holdNoteIndex = holdIndex;
                touch.holdActive = true;
                touch.processed = true;
            }
        }
        activeTouches_[pointerId] = touch;
    } else if (action == 1) { // ACTION_UP
        auto it = activeTouches_.find(pointerId);
        if (it != activeTouches_.end()) {
            if (it->second.holdActive && it->second.holdNoteIndex >= 0) {
                handleHoldRelease(it->second.holdNoteIndex, pointerId, timeSeconds);
            }
            if (it->second.lane >= 0) {
                laneTouchCounts_[it->second.lane] = std::max(0, laneTouchCounts_[it->second.lane] - 1);
            }
            activeTouches_.erase(it);
        }
    } else if (action == 2) { // ACTION_MOVE
        auto it = activeTouches_.find(pointerId);
        if (it != activeTouches_.end()) {
            TouchState& state = it->second;
            if (!state.processed) {
                const float dx = normalizedX - state.startX;
                const float dy = normalizedY - state.startY;
                const float dist = std::sqrt(dx * dx + dy * dy);
                if (dist > minSwipeDistance_) {
                    const int lane = (state.lane >= 0) ? state.lane : pickLaneFromX(state.startX);
                    if (lane >= 0) {
                        handleSwipe(lane, timeSeconds, state.startX, state.startY, normalizedX, normalizedY);
                    }
                    state.processed = true;
                }
            }
        }
    }
}

int RhythmGameEngine::handleTap(int lane, double timeSeconds, float x, float y, int pointerId) {
    if (lane < 0 || lane >= kLaneCount) return -1;

    // Optimization: Only check notes in the relevant lane starting from cursor
    const auto& indices = laneNoteIndices_[lane];
    size_t startCursor = laneNextCursor_[lane];

    size_t bestIndex = chart_.notes.size();
    double bestAbsDelta = missWindow_ + 1.0;

    for (size_t i = startCursor; i < indices.size(); ++i) {
        size_t noteIdx = indices[i];
        const auto& note = chart_.notes[noteIdx];
        auto& state = noteStates_[noteIdx];

        // Break early if note is too far in future
        if (note.timeSeconds > timeSeconds + missWindow_) break;

        // Only check for Tap or Hold notes on touch down
        if (state.hit || state.missed || state.isHolding || note.type == NoteType::Swipe) {
            continue;
        }
        const double signedDelta = timeSeconds - note.timeSeconds;
        const double absDelta = std::abs(signedDelta);
        if (absDelta > missWindow_) {
            continue;
        }
        if (absDelta < bestAbsDelta) {
            bestAbsDelta = absDelta;
            bestIndex = noteIdx;
        }
    }

    if (bestIndex == chart_.notes.size()) {
        highlightLane(lane, false);
        combo_ = 0;
        return -1;
    }

    auto& state = noteStates_[bestIndex];
    const auto& note = chart_.notes[bestIndex];
    const double signedDelta = timeSeconds - note.timeSeconds;
    const JudgementType resultType = judgementForDelta(signedDelta);

    if (note.type == NoteType::Hold) {
        if (resultType == JudgementType::Miss) {
            state.hit = false;
            state.missed = true;
            state.missTimeSeconds = timeSeconds;
            highlightLane(lane, false);
            combo_ = 0;
            totalAccuracy_ += 0.0f;
            noteCount_++;
            enqueueJudgement(JudgementType::Miss, lane, note.timeSeconds, timeSeconds, signedDelta, 0.0f);
            advanceLaneCursor(lane);
            return -1;
        }

        state.isHolding = true;
        state.holdStartSeconds = timeSeconds;
        state.holdReleaseTargetSeconds = note.timeSeconds + note.durationSeconds;
        state.holdStartCoverage = accuracyForJudgement(resultType);
        state.holdingPointerId = pointerId;
        highlightLane(lane, true);
        return static_cast<int>(bestIndex);
    }

    const bool isSuccessfulHit = resultType != JudgementType::Miss;
    score_ += pointsForJudgement(resultType);

    if (isSuccessfulHit) {
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);
    } else {
        state.hit = false;
        state.missed = true;
        state.missTimeSeconds = timeSeconds;
        highlightLane(lane, false);
        combo_ = 0;
    }

    const float accuracy = accuracyForJudgement(resultType);
    totalAccuracy_ += accuracy;
    noteCount_++;
    enqueueJudgement(resultType, lane, note.timeSeconds, timeSeconds, signedDelta, accuracy);
    advanceLaneCursor(lane);
    return -1;
}

void RhythmGameEngine::handleSwipe(int lane, double timeSeconds, float startX, float startY, float endX, float endY) {
    if (lane < 0 || lane >= kLaneCount) return;

    const float dx = endX - startX;
    const float dy = endY - startY;

    // Optimization: Only check notes in the relevant lane starting from cursor
    const auto& indices = laneNoteIndices_[lane];
    size_t startCursor = laneNextCursor_[lane];

    size_t bestIndex = chart_.notes.size();
    float bestCoverage = 0.0f;
    float bestDistance = 10.0f;

    // Allow +/- 60 degrees tolerance (tan(60) approx 1.732)
    // This allows diagonal swipes to register for both adjacent directions
    const float kSwipeToleranceRatio = 1.732f;

    for (size_t i = startCursor; i < indices.size(); ++i) {
        size_t noteIdx = indices[i];
        const auto& note = chart_.notes[noteIdx];
        auto& state = noteStates_[noteIdx];

        // Break early if note is too far in future
        if (note.timeSeconds > timeSeconds + missWindow_) break;

        // Only check for Swipe notes
        if (state.hit || state.missed || note.type != NoteType::Swipe) {
            continue;
        }
        const float centerY = timeToY(note.timeSeconds);
        const float distance = std::fabs(centerY - hitCircleCenterY_);
        const float coverage = overlapRatio(distance);

        if (coverage < kMinSelectionCoverage) {
            continue;
        }

        // Check if input matches note direction with tolerance
        bool directionMatch = false;
        switch (note.swipeDirection) {
            case SwipeDirection::Right:
                if (dx > 0 && std::abs(dy) < dx * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Left:
                if (dx < 0 && std::abs(dy) < -dx * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Up:
                if (dy > 0 && std::abs(dx) < dy * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Down:
                if (dy < 0 && std::abs(dx) < -dy * kSwipeToleranceRatio) directionMatch = true;
                break;
            default:
                break;
        }

        if (!directionMatch) {
            continue;
        }

        if (coverage > bestCoverage || (std::abs(coverage - bestCoverage) < 1e-3f && distance < bestDistance)) {
            bestCoverage = coverage;
            bestDistance = distance;
            bestIndex = noteIdx;
        }
    }

    if (bestIndex == chart_.notes.size()) {
        return; // Swipes that miss just don't register as anything
    }

    auto& state = noteStates_[bestIndex];
    const auto& note = chart_.notes[bestIndex];

    // Swipes are generally lenient on timing if direction is correct, but let's apply same thresholds
    if (bestCoverage < minimumTapCoverage_) {
        // Too early/late
        return;
    }

    JudgementType resultType = JudgementType::Miss;
    bool isSuccessfulHit = false;
    if (bestCoverage >= perfectCoverageMin_) {
        resultType = JudgementType::Perfect;
        isSuccessfulHit = true;
        score_ += 300;
    } else if (bestCoverage >= greatCoverageMin_) {
        resultType = JudgementType::Great;
        isSuccessfulHit = true;
        score_ += 200;
    } else if (bestCoverage >= goodCoverageMin_) {
        resultType = JudgementType::Good;
        isSuccessfulHit = true;
        score_ += 100;
    } else if (bestCoverage >= okayCoverageMin_) {
        resultType = JudgementType::Okay;
        isSuccessfulHit = true;
        score_ += 50;
    }

    if (isSuccessfulHit) {
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);

        const double signedDelta = timeSeconds - note.timeSeconds;
        totalAccuracy_ += bestCoverage;
        noteCount_++;

        // Determine dominant direction for debug purposes
        SwipeDirection debugDir = SwipeDirection::None;
        if (std::abs(dx) > std::abs(dy)) {
            debugDir = (dx > 0) ? SwipeDirection::Right : SwipeDirection::Left;
        } else {
            debugDir = (dy > 0) ? SwipeDirection::Up : SwipeDirection::Down;
        }

        enqueueJudgement(resultType, lane, note.timeSeconds, timeSeconds, signedDelta, bestCoverage, debugDir);
        advanceLaneCursor(lane);
    }
}

void RhythmGameEngine::handleHoldRelease(int noteIndex, int pointerId, double timeSeconds) {
    if (noteIndex < 0 || noteIndex >= static_cast<int>(chart_.notes.size())) {
        return;
    }
    auto& state = noteStates_[noteIndex];
    const auto& note = chart_.notes[noteIndex];
    if (!state.isHolding || state.holdingPointerId != pointerId) {
        return;
    }

    state.isHolding = false;
    state.holdingPointerId = -1;

    const double releaseTarget = (state.holdReleaseTargetSeconds > 0.0)
                                     ? state.holdReleaseTargetSeconds
                                     : (note.timeSeconds + note.durationSeconds);
    const double signedDelta = timeSeconds - releaseTarget;
    const JudgementType resultType = judgementForDelta(signedDelta);

    if (resultType != JudgementType::Miss) {
        const float finalAccuracy = std::min(state.holdStartCoverage, accuracyForJudgement(resultType));
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(note.lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);
        score_ += pointsForJudgement(resultType);
        totalAccuracy_ += finalAccuracy;
        noteCount_++;
        enqueueJudgement(resultType, note.lane, releaseTarget, timeSeconds, signedDelta, finalAccuracy);
        advanceLaneCursor(note.lane);
        return;
    }

    // Released too early - Miss
    state.hit = false;
    state.missed = true;
    state.missTimeSeconds = timeSeconds;
    highlightLane(note.lane, false);
    combo_ = 0;
    totalAccuracy_ += 0.0f;
    noteCount_++;
    enqueueJudgement(JudgementType::Miss, note.lane, releaseTarget, timeSeconds, signedDelta, 0.0f);
    advanceLaneCursor(note.lane);
}

void RhythmGameEngine::enqueueJudgement(JudgementType type,
                                        int lane,
                                        double noteTime,
                                        double inputTime,
                                        double delta,
                                        float coverage,
                                        SwipeDirection detectedDirection) {
    pendingEvents_.push_back(JudgementEvent{type, lane, noteTime, inputTime, delta, coverage, detectedDirection});
    constexpr size_t kMaxEvents = 128;
    if (pendingEvents_.size() > kMaxEvents) {
        pendingEvents_.erase(pendingEvents_.begin(),
                             pendingEvents_.begin() + static_cast<long>(pendingEvents_.size() - kMaxEvents));
    }
}

int RhythmGameEngine::pollEvents(JudgementEvent* out, int maxEvents) {
    if (!out || maxEvents <= 0 || pendingEvents_.empty()) {
        return 0;
    }

    const int available = static_cast<int>(pendingEvents_.size());
    const int toCopy = std::min(maxEvents, available);

    // Memcpy is faster than loop for POD types
    std::memcpy(out, pendingEvents_.data(), toCopy * sizeof(JudgementEvent));

    // If we consumed everything, just clear (fast)
    if (toCopy == available) {
        pendingEvents_.clear();
    } else {
        // If we only consumed part, we still have to shift,
        // but this case happens rarely if maxEvents is large enough
        pendingEvents_.erase(pendingEvents_.begin(), pendingEvents_.begin() + toCopy);
    }
    return toCopy;
}

void RhythmGameEngine::rebuildLaneLookups() {
    for (auto& list : laneNoteIndices_) {
        list.clear();
    }
    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        int lane = chart_.notes[i].lane;
        laneNoteIndices_[lane].push_back(i);
    }
    for (auto& cursor : laneNextCursor_) {
        cursor = 0;
    }
}

void RhythmGameEngine::advanceLaneCursor(int lane) {
    if (lane < 0 || lane >= kLaneCount) {
        return;
    }
    auto& cursor = laneNextCursor_[lane];
    auto& laneList = laneNoteIndices_[lane];
    while (cursor < laneList.size()) {
        size_t noteIndex = laneList[cursor];
        const auto& state = noteStates_[noteIndex];
        if (!state.hit && !state.missed) {
            break;
        }
        ++cursor;
    }
}

```

## FILE: TuneTown/Native/RhythmGameEngineBridge.h

```objc
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, RhythmGameJudgementType) {
    RhythmGameJudgementTypePerfect = 4,
    RhythmGameJudgementTypeGreat = 3,
    RhythmGameJudgementTypeGood = 2,
    RhythmGameJudgementTypeOkay = 1,
    RhythmGameJudgementTypeMiss = 0
};

typedef NS_ENUM(NSInteger, RhythmGameSwipeDirection) {
    RhythmGameSwipeDirectionNone = 0,
    RhythmGameSwipeDirectionUp = 1,
    RhythmGameSwipeDirectionDown = 2,
    RhythmGameSwipeDirectionLeft = 3,
    RhythmGameSwipeDirectionRight = 4
};

@interface RhythmGameJudgementEvent : NSObject
@property (nonatomic, assign) RhythmGameJudgementType type;
@property (nonatomic, assign) NSInteger lane;
@property (nonatomic, assign) double noteTimeSeconds;
@property (nonatomic, assign) double inputTimeSeconds;
@property (nonatomic, assign) double deltaSeconds;
@property (nonatomic, assign) float coverage;
@property (nonatomic, assign) RhythmGameSwipeDirection detectedDirection;
@end

@interface RhythmGameEngineBridge : NSObject

- (instancetype)initWithWidth:(int)width height:(int)height;
- (void)resizeWithWidth:(int)width height:(int)height;

- (void)setChartWithTimes:(NSArray<NSNumber *> *)times
                     lanes:(NSArray<NSNumber *> *)lanes
                     types:(NSArray<NSNumber *> *)types
                 durations:(NSArray<NSNumber *> *)durations
                directions:(NSArray<NSNumber *> *)directions;

- (void)setOptionsWithTravelTimeSeconds:(float)travelTimeSeconds;
- (void)start;
- (void)stop;
- (void)restart;

- (void)updateWithAudioTimeSeconds:(double)audioTimeSeconds;
- (void)render;

- (void)onInputWithAction:(int)action
                pointerId:(int)pointerId
                        x:(float)x
                        y:(float)y
            timeSeconds:(double)timeSeconds;

- (NSArray<RhythmGameJudgementEvent *> *)pollEvents;
- (float)getAverageAccuracy;
- (BOOL)isFinished;

@end

NS_ASSUME_NONNULL_END


```

## FILE: TuneTown/Native/RhythmGameEngineBridge.mm

```objc
#import "RhythmGameEngineBridge.h"
#import <OpenGLES/ES2/gl.h>

// Include C++ header - this file is .mm so it's compiled as Objective-C++
#include "RhythmGameEngine.h"

@implementation RhythmGameJudgementEvent
@end

@interface RhythmGameEngineBridge () {
    RhythmGameEngine* _engine;
}
@end

@implementation RhythmGameEngineBridge

- (instancetype)initWithWidth:(int)width height:(int)height {
    NSLog(@"🎮 [RhythmGameEngineBridge] initWithWidth:%d height:%d called", width, height);
    self = [super init];
    if (self) {
        NSLog(@"🎮 [RhythmGameEngineBridge] Creating C++ engine...");
        _engine = new RhythmGameEngine(width, height);
        NSLog(@"🎮 [RhythmGameEngineBridge] C++ engine created (not started yet - will start after countdown)");
        // Don't start the engine here - it will be started after the countdown
    }
    return self;
}

- (void)dealloc {
    if (_engine) {
        delete _engine;
        _engine = nullptr;
    }
}

- (void)resizeWithWidth:(int)width height:(int)height {
    if (_engine) {
        _engine->resize(width, height);
    }
}

- (void)setChartWithTimes:(NSArray<NSNumber *> *)times
                     lanes:(NSArray<NSNumber *> *)lanes
                     types:(NSArray<NSNumber *> *)types
                 durations:(NSArray<NSNumber *> *)durations
                directions:(NSArray<NSNumber *> *)directions {
    NSLog(@"🎮 [RhythmGameEngineBridge] setChartWithTimes called with %lu notes", (unsigned long)times.count);
    if (!_engine || times.count == 0) {
        NSLog(@"❌ [RhythmGameEngineBridge] ERROR: Engine is nil or no notes provided");
        return;
    }

    const NSUInteger count = times.count;
    if (lanes.count < count || types.count < count || durations.count < count || directions.count < count) {
        return;
    }

    ChartData chart;
    chart.notes.reserve(static_cast<size_t>(count));

    for (NSUInteger i = 0; i < count; ++i) {
        ChartNote note{};
        note.timeSeconds = times[i].doubleValue;
        note.lane = lanes[i].intValue;

        const int typeVal = types[i].intValue;
        if (typeVal == 1) {
            note.type = NoteType::Hold;
        } else if (typeVal == 2) {
            note.type = NoteType::Swipe;
        } else {
            note.type = NoteType::Tap;
        }

        note.durationSeconds = durations[i].doubleValue;
        note.swipeDirection = static_cast<::SwipeDirection>(directions[i].intValue);
        chart.notes.push_back(note);
    }

    _engine->setChart(chart);
    NSLog(@"🎮 [RhythmGameEngineBridge] Chart set successfully with %lu notes", (unsigned long)count);
}

- (void)setOptionsWithTravelTimeSeconds:(float)travelTimeSeconds {
    NSLog(@"🎮 [RhythmGameEngineBridge] setOptionsWithTravelTimeSeconds called with %f", travelTimeSeconds);
    if (_engine) {
        GameOptions options;
        options.travelTimeSeconds = travelTimeSeconds;
        _engine->setOptions(options);
        NSLog(@"🎮 [RhythmGameEngineBridge] Options set successfully");
    } else {
        NSLog(@"❌ [RhythmGameEngineBridge] ERROR: Engine is nil");
    }
}

- (void)start {
    NSLog(@"🎮 [RhythmGameEngineBridge] start() called");
    if (_engine) {
        _engine->start();
        NSLog(@"🎮 [RhythmGameEngineBridge] start() completed");
    } else {
        NSLog(@"❌ [RhythmGameEngineBridge] ERROR: Engine is nil");
    }
}

- (void)stop {
    if (_engine) {
        _engine->stop();
    }
}

- (void)restart {
    if (_engine) {
        _engine->start();
    }
}

- (void)updateWithAudioTimeSeconds:(double)audioTimeSeconds {
    if (_engine) {
        _engine->update(audioTimeSeconds);
    }
}

- (void)render {
    if (_engine) {
        _engine->render();
    }
}

- (void)onInputWithAction:(int)action
                pointerId:(int)pointerId
                        x:(float)x
                        y:(float)y
            timeSeconds:(double)timeSeconds {
    if (_engine) {
        _engine->onInput(action, pointerId, x, y, timeSeconds);
    }
}

- (NSArray<RhythmGameJudgementEvent *> *)pollEvents {
    if (!_engine) {
        return @[];
    }

    constexpr int kMaxEvents = 64;
    ::JudgementEvent cppEvents[kMaxEvents];
    const int count = _engine->pollEvents(cppEvents, kMaxEvents);

    if (count <= 0) {
        return @[];
    }

    NSMutableArray<RhythmGameJudgementEvent *> *result = [NSMutableArray arrayWithCapacity:count];
    for (int i = 0; i < count; ++i) {
        RhythmGameJudgementEvent *event = [[RhythmGameJudgementEvent alloc] init];
        const auto& cppEvent = cppEvents[i];

        // Convert C++ JudgementType to Objective-C enum
        switch (cppEvent.type) {
            case ::JudgementType::Perfect:
                event.type = RhythmGameJudgementTypePerfect;
                break;
            case ::JudgementType::Great:
                event.type = RhythmGameJudgementTypeGreat;
                break;
            case ::JudgementType::Good:
                event.type = RhythmGameJudgementTypeGood;
                break;
            case ::JudgementType::Okay:
                event.type = RhythmGameJudgementTypeOkay;
                break;
            case ::JudgementType::Miss:
                event.type = RhythmGameJudgementTypeMiss;
                break;
        }

        event.lane = cppEvent.lane;
        event.noteTimeSeconds = cppEvent.noteTimeSeconds;
        event.inputTimeSeconds = cppEvent.inputTimeSeconds;
        event.deltaSeconds = cppEvent.deltaSeconds;
        event.coverage = cppEvent.coverage;
        event.detectedDirection = static_cast<RhythmGameSwipeDirection>(static_cast<int>(cppEvent.detectedDirection));

        [result addObject:event];
    }

    return result;
}

- (float)getAverageAccuracy {
    if (_engine) {
        return _engine->getAverageAccuracy();
    }
    return 0.0f;
}

- (BOOL)isFinished {
    if (_engine) {
        return _engine->isFinished();
    }
    return NO;
}

@end


```

## FILE: TuneTown/Native/RhythmShaders.metal

```metal
#include <metal_stdlib>
using namespace metal;

struct RhythmVertexIn {
    float2 position;
    float4 color;
    float emissive;
};

struct RhythmDiamondInstance {
    float2 top;
    float2 left;
    float2 right;
    float2 bottom;
    float4 topColor;
    float4 bottomColor;
    float emissive;
};

struct RhythmParticleInstance {
    float2 center;
    float2 halfSize;
    float4 color;
    float emissive;
    float rotation;
};

struct RhythmVertexOut {
    float4 position [[position]];
    float4 color;
    float emissive;
};

struct RhythmFragmentOut {
    float4 scene [[color(0)]];
    float4 bright [[color(1)]];
};

struct RhythmFullscreenOut {
    float4 position [[position]];
    float2 uv;
};

struct RhythmBloomUniforms {
    float2 texelSize;
    float2 direction;
    float intensity;
    float threshold;
};

struct RhythmBackdropUniforms {
    float2 textureSize;
    float2 drawableSize;
    float3 tint;
    float opacity;
};

constexpr sampler rhythmPostSampler(coord::normalized, address::clamp_to_edge, filter::linear);

vertex RhythmVertexOut rhythm_vertex(
    uint vertexID [[vertex_id]],
    constant RhythmVertexIn *vertices [[buffer(0)]]
) {
    RhythmVertexIn inputVertex = vertices[vertexID];
    RhythmVertexOut out;
    out.position = float4(inputVertex.position, 0.0, 1.0);
    out.color = inputVertex.color;
    out.emissive = inputVertex.emissive;
    return out;
}

vertex RhythmVertexOut rhythm_diamond_instance_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant RhythmDiamondInstance *instances [[buffer(0)]]
) {
    RhythmDiamondInstance instance = instances[instanceID];
    uint localID = vertexID % 6;
    float4 midColor = (instance.topColor + instance.bottomColor) * 0.5;

    RhythmVertexOut out;
    switch (localID) {
    case 0:
        out.position = float4(instance.top, 0.0, 1.0);
        out.color = instance.topColor;
        break;
    case 1:
        out.position = float4(instance.left, 0.0, 1.0);
        out.color = midColor;
        break;
    case 2:
        out.position = float4(instance.right, 0.0, 1.0);
        out.color = midColor;
        break;
    case 3:
        out.position = float4(instance.bottom, 0.0, 1.0);
        out.color = instance.bottomColor;
        break;
    case 4:
        out.position = float4(instance.right, 0.0, 1.0);
        out.color = midColor;
        break;
    default:
        out.position = float4(instance.left, 0.0, 1.0);
        out.color = midColor;
        break;
    }
    out.emissive = instance.emissive;
    return out;
}

vertex RhythmVertexOut rhythm_particle_instance_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant RhythmParticleInstance *instances [[buffer(0)]]
) {
    RhythmParticleInstance instance = instances[instanceID];
    uint localID = vertexID % 6;
    float2 corners[6] = {
        float2( 0.0,  1.0),
        float2(-1.0,  0.0),
        float2( 1.0,  0.0),
        float2( 0.0, -1.0),
        float2( 1.0,  0.0),
        float2(-1.0,  0.0)
    };
    float2 local = corners[localID] * instance.halfSize;
    float c = cos(instance.rotation);
    float s = sin(instance.rotation);
    float2 rotated = float2(local.x * c - local.y * s, local.x * s + local.y * c);

    RhythmVertexOut out;
    out.position = float4(instance.center + rotated, 0.0, 1.0);
    out.color = instance.color;
    out.emissive = instance.emissive;
    return out;
}

fragment RhythmFragmentOut rhythm_fragment(RhythmVertexOut in [[stage_in]]) {
    RhythmFragmentOut out;
    float alpha = saturate(in.color.a);
    float emission = max(0.0, in.emissive);
    float brightAlpha = saturate(alpha * emission);

    out.scene = in.color;
    out.bright = float4(in.color.rgb * brightAlpha, brightAlpha);
    return out;
}

vertex RhythmFullscreenOut rhythm_fullscreen_vertex(uint vertexID [[vertex_id]]) {
    float2 positions[3] = {
        float2(-1.0, -1.0),
        float2( 3.0, -1.0),
        float2(-1.0,  3.0)
    };

    float2 position = positions[vertexID];
    RhythmFullscreenOut out;
    out.position = float4(position, 0.0, 1.0);
    out.uv = float2((position.x + 1.0) * 0.5, (1.0 - position.y) * 0.5);
    return out;
}

fragment RhythmFragmentOut rhythm_backdrop_fragment(
    RhythmFullscreenOut in [[stage_in]],
    texture2d<float> backdropTexture [[texture(0)]],
    constant RhythmBackdropUniforms &uniforms [[buffer(0)]]
) {
    float viewAspect = uniforms.drawableSize.x / max(1.0, uniforms.drawableSize.y);
    float textureAspect = uniforms.textureSize.x / max(1.0, uniforms.textureSize.y);
    float2 sampleUV = in.uv;

    if (textureAspect > viewAspect) {
        float visibleWidth = viewAspect / textureAspect;
        sampleUV.x = (in.uv.x - 0.5) * visibleWidth + 0.5;
    } else {
        float visibleHeight = textureAspect / viewAspect;
        sampleUV.y = (in.uv.y - 0.5) * visibleHeight + 0.5;
    }

    float3 cover = backdropTexture.sample(rhythmPostSampler, sampleUV).rgb;
    float2 texel = 1.0 / max(uniforms.textureSize, float2(1.0));
    float2 blurRadius = texel * 10.0;
    cover = cover * 0.28;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2( blurRadius.x, 0.0)).rgb * 0.10;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(-blurRadius.x, 0.0)).rgb * 0.10;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(0.0,  blurRadius.y)).rgb * 0.10;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(0.0, -blurRadius.y)).rgb * 0.10;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + blurRadius).rgb * 0.08;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV - blurRadius).rgb * 0.08;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2( blurRadius.x, -blurRadius.y)).rgb * 0.08;
    cover += backdropTexture.sample(rhythmPostSampler, sampleUV + float2(-blurRadius.x,  blurRadius.y)).rgb * 0.08;

    float luma = dot(cover, float3(0.2126, 0.7152, 0.0722));
    float3 saturated = mix(float3(luma), cover, 1.28);
    float3 tinted = mix(saturated, uniforms.tint, 0.24);
    float3 color = tinted * 0.42 + uniforms.tint * 0.06;

    RhythmFragmentOut out;
    out.scene = float4(color, uniforms.opacity);
    out.bright = float4(0.0);
    return out;
}

fragment float4 rhythm_bloom_downsample(
    RhythmFullscreenOut in [[stage_in]],
    texture2d<float> sourceTexture [[texture(0)]],
    constant RhythmBloomUniforms &uniforms [[buffer(0)]]
) {
    float2 d = uniforms.texelSize;
    float4 color = sourceTexture.sample(rhythmPostSampler, in.uv) * 0.40;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + float2( d.x,  d.y)) * 0.15;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(-d.x,  d.y)) * 0.15;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + float2( d.x, -d.y)) * 0.15;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + float2(-d.x, -d.y)) * 0.15;

    float luma = dot(color.rgb, float3(0.2126, 0.7152, 0.0722));
    float gate = smoothstep(uniforms.threshold, uniforms.threshold + 0.18, max(luma, color.a));
    return float4(color.rgb * gate, color.a * gate);
}

fragment float4 rhythm_bloom_blur(
    RhythmFullscreenOut in [[stage_in]],
    texture2d<float> sourceTexture [[texture(0)]],
    constant RhythmBloomUniforms &uniforms [[buffer(0)]]
) {
    float2 offset = uniforms.direction * uniforms.texelSize;
    float4 color = sourceTexture.sample(rhythmPostSampler, in.uv) * 0.22702703;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + offset * 1.38461538) * 0.31621622;
    color += sourceTexture.sample(rhythmPostSampler, in.uv - offset * 1.38461538) * 0.31621622;
    color += sourceTexture.sample(rhythmPostSampler, in.uv + offset * 3.23076923) * 0.07027027;
    color += sourceTexture.sample(rhythmPostSampler, in.uv - offset * 3.23076923) * 0.07027027;
    return color;
}

fragment float4 rhythm_bloom_composite(
    RhythmFullscreenOut in [[stage_in]],
    texture2d<float> sceneTexture [[texture(0)]],
    texture2d<float> bloomTexture [[texture(1)]],
    constant RhythmBloomUniforms &uniforms [[buffer(0)]]
) {
    float4 scene = sceneTexture.sample(rhythmPostSampler, in.uv);
    float4 bloom = bloomTexture.sample(rhythmPostSampler, in.uv);
    float3 color = scene.rgb + bloom.rgb * uniforms.intensity;
    return float4(color, 1.0);
}

```

## FILE: TuneTown/Native/OpenGLESView.swift

```swift
import SwiftUI
import OpenGLES
import GLKit
import UIKit

// MARK: - Weak Proxy for CADisplayLink (prevents retain cycle)
private class DisplayLinkProxy {
    weak var parent: OpenGLESViewController?

    init(_ parent: OpenGLESViewController) {
        self.parent = parent
    }

    @objc func onTick() {
        parent?.update()
    }
}

class OpenGLESViewController: UIViewController {
    private var context: EAGLContext?
    private var displayLink: CADisplayLink?
    private var displayLinkProxy: DisplayLinkProxy?
    private var engine: RhythmGameEngineBridge?
    private var audioTime: Double = 0.0
    private var lastFrameTime: CFTimeInterval = 0.0
    private var frameCount: Int = 0
    private var touchPointerIdMap: [UITouch: Int32] = [:]
    private var nextPointerId: Int32 = 0
    var lastEngineSize: (width: Int, height: Int) = (0, 0)
    var shouldUpdateEngine: Bool = false // Flag to control when engine updates

    var onEventsReceived: (([JudgementEvent]) -> Void)?
    var onAccuracyUpdate: ((Float) -> Void)?
    var onFinished: ((Bool) -> Void)?
    var audioTimeProvider: (() -> Double)? = nil // Optional closure to get current audio playback time

    func setEngine(_ engine: RhythmGameEngineBridge) {
        // Only log if engine is actually changing
        if self.engine !== engine {
            print("🎮 [OpenGLESViewController] setEngine called - engine reference changed")
            self.engine = engine
        }
        // Don't log every time - this gets called frequently
    }

    override func loadView() {
        print("🎮 [OpenGLESViewController] loadView() called")
        self.view = GLKView(frame: .zero)
        print("🎮 [OpenGLESViewController] GLKView created in loadView()")
    }

    override func viewDidLoad() {
        print("🎮 [OpenGLESViewController] viewDidLoad called")
        super.viewDidLoad()
        setupOpenGL()
        print("🎮 [OpenGLESViewController] viewDidLoad completed")
    }

    override func viewWillAppear(_ animated: Bool) {
        print("🎮 [OpenGLESViewController] viewWillAppear called (animated=\(animated))")
        super.viewWillAppear(animated)
        startDisplayLink()
        print("🎮 [OpenGLESViewController] viewWillAppear completed, display link started")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopDisplayLink()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // Handle resizing in the correct lifecycle method
        // This is called when the view's bounds change (rotation, layout updates, etc.)
        guard let view = self.view else { return }

        // Use view.contentScaleFactor instead of UIScreen.main.scale
        // This properly handles iPad multitasking and external displays
        let scale = view.contentScaleFactor
        let width = Int(view.bounds.width * scale)
        let height = Int(view.bounds.height * scale)

        if width > 0 && height > 0 && (lastEngineSize.width != width || lastEngineSize.height != height) {
            print("🎮 [OpenGLESViewController] Resizing engine to \(width)x\(height)")
            engine?.resize(withWidth: Int32(width), height: Int32(height))
            lastEngineSize = (width, height)
        }
    }

    func updateAudioTime(_ time: Double) {
        audioTime = time
    }

    private func setupOpenGL() {
        print("🎮 [OpenGLESViewController] setupOpenGL called")
        context = EAGLContext(api: .openGLES2)

        guard let context = context else {
            print("❌ [OpenGLESViewController] ERROR: Failed to create OpenGL ES context")
            return
        }

        print("🎮 [OpenGLESViewController] OpenGL ES context created successfully")
        EAGLContext.setCurrent(context)
        print("🎮 [OpenGLESViewController] OpenGL ES context set as current")

        guard let view = self.view as? GLKView else {
            print("❌ [OpenGLESViewController] ERROR: View is not a GLKView")
            return
        }

        print("🎮 [OpenGLESViewController] GLKView found, configuring...")
        view.context = context
        view.drawableDepthFormat = .format24
        view.enableSetNeedsDisplay = false
        print("🎮 [OpenGLESViewController] GLKView configured successfully")
    }

    private func startDisplayLink() {
        stopDisplayLink() // Safety check - ensure previous link is invalidated

        // Use WeakProxy to prevent retain cycle
        let proxy = DisplayLinkProxy(self)
        displayLinkProxy = proxy // Retain the proxy

        displayLink = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.onTick))
        displayLink?.add(to: .main, forMode: .common)

        // Support 120Hz on ProMotion devices (iPad Pro, iPhone Pro)
        displayLink?.preferredFramesPerSecond = 120

        lastFrameTime = CACurrentMediaTime()
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        displayLinkProxy = nil // Release the proxy
    }

    @objc func update() {
        guard let view = self.view as? GLKView,
              let context = context else {
            if frameCount == 0 {
                print("⚠️ [OpenGLESViewController] update() called but context not ready (frame #\(frameCount))")
            }
            return
        }

        // Optimization: Only set context if it's not already current
        // This avoids unnecessary context switching overhead (60-120 times per second)
        if EAGLContext.current() != context {
            guard EAGLContext.setCurrent(context) else {
                if frameCount == 0 {
                    print("⚠️ [OpenGLESViewController] Failed to set context (frame #\(frameCount))")
                }
                return
            }
        }

        if frameCount == 0 {
            print("🎮 [OpenGLESViewController] First frame - context is ready, engine: \(engine != nil ? "set" : "nil")")
        }

        let currentTime = CACurrentMediaTime()
        let deltaTime = currentTime - lastFrameTime
        lastFrameTime = currentTime

        // Log first few frames
        frameCount += 1
        if frameCount <= 3 {
            print("🎮 [OpenGLESViewController] Frame #\(frameCount), deltaTime=\(String(format: "%.4f", deltaTime))")
        }

        // Only update audio time and engine if game has started
        if shouldUpdateEngine {
            // Use audio time provider if available (actual playback), otherwise simulate
            if let provider = audioTimeProvider {
                let currentAudioTime = provider()
                audioTime = currentAudioTime
            } else {
                // Fallback: simulate audio time (for testing or when no audio is available)
                audioTime += deltaTime
            }

            // Update and render
            if frameCount == 1 {
                print("🎮 [OpenGLESViewController] First render - calling engine.update() and engine.render()")
            }
            engine?.update(withAudioTimeSeconds: audioTime)
        } else {
            // Reset audio time when game hasn't started yet
            audioTime = 0.0
        }

        // Always render (to show static frame during countdown)
        engine?.render()

        // Log periodically
        if frameCount <= 10 || frameCount % 300 == 0 {
            print("🎮 [OpenGLESViewController] Frame #\(frameCount), audioTime=\(String(format: "%.2f", audioTime)), engine: \(engine != nil ? "present" : "nil")")
        }

        // Poll events and update callbacks
        if let events = engine?.pollEvents(), !events.isEmpty {
            let swiftEvents = events.map { bridgeEvent in
                JudgementEvent(
                    type: JudgementType(rawValue: bridgeEvent.type.rawValue) ?? .miss,
                    lane: bridgeEvent.lane,
                    noteTimeSeconds: bridgeEvent.noteTimeSeconds,
                    inputTimeSeconds: bridgeEvent.inputTimeSeconds,
                    deltaSeconds: bridgeEvent.deltaSeconds,
                    coverage: bridgeEvent.coverage,
                    detectedDirection: SwipeDirection(rawValue: bridgeEvent.detectedDirection.rawValue) ?? .none
                )
            }
            onEventsReceived?(swiftEvents)
        }

        if let accuracy = engine?.getAverageAccuracy() {
            onAccuracyUpdate?(accuracy)
        }

        if let finished = engine?.isFinished() {
            onFinished?(finished)
        }

        view.display()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches, action: 0)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches, action: 2)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches, action: 1)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        handleTouches(touches, action: 1)
    }

    private func handleTouches(_ touches: Set<UITouch>, action: Int) {
        guard let view = self.view, let engine = engine else { return }
        for touch in touches {
            let location = touch.location(in: view)

            // Get or assign a stable pointer ID for this touch
            // Use a map to track touches and assign sequential IDs
            let pointerId: Int32
            if action == 0 { // ACTION_DOWN - assign new ID
                // Find an available ID by checking if it's in use
                var candidateId = nextPointerId
                while touchPointerIdMap.values.contains(candidateId) && candidateId < Int32.max {
                    candidateId = (candidateId + 1) % Int32.max
                }
                pointerId = candidateId
                touchPointerIdMap[touch] = pointerId
                nextPointerId = (candidateId + 1) % Int32.max
            } else {
                // For ACTION_UP or ACTION_MOVE, use existing ID or fallback
                pointerId = touchPointerIdMap[touch] ?? 0
            }

            // Clean up on ACTION_UP
            if action == 1 { // ACTION_UP
                touchPointerIdMap.removeValue(forKey: touch)
            }

            // Note: The C++ engine expects UIKit coordinates (0,0 = top-left)
            // and handles the conversion to OpenGL coordinates internally
            // See RhythmGameEngine.cpp line 723-724 for the conversion
            // Use view.contentScaleFactor instead of UIScreen.main.scale for proper multi-screen support
            let scale = view.contentScaleFactor
            engine.onInput(
                withAction: Int32(action),
                pointerId: pointerId,
                x: Float(location.x * scale),
                y: Float(location.y * scale),
                timeSeconds: audioTime
            )
        }
    }

    deinit {
        stopDisplayLink()
        EAGLContext.setCurrent(nil)
    }
}

struct OpenGLESView: UIViewControllerRepresentable {
    @ObservedObject var engine: RhythmGameEngine
    var shouldUpdateEngine: Bool = false
    var onEventsReceived: (([JudgementEvent]) -> Void)?
    var onAccuracyUpdate: ((Float) -> Void)?
    var onFinished: ((Bool) -> Void)?
    var audioTimeProvider: (() -> Double)? = nil // Optional closure to get current audio playback time

    func makeUIViewController(context: Context) -> OpenGLESViewController {
        print("🎮 [OpenGLESView] makeUIViewController called")
        let viewController = OpenGLESViewController()

        // Don't set the view manually - let the view controller create it in viewDidLoad
        // This ensures viewDidLoad is called properly
        print("🎮 [OpenGLESView] ViewController created, view will be created in viewDidLoad")

        // Set the engine bridge
        print("🎮 [OpenGLESView] Setting engine bridge...")
        viewController.setEngine(engine.bridge)
        viewController.shouldUpdateEngine = shouldUpdateEngine
        viewController.audioTimeProvider = audioTimeProvider
        print("🎮 [OpenGLESView] Engine bridge set")

        // MARK: - Callbacks
        // CADisplayLink runs on Main Thread, so we can update @Published properties directly.
        // No need for DispatchQueue.main.async - it would introduce 1-frame latency for no benefit.

        viewController.onEventsReceived = { events in
            // Call the external callback immediately (for score submission, etc.)
            onEventsReceived?(events)

            // Direct update - we're already on main thread via CADisplayLink
            // Events array can be large and change frequently, but this is necessary for UI updates
            engine.events = events
        }

        viewController.onAccuracyUpdate = { accuracy in
            onAccuracyUpdate?(accuracy)
            // Threshold check prevents trivial UI redraws
            // Direct update - we're already on main thread
            if abs(engine.averageAccuracy - accuracy) > 0.01 {
                engine.averageAccuracy = accuracy
            }
        }

        viewController.onFinished = { finished in
            onFinished?(finished)
            // Direct update - we're already on main thread
            if engine.isFinished != finished {
                engine.isFinished = finished
            }
        }

        return viewController
    }

    func updateUIViewController(_ uiViewController: OpenGLESViewController, context: Context) {
        // Ensure view is loaded and OpenGL is set up
        if uiViewController.view.superview == nil {
            _ = uiViewController.view // Force view to load
        }

        // Update the engine reference if needed (only logs if it actually changes)
        uiViewController.setEngine(engine.bridge)

        // Update the shouldUpdateEngine flag
        uiViewController.shouldUpdateEngine = shouldUpdateEngine

        // Update audio time provider
        uiViewController.audioTimeProvider = audioTimeProvider

        // Note: Resize logic has been moved to viewDidLayoutSubviews in OpenGLESViewController
        // This ensures resizing happens at the correct lifecycle point (rotation, layout changes)
        // and is not dependent on SwiftUI's updateUIViewController timing
    }
}

```

## FILE: TuneTown/Views/RhythmGameNativeView.swift

```swift
import SwiftUI

struct RhythmGameNativeView: View {
    @StateObject private var engine: RhythmGameEngine
    @State private var accuracy: Float = 0.0
    @State private var isFinished: Bool = false
    @State private var recentEvents: [JudgementEvent] = []

    init(width: Int = 375, height: Int = 812) {
        print("🎮 [RhythmGameNativeView] init called with width=\(width), height=\(height)")
        _engine = StateObject(wrappedValue: RhythmGameEngine(width: width, height: height))
        print("🎮 [RhythmGameNativeView] Engine created successfully")
    }

    var body: some View {
        ZStack {
            // OpenGL ES rendering view
            OpenGLESView(
                engine: engine,
                onEventsReceived: { events in
                    recentEvents = events
                    // Handle judgement events (e.g., show feedback, update score)
                    for event in events {
                        print("Judgement: \(event.type), Lane: \(event.lane), Coverage: \(event.coverage)")
                    }
                },
                onAccuracyUpdate: { newAccuracy in
                    accuracy = newAccuracy
                },
                onFinished: { finished in
                    isFinished = finished
                }
            )
            .edgesIgnoringSafeArea(.all)

            // UI Overlay
            VStack {
                HStack {
                    VStack(alignment: .leading) {
                        Text("Accuracy: \(Int(accuracy))%")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.black.opacity(0.5))
                            .cornerRadius(8)

                        if isFinished {
                            Text("Game Finished!")
                                .font(.title)
                                .foregroundColor(.white)
                                .padding()
                                .background(Color.green.opacity(0.7))
                                .cornerRadius(8)
                        }
                    }
                    Spacer()
                }
                .padding()

                Spacer()

                // Recent judgements display
                if !recentEvents.isEmpty {
                    HStack {
                        ForEach(Array(recentEvents.prefix(3).enumerated()), id: \.offset) { index, event in
                            Text(judgementText(event.type))
                                .font(.caption)
                                .foregroundColor(judgementColor(event.type))
                                .padding(8)
                                .background(Color.black.opacity(0.7))
                                .cornerRadius(4)
                        }
                    }
                    .padding()
                }
            }
        }
        .onAppear {
            print("🎮 [RhythmGameNativeView] onAppear called")
            setupDefaultChart()
            print("🎮 [RhythmGameNativeView] Chart setup complete, starting engine...")
            engine.start()
            print("🎮 [RhythmGameNativeView] Engine started")
        }
    }

    private func setupDefaultChart() {
        print("🎮 [RhythmGameNativeView] setupDefaultChart called")
        // Example chart - replace with your actual chart data
        let notes: [ChartNote] = [
            ChartNote(timeSeconds: 1.0, lane: 0, type: .tap, durationSeconds: 0.0, swipeDirection: .none),
            ChartNote(timeSeconds: 1.4, lane: 1, type: .tap, durationSeconds: 0.0, swipeDirection: .none),
            ChartNote(timeSeconds: 1.8, lane: 2, type: .tap, durationSeconds: 0.0, swipeDirection: .none),
            ChartNote(timeSeconds: 2.2, lane: 0, type: .hold, durationSeconds: 0.8, swipeDirection: .none),
            ChartNote(timeSeconds: 2.6, lane: 1, type: .swipe, durationSeconds: 0.0, swipeDirection: .up),
            ChartNote(timeSeconds: 3.0, lane: 2, type: .tap, durationSeconds: 0.0, swipeDirection: .none),
        ]
        print("🎮 [RhythmGameNativeView] Setting chart with \(notes.count) notes")
        engine.setChart(notes: notes)
        print("🎮 [RhythmGameNativeView] Setting options with travelTimeSeconds=2.2")
        engine.setOptions(travelTimeSeconds: 2.2)
        print("🎮 [RhythmGameNativeView] Chart and options set successfully")
    }

    private func judgementText(_ type: JudgementType) -> String {
        switch type {
        case .perfect: return "PERFECT"
        case .great: return "GREAT"
        case .good: return "GOOD"
        case .okay: return "OKAY"
        case .miss: return "MISS"
        }
    }

    private func judgementColor(_ type: JudgementType) -> Color {
        switch type {
        case .perfect: return .yellow
        case .great: return .green
        case .good: return .blue
        case .okay: return .orange
        case .miss: return .red
        }
    }
}

struct RhythmGameNativeView_Previews: PreviewProvider {
    static var previews: some View {
        RhythmGameNativeView()
    }
}


```

## FILE: tune64/lib/rhythmChart.ts

```ts
import { supabase } from './supabase';

/**
 * Triggers rhythm chart generation for a drop if it doesn't already exist.
 * This is called automatically when a drop is opened to ensure the rhythm game
 * is ready to play without delay.
 *
 * @param dropId - The ID of the user_drops record
 * @param spotifyTrackId - The Spotify track ID for the drop
 * @returns Promise that resolves when the check/generation is complete (or fails silently)
 */
export async function ensureRhythmChartExists(
  dropId: number,
  spotifyTrackId: string | null | undefined
): Promise<void> {
  // Skip if no track ID
  if (!spotifyTrackId) {
    return;
  }

  try {
    // Check if rhythm chart already exists for this track
    const { data: existingChart, error: checkError } = await supabase
      .from('track_rhythm_data')
      .select('track_id')
      .eq('track_id', spotifyTrackId)
      .maybeSingle();

    // If there's an error checking or chart already exists, we're done
    if (checkError || existingChart) {
      return;
    }

    // Chart doesn't exist, trigger generation by calling the edge function
    // This will generate and cache the rhythm chart for future use
    const { error: generateError } = await supabase.functions.invoke(
      'rhythm-game-get-chart',
      {
        body: {
          drop_id: dropId,
          force_refresh: false, // Don't force refresh, just generate if missing
        },
      }
    );

    if (generateError) {
      // Log error but don't throw - this is a background operation
      console.warn('Failed to trigger rhythm chart generation:', generateError);
    }
  } catch (error) {
    // Silently fail - this is a background optimization
    console.warn('Error ensuring rhythm chart exists:', error);
  }
}


```

## FILE: tune64/components/RhythmGameView.tsx

```tsx
import { requireNativeComponent, ViewProps, UIManager, findNodeHandle } from 'react-native';
import React, { Component } from 'react';

export interface ChartNote {
  timeSeconds: number;
  lane: number;
  type?: 'TAP' | 'HOLD' | 'SWIPE';
  durationSeconds?: number;
  swipeDirection?: 'NONE' | 'UP' | 'DOWN' | 'LEFT' | 'RIGHT';
}

export interface ChartData {
  notes: ChartNote[];
}

export interface JudgementEvent {
  nativeEvent: {
    judgements: Array<{
      type: string;
      lane: number;
      deltaMs: number;
      coverage: number;
      detectedDirection: string;
    }>;
  };
}

interface RhythmGameViewProps extends ViewProps {
  chart?: ChartData;
  onJudgement?: (event: JudgementEvent) => void;
  onSongFinished?: () => void;
}

const ComponentName = 'RhythmGameView';

// Temporary fallback for debugging
let RhythmGameViewNative: any;
try {
  RhythmGameViewNative = requireNativeComponent<RhythmGameViewProps>(ComponentName);
} catch (e) {
  console.warn('RhythmGameView native component not found');
  RhythmGameViewNative = (props: any) => <React.Fragment>{props.children}</React.Fragment>;
}

export class RhythmGameView extends Component<RhythmGameViewProps> {
  play() {
    const handle = findNodeHandle(this);
    if (handle) {
      UIManager.dispatchViewManagerCommand(
        handle,
        UIManager.getViewManagerConfig(ComponentName).Commands.play,
        []
      );
    }
  }

  restart() {
    const handle = findNodeHandle(this);
    if (handle) {
      UIManager.dispatchViewManagerCommand(
        handle,
        UIManager.getViewManagerConfig(ComponentName).Commands.restart,
        []
      );
    }
  }

  render() {
    return <RhythmGameViewNative {...this.props} />;
  }
}


```

## FILE: tune64/app/rhythm-game-continuous.tsx

```tsx
import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  Dimensions,
  Image,
  SafeAreaView,
  ScrollView,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
} from 'react-native';
import { Audio, AVPlaybackStatus } from 'expo-av';
import * as FileSystem from 'expo-file-system';
import { LinearGradient } from 'expo-linear-gradient';
import { Canvas, Group, Path, Rect, RoundedRect, Skia } from '@shopify/react-native-skia';
import { runOnJS, useAnimatedProps, useAnimatedStyle, useDerivedValue, useSharedValue, useFrameCallback, withSequence, withTiming, interpolateColor } from 'react-native-reanimated';
import Animated from 'react-native-reanimated';
import { Gesture, GestureDetector } from 'react-native-gesture-handler';
import { useRouter, Stack } from 'expo-router';
import { supabase } from '@/lib/supabase';
import { useUserProfile } from '@/src/providers/UserProfileProvider';

const LANE_COUNT = 3;
const TRAVEL_TIME = 2.2;
const PERFECT_WINDOW = 0.08;
const GREAT_WINDOW = 0.14;
const GOOD_WINDOW = 0.22;
const MISS_WINDOW = 0.28;
const HIT_LINE_OFFSET = 90;
const PERFECT_POINTS = 300;

const HIT_WINDOW_CONFIG = {
  perfect: PERFECT_WINDOW,
  great: GREAT_WINDOW,
  good: GOOD_WINDOW,
  miss: MISS_WINDOW,
};
const FADE_DURATION = 0.3; // seconds

interface RhythmChartResponse {
  dropId: number;
  trackId: string;
  trackTitle: string | null;
  artistName: string | null;
  albumTitle: string | null;
  imageUrl: string | null;
  previewUrl: string;
  duration: number | null;
  colors: {
    background: string | null;
    border: string | null;
  };
  beats: {
    times: number[];
    count: number;
    tempo: number | null;
    version: string;
    source: string;
    refreshedAt: string;
    wasRefreshed: boolean;
  };
  notes: ChartNote[] | null;
}

interface SubmitRunResponse {
  coinsAwarded: number;
  score: number;
  accuracy: number;
  noteCount: number;
  trackId: string;
  maxCombo: number;
  newBalance: number | null;
}

interface ValidDrop {
  id: number;
  spotify_track_id: string;
  track_name: string | null;
  artist_name: string | null;
  image_url: string | null;
}

type GameState = 'loading' | 'ready' | 'playing' | 'transitioning' | 'finished';

type Note = {
  id: string;
  time: number;
  lane: number;
  hit: boolean;
  missed: boolean;
  renderIndex: number;
};

type ChartNote = {
  time: number;
  lane: number;
  type: 'tap' | 'hold' | 'swipe';
  duration: number;
  dir: 'up' | 'down' | 'left' | 'right' | null;
};

type LaneInteractionState = {
  active: boolean;
  noteIndex: number;
  type: number;
  releaseTime: number;
  judgement: 'perfect' | 'great' | 'good';
  coverage: number;
  swipeDir: number;
  swipeSatisfied: boolean;
  isPressing: boolean;
};

type NoteChartBuffers = {
  times: Float32Array;
  lanes: Uint8Array;
  durations: Float32Array;
  types: Uint8Array;
  directions: Int8Array;
  count: number;
};

type NoteVisualBuffers = {
  states: Uint8Array;
  fadeTimes: Float32Array;
};

type PlaybackClock = {
  baselineFrameTs: number;
  baselinePlayback: number;
};

type JudgementCounts = {
  perfect: number;
  great: number;
  good: number;
  miss: number;
};

const laneLabels = ['A', 'B', 'C'];
const BACKGROUND_GRADIENT = ['#000000', '#000000', '#000000'];
const laneAccentColors = ['#666', '#666', '#666'];
const laneAccentGlows = [
  'rgba(255, 255, 255, 0.05)',
  'rgba(255, 255, 255, 0.05)',
  'rgba(255, 255, 255, 0.05)',
];
const lanePadGradients: [string, string][] = [
  ['#555', '#666'],
  ['#555', '#666'],
  ['#555', '#666'],
];
const NOTE_MIN_LENGTH = 90;
const NOTE_MAX_LENGTH = 130;
const NOTE_WIDTH_RATIO = 0.8;
const NOTE_MIN_WIDTH = 26;
const LANE_PADDING = 16;
const NO_FADE_TIME = -1;
const PERFECT_COVERAGE_MIN = 0.95;
const GREAT_COVERAGE_MIN = 0.85;
const NOTE_TYPE_TAP = 0;
const NOTE_TYPE_HOLD = 1;
const NOTE_TYPE_SWIPE = 2;
const NOTE_STATE_PENDING = 0;
const NOTE_STATE_HIT = 1;
const NOTE_STATE_MISS = 2;
const NOTE_STATE_HOLD_ACTIVE = 3;
const SWIPE_DIR_NONE = 0;
const SWIPE_DIR_UP = 1;
const SWIPE_DIR_DOWN = 2;
const SWIPE_DIR_LEFT = 3;
const SWIPE_DIR_RIGHT = 4;
const SWIPE_THRESHOLD = 36;
const computeCircleOverlapRatio = (distance: number, radius: number) => {
  'worklet';
  if (radius <= 0) {
    return 0;
  }
  const clampedDistance = Math.min(Math.max(distance, 0), radius * 2);
  if (clampedDistance === 0) {
    return 1;
  }
  if (clampedDistance >= radius * 2) {
    return 0;
  }
  const d = clampedDistance;
  const r = radius;
  const term1 = 2 * r * r * Math.acos(d / (2 * r));
  const term2 = 0.5 * d * Math.sqrt(Math.max(0, 4 * r * r - d * d));
  const overlapArea = term1 - term2;
  const circleArea = Math.PI * r * r;
  return overlapArea / circleArea;
};

const getJudgementFromDelta = (absDelta: number) => {
  'worklet';
  if (absDelta <= PERFECT_WINDOW) {
    return 'perfect';
  }
  if (absDelta <= GREAT_WINDOW) {
    return 'great';
  }
  if (absDelta <= GOOD_WINDOW) {
    return 'good';
  }
  return null;
};

const logCircleOverlap = (
  laneIndex: number,
  coverage: number,
  centerDistance: number,
  judgement: 'perfect' | 'great' | 'good' | 'miss' | null
) => {
  console.log('Circle overlap', {
    lane: laneIndex,
    coverage,
    centerDistance,
    judgement,
  });
};

const formatNumberWithSeparators = (value: number) => {
  'worklet';
  const rounded = Math.max(0, Math.round(value));
  const str = `${rounded}`;
  const len = str.length;
  if (len <= 3) {
    return str;
  }
  const firstGroupLength = len % 3 === 0 ? 3 : len % 3;
  let formatted = str.slice(0, firstGroupLength);
  for (let i = firstGroupLength; i < len; i += 3) {
    formatted += `,${str.slice(i, i + 3)}`;
  }
  return formatted;
};

const formatPercentageFromRatio = (ratio: number) => {
  'worklet';
  const clamped = Math.max(0, Math.min(1, ratio));
  const percentTimes10 = Math.round(clamped * 1000);
  const integerPart = Math.floor(percentTimes10 / 10);
  const decimalPart = percentTimes10 % 10;
  return `${integerPart}.${decimalPart}%`;
};

const AnimatedHUDText = Animated.createAnimatedComponent(Text);

const windowWidth = Dimensions.get('window').width;
const windowHeight = Dimensions.get('window').height;

// Fisher-Yates shuffle
function shuffleArray<T>(array: T[]): T[] {
  const shuffled = [...array];
  for (let i = shuffled.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [shuffled[i], shuffled[j]] = [shuffled[j], shuffled[i]];
  }
  return shuffled;
}

export default function ContinuousRhythmGameScreen() {
  const router = useRouter();
  const { refreshUserProfile } = useUserProfile();

  const [gameState, setGameState] = useState<GameState>('loading');
  const [validDrops, setValidDrops] = useState<ValidDrop[]>([]);
  const [shuffledDrops, setShuffledDrops] = useState<ValidDrop[]>([]);
  const [currentDropIndex, setCurrentDropIndex] = useState(0);
  const [chart, setChart] = useState<RhythmChartResponse | null>(null);
  const [isAudioReady, setIsAudioReady] = useState(false);
  const [fetching, setFetching] = useState(true);
  const [fetchError, setFetchError] = useState<string | null>(null);
  const [score, setScore] = useState(0);
  const [totalCoinsEarned, setTotalCoinsEarned] = useState(0);
  const [judgements, setJudgements] = useState({ perfect: 0, great: 0, good: 0, miss: 0 });
  const [combo, setCombo] = useState(0);
  const [maxCombo, setMaxCombo] = useState(0);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [laneLayout, setLaneLayout] = useState({ width: 0, height: 0 });
  const [submitting, setSubmitting] = useState(false);
  const [runDurationMs, setRunDurationMs] = useState(0);
  const [songsPlayed, setSongsPlayed] = useState(0);

  const notesRef = useRef<Note[]>([]);
  const noteStatesRef = useRef<Uint8Array>(new Uint8Array(0));
  const noteFadeTimesRef = useRef<Float32Array>(new Float32Array(0));
  const scoreRef = useRef(0);
  const comboRef = useRef(0);
  const soundRef = useRef<Audio.Sound | null>(null);
  const runStartRef = useRef<number | null>(null);
  const lastAudioCorrectionRef = useRef(0);
  const playbackTimeShared = useSharedValue(0);
  const noteChartShared = useSharedValue<NoteChartBuffers>({
    times: new Float32Array(0),
    lanes: new Uint8Array(0),
    durations: new Float32Array(0),
    types: new Uint8Array(0),
    directions: new Int8Array(0),
    count: 0,
  });
  const noteVisualShared = useSharedValue<NoteVisualBuffers>({
    states: new Uint8Array(0),
    fadeTimes: new Float32Array(0),
  });
  const laneMetricsShared = useSharedValue({ width: 0, height: 0 });
  const laneInteractionShared = useSharedValue<LaneInteractionState[]>(
    Array.from({ length: LANE_COUNT }, () => ({
      active: false,
      noteIndex: -1,
      type: NOTE_TYPE_TAP,
      releaseTime: 0,
      judgement: 'good',
      coverage: 0,
      swipeDir: SWIPE_DIR_NONE,
      swipeSatisfied: false,
      isPressing: false,
    }))
  );
  const playbackClockShared = useSharedValue<PlaybackClock>({
    baselineFrameTs: 0,
    baselinePlayback: 0,
  });
  const isPlaybackActive = useSharedValue(false);
  const gameStateShared = useSharedValue<GameState>('loading');
  const firstVisibleIndexShared = useSharedValue(0);
  const lastVisibleIndexShared = useSharedValue(-1);
  const nextMissIndexShared = useSharedValue(0);
  const scoreShared = useSharedValue(0);
  const comboShared = useSharedValue(0);
  const maxComboShared = useSharedValue(0);
  const judgementCountsShared = useSharedValue<JudgementCounts>({
    perfect: 0,
    great: 0,
    good: 0,
    miss: 0,
  });
  const totalNotesShared = useSharedValue(0);
  const lastTapCoverageShared = useSharedValue(0);
  const lastTapLabelShared = useSharedValue('');
  const lastTapTimestampShared = useSharedValue(-1);
  const coinFlashOpacity = useSharedValue(0);
  const gameStateRef = useRef<GameState>('loading');
  const isTransitioningRef = useRef(false);
  const shouldAutoStartRef = useRef(false);
  const shuffledDropsRef = useRef<ValidDrop[]>([]);
  const currentDropIndexRef = useRef(0);
  const chartRef = useRef<RhythmChartResponse | null>(null);
  const judgementsRef = useRef<JudgementCounts>({ perfect: 0, great: 0, good: 0, miss: 0 });
  const maxComboRef = useRef(0);
  const finishedSongTrackIdRef = useRef<string | null>(null);
  const previewUrlCacheRef = useRef<Record<string, string>>({});
  const previewFileCacheRef = useRef<Record<string, string>>({});
  const chartCacheRef = useRef<Record<number, RhythmChartResponse>>({});

  const handleWorkletMisses = useCallback((missedIndexes: number[]) => {
    if (!missedIndexes.length) {
      return;
    }
    missedIndexes.forEach((index) => {
      const note = notesRef.current[index];
      if (note && !note.hit) {
        note.missed = true;
      }
    });
    judgementsRef.current = {
      ...judgementsRef.current,
      miss: judgementsRef.current.miss + missedIndexes.length,
    };
    comboRef.current = 0;
  }, []);

  useEffect(() => {
    gameStateRef.current = gameState;
    gameStateShared.value = gameState;
  }, [gameState, gameStateShared]);

  useEffect(() => {
    shuffledDropsRef.current = shuffledDrops;
  }, [shuffledDrops]);

  useEffect(() => {
    currentDropIndexRef.current = currentDropIndex;
  }, [currentDropIndex]);

  useEffect(() => {
    chartRef.current = chart;
  }, [chart]);


  useEffect(() => {
    return () => {
      Object.values(previewFileCacheRef.current).forEach((uri) => {
        FileSystem.deleteAsync(uri, { idempotent: true }).catch(() => undefined);
      });
      previewFileCacheRef.current = {};
    };
  }, []);

  const loadNotes = useCallback(
    (chartNotes: ChartNote[] | null, beatTimes: number[]) => {
      const hasMetadata = Array.isArray(chartNotes) && chartNotes.length > 0;
      const source: ChartNote[] = hasMetadata
        ? chartNotes!.map((note) => ({
            time: note.time,
            lane: note.lane,
            type: note.type ?? 'tap',
            duration: note.duration ?? 0,
            dir: note.dir ?? null,
          }))
        : beatTimes.map((time, idx) => ({
            time,
            lane: idx % LANE_COUNT,
            type: 'tap',
            duration: 0,
            dir: null,
          }));

      source.sort((a, b) => a.time - b.time);
      console.log('Loading notes', {
        count: source.length,
        hasMetadata,
      });
      const count = source.length;
      const allNotes: Note[] = [];
      const times = new Float32Array(count);
      const lanes = new Uint8Array(count);
      const durations = new Float32Array(count);
      const types = new Uint8Array(count);
      const directions = new Int8Array(count);
      const states = new Uint8Array(count);
      const fades = new Float32Array(count);
      fades.fill(NO_FADE_TIME);

      const clampLane = (lane: number) => {
        if (Number.isNaN(lane)) {
          return 0;
        }
        return Math.max(0, Math.min(LANE_COUNT - 1, lane));
      };

      const encodeType = (value: ChartNote['type']) => {
        switch (value) {
          case 'hold':
            return NOTE_TYPE_HOLD;
          case 'swipe':
            return NOTE_TYPE_SWIPE;
          case 'tap':
          default:
            return NOTE_TYPE_TAP;
        }
      };

      const encodeDirection = (dir: ChartNote['dir']) => {
        switch (dir) {
          case 'up':
            return SWIPE_DIR_UP;
          case 'down':
            return SWIPE_DIR_DOWN;
          case 'left':
            return SWIPE_DIR_LEFT;
          case 'right':
            return SWIPE_DIR_RIGHT;
          default:
            return SWIPE_DIR_NONE;
        }
      };

      source.forEach((note, idx) => {
        const lane = clampLane(note.lane ?? (idx % LANE_COUNT));
        const typeCode = encodeType(note.type ?? 'tap');
        times[idx] = note.time;
        lanes[idx] = lane;
        types[idx] = typeCode;
        durations[idx] = typeCode === NOTE_TYPE_HOLD ? Math.max(0, note.duration ?? 0) : 0;
        directions[idx] = typeCode === NOTE_TYPE_SWIPE ? encodeDirection(note.dir ?? null) : SWIPE_DIR_NONE;
        const baseNote: Note = {
          id: `${idx}-${note.time.toFixed(3)}`,
          time: note.time,
          lane,
          hit: false,
          missed: false,
          renderIndex: idx,
        };
        allNotes.push(baseNote);
      });

      notesRef.current = allNotes;
      noteStatesRef.current = states;
      noteFadeTimesRef.current = fades;
      noteChartShared.value = { times, lanes, durations, types, directions, count };
      noteVisualShared.value = { states, fadeTimes: fades };
      nextMissIndexShared.value = 0;
      totalNotesShared.value = count;

      console.log('Notes loaded:', {
        totalNotes: allNotes.length,
      });
    },
    [nextMissIndexShared, noteChartShared, noteVisualShared, totalNotesShared]
  );

  const resetStats = useCallback(() => {
    setScore(0);
    setJudgements({ perfect: 0, great: 0, good: 0, miss: 0 });
    setCombo(0);
    setMaxCombo(0);
    setFeedback(null);
    scoreRef.current = 0;
    comboRef.current = 0;
    maxComboRef.current = 0;
    judgementsRef.current = { perfect: 0, great: 0, good: 0, miss: 0 };
    scoreShared.value = 0;
    comboShared.value = 0;
    maxComboShared.value = 0;
    judgementCountsShared.value = { perfect: 0, great: 0, good: 0, miss: 0 };
    lastTapCoverageShared.value = 0;
    lastTapLabelShared.value = '';
    lastTapTimestampShared.value = -1;
    notesRef.current.forEach((note) => {
      note.hit = false;
      note.missed = false;
    });
    if (noteStatesRef.current.length) {
      noteStatesRef.current.fill(0);
      noteFadeTimesRef.current.fill(NO_FADE_TIME);
      noteVisualShared.value = {
        states: noteStatesRef.current,
        fadeTimes: noteFadeTimesRef.current,
      };
    }
    const laneStates = laneInteractionShared.value;
    for (let i = 0; i < laneStates.length; i += 1) {
      const laneState = laneStates[i];
      laneState.active = false;
      laneState.noteIndex = -1;
      laneState.coverage = 0;
      laneState.judgement = 'good';
      laneState.releaseTime = 0;
      laneState.swipeDir = SWIPE_DIR_NONE;
      laneState.swipeSatisfied = false;
      laneState.type = NOTE_TYPE_TAP;
      laneState.isPressing = false;
    }
    laneInteractionShared.value = laneStates;
    nextMissIndexShared.value = 0;
  }, [
    comboShared,
    judgementCountsShared,
    lastTapCoverageShared,
    lastTapLabelShared,
    lastTapTimestampShared,
    maxComboShared,
    nextMissIndexShared,
    noteVisualShared,
    laneInteractionShared,
    scoreShared,
  ]);

  const syncDisplayStats = useCallback(() => {
    setScore(scoreRef.current);
    setCombo(comboRef.current);
    setMaxCombo(maxComboRef.current);
    setJudgements({ ...judgementsRef.current });
  }, []);

  useEffect(() => {
    if (gameState === 'playing') {
      return;
    }
    syncDisplayStats();
  }, [gameState, syncDisplayStats]);

  const handleLaneTapHit = useCallback(
    ({
      index,
      judgement,
      points,
      comboValue,
    }: {
      index: number;
      judgement: 'perfect' | 'great' | 'good';
      points: number;
      comboValue: number;
    }) => {
      const note = notesRef.current[index];
      if (note) {
        note.hit = true;
      }
      scoreRef.current += points;
      comboRef.current = comboValue;
      if (comboValue > maxComboRef.current) {
        maxComboRef.current = comboValue;
      }
      const nextJudgements: JudgementCounts = {
        perfect: judgementsRef.current.perfect + (judgement === 'perfect' ? 1 : 0),
        great: judgementsRef.current.great + (judgement === 'great' ? 1 : 0),
        good: judgementsRef.current.good + (judgement === 'good' ? 1 : 0),
        miss: judgementsRef.current.miss,
      };
      judgementsRef.current = nextJudgements;
      const coinsPerTap = judgement === 'perfect' ? 3 : judgement === 'great' ? 2 : 1;
      setTotalCoinsEarned((prev) => prev + coinsPerTap);
      coinFlashOpacity.value = withSequence(
        withTiming(0.3, { duration: 100 }),
        withTiming(0, { duration: 400 })
      );
      setFeedback(judgement === 'perfect' ? 'Perfect' : judgement === 'great' ? 'Great' : 'Good');
    },
    [coinFlashOpacity]
  );

const handleLaneTapMiss = useCallback(() => {
    comboRef.current = 0;
    comboShared.value = 0;
    judgementsRef.current = {
      ...judgementsRef.current,
      miss: judgementsRef.current.miss + 1,
    };
    setFeedback('Miss');
  }, [comboShared]);

  const registerWorkletHit = (
    index: number,
    judgement: 'perfect' | 'great' | 'good',
    coverage: number
  ) => {
    'worklet';
    const states = noteVisualShared.value.states;
    const fades = noteVisualShared.value.fadeTimes;
    if (!states || !fades || index < 0 || index >= states.length) {
      return;
    }
    states[index] = NOTE_STATE_HIT;
    fades[index] = playbackTimeShared.value;
    noteVisualShared.value = {
      states,
      fadeTimes: fades,
    };
    const points = judgement === 'perfect' ? 300 : judgement === 'great' ? 200 : 100;
    scoreShared.value = scoreShared.value + points;
    const counts = judgementCountsShared.value;
    judgementCountsShared.value = {
      perfect: counts.perfect + (judgement === 'perfect' ? 1 : 0),
      great: counts.great + (judgement === 'great' ? 1 : 0),
      good: counts.good + (judgement === 'good' ? 1 : 0),
      miss: counts.miss,
    };
    const newCombo = comboShared.value + 1;
    comboShared.value = newCombo;
    if (newCombo > maxComboShared.value) {
      maxComboShared.value = newCombo;
    }
    lastTapCoverageShared.value = Math.max(0, Math.min(1, coverage));
    lastTapLabelShared.value = judgement;
    lastTapTimestampShared.value = playbackTimeShared.value;
    runOnJS(handleLaneTapHit)({
      index,
      judgement,
      points,
      comboValue: newCombo,
    });
  };

  const registerManualMiss = (noteIndex?: number) => {
    'worklet';
    if (typeof noteIndex === 'number' && noteIndex >= 0) {
      const states = noteVisualShared.value.states;
      const fades = noteVisualShared.value.fadeTimes;
      if (states && fades && states[noteIndex] !== NOTE_STATE_HIT) {
        states[noteIndex] = NOTE_STATE_MISS;
        fades[noteIndex] = NO_FADE_TIME;
        noteVisualShared.value = {
          states,
          fadeTimes: fades,
        };
        runOnJS(handleWorkletMisses)([noteIndex]);
      }
    }
    comboShared.value = 0;
    const counts = judgementCountsShared.value;
    judgementCountsShared.value = {
      perfect: counts.perfect,
      great: counts.great,
      good: counts.good,
      miss: counts.miss + 1,
    };
    lastTapCoverageShared.value = 0;
    lastTapLabelShared.value = 'miss';
    lastTapTimestampShared.value = playbackTimeShared.value;
    runOnJS(handleLaneTapMiss)();
  };

  const resetLaneInteractionState = (laneState: LaneInteractionState) => {
    'worklet';
    laneState.active = false;
    laneState.noteIndex = -1;
    laneState.coverage = 0;
    laneState.judgement = 'good';
    laneState.releaseTime = 0;
    laneState.swipeDir = SWIPE_DIR_NONE;
    laneState.swipeSatisfied = false;
    laneState.type = NOTE_TYPE_TAP;
  };

  const isSwipeDirectionSatisfied = (dir: number, tx: number, ty: number) => {
    'worklet';
    switch (dir) {
      case SWIPE_DIR_UP:
        return ty <= -SWIPE_THRESHOLD && Math.abs(tx) < SWIPE_THRESHOLD * 0.8;
      case SWIPE_DIR_DOWN:
        return ty >= SWIPE_THRESHOLD && Math.abs(tx) < SWIPE_THRESHOLD * 0.8;
      case SWIPE_DIR_LEFT:
        return tx <= -SWIPE_THRESHOLD && Math.abs(ty) < SWIPE_THRESHOLD * 0.8;
      case SWIPE_DIR_RIGHT:
        return tx >= SWIPE_THRESHOLD && Math.abs(ty) < SWIPE_THRESHOLD * 0.8;
      default:
        return Math.hypot(tx, ty) >= SWIPE_THRESHOLD;
    }
  };

  useFrameCallback((frame) => {
    'worklet';
    if (!isPlaybackActive.value) {
      return;
    }
    const clock = playbackClockShared.value;
    if (clock.baselineFrameTs === 0) {
      playbackClockShared.value = {
        baselineFrameTs: frame.timestamp,
        baselinePlayback: clock.baselinePlayback,
      };
      playbackTimeShared.value = clock.baselinePlayback;
      return;
    }
    const elapsedSeconds = (frame.timestamp - clock.baselineFrameTs) / 1000;
    const currentTime = clock.baselinePlayback + elapsedSeconds;
    playbackTimeShared.value = currentTime;

    const chartBuffers = noteChartShared.value;
    const totalNotes = chartBuffers.count;
    if (!totalNotes) {
      firstVisibleIndexShared.value = 0;
      lastVisibleIndexShared.value = -1;
      return;
    }
    const states = noteVisualShared.value.states;
    const fades = noteVisualShared.value.fadeTimes;
    let missChanged = false;
    let index = nextMissIndexShared.value;
    const misses: number[] = [];
    while (index < totalNotes) {
      const state = states[index];
      if (state !== NOTE_STATE_PENDING) {
        index += 1;
        continue;
      }
      const noteTime = chartBuffers.times[index];
      if (currentTime - noteTime > MISS_WINDOW) {
        states[index] = NOTE_STATE_MISS;
        fades[index] = NO_FADE_TIME;
        misses.push(index);
        index += 1;
        missChanged = true;
        continue;
      }
      break;
    }
    nextMissIndexShared.value = index;
    if (missChanged) {
      noteVisualShared.value = {
        states,
        fadeTimes: fades,
      };
    }
    if (misses.length) {
      comboShared.value = 0;
      const counts = judgementCountsShared.value;
      judgementCountsShared.value = {
        perfect: counts.perfect,
        great: counts.great,
        good: counts.good,
        miss: counts.miss + misses.length,
      };
      runOnJS(handleWorkletMisses)(misses);
    }

    const laneStates = laneInteractionShared.value;
    for (let laneIndex = 0; laneIndex < laneStates.length; laneIndex += 1) {
      const laneState = laneStates[laneIndex];
      if (!laneState.active || laneState.noteIndex < 0) {
        continue;
      }
      if (laneState.type === NOTE_TYPE_HOLD) {
        if (laneState.isPressing && currentTime >= laneState.releaseTime) {
          registerWorkletHit(laneState.noteIndex, laneState.judgement, laneState.coverage);
          resetLaneInteractionState(laneState);
          laneState.isPressing = false;
        } else if (!laneState.isPressing && currentTime < laneState.releaseTime - GOOD_WINDOW) {
          registerManualMiss(laneState.noteIndex);
          resetLaneInteractionState(laneState);
          laneState.isPressing = false;
        }
      }
    }

    const minVisibleTime = currentTime - MISS_WINDOW;
    const maxVisibleTime = currentTime + TRAVEL_TIME;
    let firstVisible = firstVisibleIndexShared.value;
    if (firstVisible < 0 || firstVisible >= totalNotes) {
      firstVisible = 0;
    }
    while (firstVisible < totalNotes && chartBuffers.times[firstVisible] < minVisibleTime) {
      firstVisible += 1;
    }
    while (firstVisible > 0 && chartBuffers.times[firstVisible - 1] >= minVisibleTime) {
      firstVisible -= 1;
    }
    let lastVisible = firstVisible;
    while (lastVisible < totalNotes && chartBuffers.times[lastVisible] <= maxVisibleTime) {
      lastVisible += 1;
    }
    if (lastVisible === 0 && chartBuffers.times[0] > maxVisibleTime) {
      lastVisible = 0;
    }
    const paddedFirst = Math.max(0, firstVisible - 2);
    const paddedLast = Math.max(paddedFirst, Math.min(totalNotes - 1, lastVisible + 2));
    firstVisibleIndexShared.value = paddedFirst;
    lastVisibleIndexShared.value = paddedLast;
  });

  // Fetch valid drops with rhythm data
  const fetchValidDrops = useCallback(async () => {
    try {
      setFetching(true);
      setFetchError(null);

      const { data: { user } } = await supabase.auth.getUser();
      if (!user) {
        setFetchError('Not authenticated');
        setFetching(false);
        return;
      }

      // First, get all track IDs that have rhythm data with non-null notes
      const { data: rhythmData, error: rhythmError } = await supabase
        .from('track_rhythm_data')
        .select('track_id')
        .not('notes', 'is', null);

      if (rhythmError) {
        console.error('Error fetching rhythm data:', rhythmError);
        throw rhythmError;
      }

      const validTrackIds = (rhythmData || []).map(r => r.track_id).filter(Boolean);
      if (validTrackIds.length === 0) {
        setValidDrops([]);
        setFetchError('No songs with rhythm data available in the system. Rhythm data needs to be generated first.');
        setFetching(false);
        return;
      }

      console.log(`Found ${validTrackIds.length} tracks with rhythm data`);

      // Get user drops that match tracks with rhythm data
      const { data: drops, error } = await supabase
        .from('user_drops')
        .select(`
          id,
          spotify_track_id,
          track_name,
          artist_name,
          image_url
        `)
        .eq('user_id', user.id)
        .in('spotify_track_id', validTrackIds);

      if (error) {
        console.error('Error fetching user drops:', error);
        throw error;
      }

      console.log(`Found ${drops?.length || 0} user drops with rhythm data`);

      if (!drops || drops.length === 0) {
        setValidDrops([]);
        setFetchError('You don\'t have any songs with rhythm data yet. Play some songs from your collection that have rhythm data available!');
        setFetching(false);
        return;
      }

      // Remove duplicates by spotify_track_id (keep first occurrence)
      const uniqueDrops = drops.reduce((acc: ValidDrop[], drop) => {
        if (!acc.find(d => d.spotify_track_id === drop.spotify_track_id)) {
          acc.push(drop);
        }
        return acc;
      }, []);

      const shuffled = shuffleArray(uniqueDrops);
      setValidDrops(uniqueDrops);
      setShuffledDrops(shuffled);
      setCurrentDropIndex(0);
      setFetching(false);
    } catch (error) {
      console.error('Failed to fetch valid drops', error);
      setFetchError(error instanceof Error ? error.message : 'Unable to load songs');
      setFetching(false);
    }
  }, []);

  useEffect(() => {
    fetchValidDrops();
  }, [fetchValidDrops]);

  const fetchChart = useCallback(
    async (dropId: number) => {
      console.log('fetchChart called', { dropId, shouldAutoStart: shouldAutoStartRef.current, currentGameState: gameStateRef.current });
      const applyChartData = (chartData: RhythmChartResponse, source: 'cache' | 'network') => {
        setFetchError(null);
        setIsAudioReady(false);
        setChart(chartData);
        chartRef.current = chartData;
        loadNotes(chartData.notes ?? null, chartData.beats.times);
        setFetching(false);
        console.log(`Chart loaded from ${source}`, {
          trackId: chartData.trackId,
          shouldAutoStart: shouldAutoStartRef.current,
          gameState: gameStateRef.current,
          finishedTrackId: finishedSongTrackIdRef.current,
          isNewChart:
            finishedSongTrackIdRef.current !== null &&
            chartData.trackId !== finishedSongTrackIdRef.current,
        });
      };

      const cachedChart = chartCacheRef.current[dropId];
      if (cachedChart) {
        // Keep transitioning state if we're mid-transition; otherwise show loading spinner briefly
        if (gameStateRef.current !== 'transitioning') {
          setGameState('loading');
        }
        applyChartData(cachedChart, 'cache');
        return;
      }

      setFetching(true);
      setFetchError(null);
      // Only set to loading if we're not transitioning (preserve transitioning state)
      // This allows the auto-start logic to know we're still transitioning
      if (gameStateRef.current !== 'transitioning') {
        setGameState('loading');
      }
      setIsAudioReady(false);
      try {
        const { data, error } = await supabase.functions.invoke<RhythmChartResponse>(
          'rhythm-game-get-chart',
          {
            body: {
              drop_id: dropId,
              force_refresh: false,
            },
          }
        );
        if (error) {
          throw new Error(error.message);
        }
        if (!data) {
          throw new Error('No beat data returned.');
        }
        chartCacheRef.current[dropId] = data;
        applyChartData(data, 'network');
      } catch (error) {
        console.error('Failed to load rhythm chart', error);
        setFetchError(error instanceof Error ? error.message : 'Unable to load chart');
      } finally {
        setFetching(false);
      }
    },
    [loadNotes]
  );

  const fetchDeezerPreviewUrl = useCallback(
    async (trackId: string): Promise<string> => {
      const cachedPreview = previewUrlCacheRef.current[trackId];
      if (cachedPreview) {
        return cachedPreview;
      }

      try {
        const apiUrl = `https://api.deezer.com/track/${trackId}`;
        const response = await fetch(apiUrl);
        if (!response.ok) {
          throw new Error(`Deezer API request failed: ${response.status}`);
        }
        const trackData = await response.json();
        if (trackData.error) {
          throw new Error(trackData.error.message || 'Track not found on Deezer');
        }
        if (!trackData.preview) {
          throw new Error('No preview available for this track on Deezer');
        }

        previewUrlCacheRef.current[trackId] = trackData.preview;
        return trackData.preview;
      } catch (error) {
        console.error('Failed to fetch Deezer preview URL', error);
        throw error;
      }
    },
    []
  );

  const getPreviewFileUri = useCallback(
    async (trackId: string, previewUrl: string) => {
      const cachedFile = previewFileCacheRef.current[trackId];
      if (cachedFile) {
        const info = await FileSystem.getInfoAsync(cachedFile);
        if (info.exists) {
          return cachedFile;
        }
        delete previewFileCacheRef.current[trackId];
      }

      const baseDir = FileSystem.cacheDirectory ?? FileSystem.documentDirectory;
      if (!baseDir) {
        // Fallback to streaming if no writable directory is available (e.g., web)
        return previewUrl;
      }

      const sanitizedTrackId = trackId.replace(/[^a-zA-Z0-9_-]/g, '').slice(-40) || `track-${Date.now()}`;
      const fileUri = `${baseDir}rhythm-preview-${sanitizedTrackId}.mp3`;

      try {
        await FileSystem.deleteAsync(fileUri, { idempotent: true });
      } catch (error) {
        console.warn('Unable to clear old preview file', error);
      }

      const { uri } = await FileSystem.downloadAsync(previewUrl, fileUri);
      previewFileCacheRef.current[trackId] = uri;
      return uri;
    },
    []
  );

  const handleSongFinish = useCallback(async () => {
    console.log('handleSongFinish called', {
      isTransitioning: isTransitioningRef.current,
      currentDropIndex: currentDropIndexRef.current,
      shuffledDropsLength: shuffledDropsRef.current.length,
      hasChart: !!chartRef.current
    });

    if (isTransitioningRef.current) {
      console.log('Already transitioning, skipping');
      return;
    }
    isTransitioningRef.current = true;
    setGameState('transitioning');
    shouldAutoStartRef.current = true; // Mark that we should auto-start the next song
    console.log('Set shouldAutoStartRef to true');

    // Use refs to get current values (avoid stale closures)
    const currentDrop = shuffledDropsRef.current[currentDropIndexRef.current];
    const currentChart = chartRef.current;
    const currentJudgements = judgementsRef.current;
    const currentMaxCombo = maxComboRef.current;

    console.log('Current drop check', {
      currentDrop: !!currentDrop,
      currentChart: !!currentChart,
      dropId: currentDrop?.id,
      shuffledDropsLength: shuffledDropsRef.current.length,
      currentIndex: currentDropIndexRef.current
    });

    if (!currentDrop || !currentChart) {
      console.log('No current drop or chart, finishing', {
        hasDrop: !!currentDrop,
        hasChart: !!currentChart
      });
      isTransitioningRef.current = false;
      shouldAutoStartRef.current = false;
      setGameState('finished');
      return;
    }

    // Store the trackId of the song that just finished
    finishedSongTrackIdRef.current = currentChart.trackId;
    console.log('Stored finished song trackId:', finishedSongTrackIdRef.current);

    // Calculate duration
    const duration = runStartRef.current ? Date.now() - runStartRef.current : 0;

    // Submit the current run (don't wait for it to complete)
    supabase.functions.invoke<SubmitRunResponse>(
      'rhythm-game-submit-run',
      {
        body: {
          drop_id: currentDrop.id,
          perfect: currentJudgements.perfect,
          great: currentJudgements.great,
          good: currentJudgements.good,
          miss: currentJudgements.miss,
          max_combo: currentMaxCombo,
          duration_ms: duration,
          hit_windows: HIT_WINDOW_CONFIG,
        },
      }
    ).then(({ data, error }) => {
      if (data) {
        setTotalCoinsEarned((prev) => prev + data.coinsAwarded);
        refreshUserProfile().catch(() => undefined);
      }
      if (error) {
        console.error('Failed to submit run', error);
      }
    });

    // Move to next song
    setSongsPlayed((prev) => prev + 1);
    const currentIndex = currentDropIndexRef.current;
    const totalSongs = shuffledDropsRef.current.length;
    const nextIndex = (currentIndex + 1) % totalSongs;

    console.log('Moving to next song', {
      currentIndex,
      nextIndex,
      totalSongs,
      isLastSong: currentIndex === totalSongs - 1,
      willLoop: nextIndex === 0
    });

    // If we've played all songs (looping back to first), reshuffle for variety
    if (nextIndex === 0 && totalSongs > 0) {
      console.log('Looped back to first song - continuing playlist without reshuffle', {
        playlistLength: shuffledDropsRef.current.length,
      });
    }

    // Reset stats and load next song (which will be the first song if we looped)
    resetStats();

    // Clear the chart BEFORE setting the new index to ensure the chart loading effect runs
    // This is especially important when looping back to index 0, as React might not trigger
    // the useEffect if the index is already 0
    setChart(null);
    chartRef.current = null;

    setCurrentDropIndex(nextIndex);

    // The useEffect will handle loading the next chart
    isTransitioningRef.current = false;
    console.log('Song finished, transitioning to next song. Next index:', nextIndex, 'shouldAutoStart:', shouldAutoStartRef.current);
  }, [validDrops, resetStats, refreshUserProfile]);

  const prepareAudio = useCallback(
    async (trackId: string, previewUrl: string) => {
      try {
        setIsAudioReady(false);
        if (soundRef.current) {
          await soundRef.current.stopAsync().catch(() => undefined);
          await soundRef.current.unloadAsync().catch(() => undefined);
          soundRef.current.setOnPlaybackStatusUpdate(null);
        }
        const sourceUri = await getPreviewFileUri(trackId, previewUrl);
        const { sound } = await Audio.Sound.createAsync(
          { uri: sourceUri },
          { shouldPlay: false, volume: 1 }
        );
        playbackTimeShared.value = 0;
        playbackClockShared.value = { baselineFrameTs: 0, baselinePlayback: 0 };
        isPlaybackActive.value = false;
        await sound.setProgressUpdateIntervalAsync(32);
        sound.setOnPlaybackStatusUpdate((status: AVPlaybackStatus) => {
          if (!status.isLoaded) {
            return;
          }
          const timeSeconds = status.positionMillis / 1000;
          const nowMs = Date.now();
          const shouldCorrect =
            nowMs - lastAudioCorrectionRef.current > 60 ||
            Math.abs(playbackTimeShared.value - timeSeconds) > 0.02;
          if (shouldCorrect) {
            playbackClockShared.value = {
              baselineFrameTs: 0,
              baselinePlayback: timeSeconds,
            };
            playbackTimeShared.value = timeSeconds;
            lastAudioCorrectionRef.current = nowMs;
          }
          if (status.didJustFinish && !isTransitioningRef.current && gameStateRef.current === 'playing') {
            isPlaybackActive.value = false;
            console.log('Song finished! Calling handleSongFinish');
            // Update duration before finishing
            if (runStartRef.current) {
              setRunDurationMs(Date.now() - runStartRef.current);
            }
            handleSongFinish();
          }
        });
        soundRef.current = sound;
        setIsAudioReady(true);
      } catch (audioError) {
        console.error('Unable to prepare audio', audioError);
        setFetchError('Unable to load track preview.');
      }
    },
    [getPreviewFileUri, handleSongFinish, isPlaybackActive, playbackClockShared, playbackTimeShared]
  );

  useEffect(() => {
    return () => {
      if (soundRef.current) {
        soundRef.current.stopAsync().catch(() => undefined);
        soundRef.current.unloadAsync().catch(() => undefined);
        soundRef.current.setOnPlaybackStatusUpdate(null);
        soundRef.current = null;
      }
    };
  }, []);

  // Load chart when drop changes
  useEffect(() => {
    const activeDrops = shuffledDrops.length > 0 ? shuffledDrops : shuffledDropsRef.current;
    if (activeDrops.length > 0 && currentDropIndex < activeDrops.length) {
      const currentDrop = activeDrops[currentDropIndex];
      if (currentDrop) {
        // Check if we're loading a different drop than what's currently in the chart
        const currentChartDropId = chartRef.current?.dropId;
        const isDifferentDrop = currentChartDropId !== currentDrop.id;

        console.log('Chart loading useEffect triggered', {
          dropIndex: currentDropIndex,
          dropId: currentDrop.id,
          currentChartDropId,
          isDifferentDrop,
          hasChart: !!chartRef.current,
          shouldAutoStart: shouldAutoStartRef.current,
          usingRefFallback: shuffledDrops.length === 0,
        });

        // Always reload if we don't have a chart, or if it's a different drop
        // If chart is null (cleared during transition), we should load it
        if (!chartRef.current || isDifferentDrop) {
          console.log('Loading chart for drop:', currentDrop.id);
          // Chart is already cleared in handleSongFinish, so just fetch the new one
          fetchChart(currentDrop.id);
        } else {
          console.log('Chart already loaded for this drop, skipping reload');
        }
      }
    } else {
      console.log('Chart loading useEffect: conditions not met', {
        shuffledDropsLength: shuffledDrops.length,
        currentDropIndex,
        hasDrop:
          shuffledDrops.length > 0 && currentDropIndex < shuffledDrops.length
            ? !!shuffledDrops[currentDropIndex]
            : false,
        refHasDrops: shuffledDropsRef.current.length > 0,
      });
    }
  }, [currentDropIndex, shuffledDrops, fetchChart]);

  // Load audio when chart changes
  useEffect(() => {
    if (chart?.trackId) {
      const trackId = chart.trackId;
      fetchDeezerPreviewUrl(trackId)
        .then((previewUrl) => {
          prepareAudio(trackId, previewUrl);
        })
        .catch((error) => {
          console.error('Failed to fetch Deezer preview', error);
          setFetchError(error instanceof Error ? error.message : 'Unable to fetch track preview from Deezer.');
        });
    }
  }, [chart?.trackId, fetchDeezerPreviewUrl, prepareAudio]);

  useEffect(() => {
    console.log('Auto-start useEffect triggered', {
      hasChart: !!chart,
      chartTrackId: chart?.trackId,
      finishedTrackId: finishedSongTrackIdRef.current,
      isAudioReady,
      fetching,
      gameState,
      shouldAutoStart: shouldAutoStartRef.current,
      hasSound: !!soundRef.current,
      currentDropIndex
    });

    // Only check for auto-start when we have a chart, audio is ready, and we're not fetching
    if (chart && isAudioReady && !fetching) {
      // If we should auto-start (transitioning between songs), automatically start the next song
      // Only auto-start if:
      // 1. The flag is set
      // 2. We have sound
      // 3. We're in transitioning/loading state
      // 4. The chart has changed (new chart is loaded) - check if trackId is different from the finished song
      // Also check if we're transitioning and the chart is different from what we just finished
      const isNewChart = finishedSongTrackIdRef.current !== null && chart.trackId !== finishedSongTrackIdRef.current;
      // If finishedTrackId is null, we haven't finished a song yet, so don't auto-start
      // If finishedTrackId matches the current chart, we're still on the old chart, so don't auto-start
      const shouldWaitForNewChart = finishedSongTrackIdRef.current !== null && chart.trackId === finishedSongTrackIdRef.current;

      console.log('Auto-start check', {
        shouldAutoStart: shouldAutoStartRef.current,
        hasSound: !!soundRef.current,
        gameState,
        isTransitioningOrLoading: gameState === 'transitioning' || gameState === 'loading',
        isNewChart,
        shouldWaitForNewChart,
        chartTrackId: chart.trackId,
        finishedTrackId: finishedSongTrackIdRef.current
      });

      // Don't auto-start if we're still waiting for the new chart to load (same trackId as finished song)
      if (shouldWaitForNewChart && shouldAutoStartRef.current) {
        console.log('Still waiting for new chart to load - current chart is same as finished song');
        return;
      }

      if (shouldAutoStartRef.current && soundRef.current && (gameState === 'transitioning' || gameState === 'loading') && isNewChart) {
        console.log('Auto-starting next song!', { gameState, isNewChart, newTrackId: chart.trackId, finishedTrackId: finishedSongTrackIdRef.current });
        shouldAutoStartRef.current = false; // Reset the flag
        finishedSongTrackIdRef.current = null; // Clear the finished song trackId
        // Small delay to ensure audio is ready
        setTimeout(async () => {
          try {
            resetStats();
            playbackTimeShared.value = 0;
            playbackClockShared.value = { baselineFrameTs: 0, baselinePlayback: 0 };
            runStartRef.current = Date.now();
            setRunDurationMs(0);
            await soundRef.current?.setPositionAsync(0);
            await soundRef.current?.playAsync();
            isPlaybackActive.value = true;
            setGameState('playing');
            console.log('Auto-started next song, gameState set to playing');
          } catch (error) {
            console.error('Failed to start next song', error);
            setGameState('ready');
            shouldAutoStartRef.current = false;
          }
        }, 100);
        return; // Don't set to ready if we're auto-starting
      }

      // Only set to ready if we're in loading state and NOT auto-starting
      if (gameState === 'loading' && !shouldAutoStartRef.current) {
        setGameState('ready');
        console.log('Game ready, waiting for user to start', { shouldAutoStart: shouldAutoStartRef.current });
      }
    } else if (shouldAutoStartRef.current && (gameState === 'transitioning' || gameState === 'loading')) {
      // If we're waiting for the chart/audio to load, log the current state
      console.log('Waiting for chart/audio to be ready for auto-start', {
        hasChart: !!chart,
        isAudioReady,
        fetching,
        gameState,
        chartTrackId: chart?.trackId,
        finishedTrackId: finishedSongTrackIdRef.current
      });
    }
  }, [chart, currentDropIndex, fetching, gameState, isAudioReady, isPlaybackActive, playbackClockShared, playbackTimeShared, resetStats]);

  const handleStart = useCallback(async () => {
    console.log('handleStart called', { chart: !!chart, isAudioReady, hasSound: !!soundRef.current });
    if (!chart || !isAudioReady || !soundRef.current) {
      console.log('Cannot start - missing requirements');
      return;
    }
    resetStats();
    playbackTimeShared.value = 0;
    playbackClockShared.value = { baselineFrameTs: 0, baselinePlayback: 0 };
    runStartRef.current = Date.now();
    setRunDurationMs(0);
    try {
      await soundRef.current.setPositionAsync(0);
      await soundRef.current.playAsync();
      isPlaybackActive.value = true;
      setGameState('playing');
      console.log('Game started, gameState set to playing');
    } catch (error) {
      console.error('Failed to start audio', error);
      setFetchError('Unable to start playback.');
    }
  }, [chart, isAudioReady, isPlaybackActive, playbackClockShared, playbackTimeShared, resetStats]);

  const handleStop = useCallback(() => {
    soundRef.current?.stopAsync().catch(() => undefined);
    isPlaybackActive.value = false;
    setGameState('finished');
  }, [isPlaybackActive]);

  const notePathsShared = useDerivedValue(() => {
    'worklet';
    const { width, height } = laneMetricsShared.value;
    const laneWidth = width > 0 ? width / LANE_COUNT : 0;
    let noteWidth = 0;
    if (laneWidth > 0) {
      const desiredWidth = laneWidth * NOTE_WIDTH_RATIO;
      noteWidth = Math.max(NOTE_MIN_WIDTH, desiredWidth);
    }
    const playableHeight = Math.max(0, height - HIT_LINE_OFFSET);
    const activePath = Skia.Path.Make();
    const hitPath = Skia.Path.Make();
    const missPath = Skia.Path.Make();
    const dashPath = Skia.Path.Make();
    const fadeNotes: Array<{ path: any; dashPath: any; opacity: number }> = [];

    const noteLength = playableHeight
      ? Math.min(Math.max(playableHeight * 0.28, NOTE_MIN_LENGTH), NOTE_MAX_LENGTH, playableHeight)
      : 0;
    const noteDiameter = noteWidth && noteLength ? Math.min(noteWidth, noteLength) : 0;
    const noteRadius = noteDiameter / 2;

    if (!width || !height || !laneWidth || !playableHeight || !noteWidth || !noteLength || !noteDiameter) {
      return { active: activePath, hit: hitPath, miss: missPath, dash: dashPath, fadeNotes: [] };
    }

    const now = playbackTimeShared.value;
    const chartBuffers = noteChartShared.value;
    const visualBuffers = noteVisualShared.value;
    const typeArray = chartBuffers.types;
    const directionArray = chartBuffers.directions;
    const durationArray = chartBuffers.durations;
    const totalNotes = chartBuffers.count;
    const startIndex = firstVisibleIndexShared.value;
    const endIndex = lastVisibleIndexShared.value;
    if (!totalNotes || endIndex < startIndex) {
      return { active: activePath, hit: hitPath, miss: missPath, dash: dashPath, fadeNotes: [] };
    }

    const invTravelTime = 1 / TRAVEL_TIME;
    const laneWidthHalf = laneWidth / 2;

    for (let i = startIndex; i <= endIndex; i += 1) {
      const noteTime = chartBuffers.times[i];
      const lane = chartBuffers.lanes[i];
      const state = visualBuffers.states[i];
      const fadeStartTime = visualBuffers.fadeTimes[i];
      const delta = noteTime - now;

      if (delta > TRAVEL_TIME) {
        continue;
      }

      if (delta < -MISS_WINDOW) {
        continue;
      }
      const progress = 1 - delta * invTravelTime;
      const yBottom = progress * playableHeight;
      const laneCenterX = laneWidth * lane + laneWidthHalf;
      const circleCenterY = yBottom - noteDiameter / 2;
      const noteType = typeArray ? typeArray[i] : NOTE_TYPE_TAP;
      const noteDirection = directionArray ? directionArray[i] : SWIPE_DIR_NONE;
      const noteDuration = durationArray ? durationArray[i] : 0;
      const isHold = noteType === NOTE_TYPE_HOLD;
      const isSwipe = noteType === NOTE_TYPE_SWIPE;
      const holdTailLength = isHold
        ? Math.min(playableHeight * 1.5, Math.max(0, (noteDuration / TRAVEL_TIME) * playableHeight))
        : 0;
      const holdTop = isHold ? Math.max(0, circleCenterY - noteDiameter / 2 - holdTailLength) : circleCenterY - noteDiameter / 2;
      const holdHeight = (circleCenterY + noteDiameter / 2) - holdTop;
      const holdRect = Skia.XYWHRect(laneCenterX - noteWidth / 2, holdTop, noteWidth, holdHeight);
      const holdShape = Skia.RRectXY(holdRect, noteRadius, noteRadius);

      if (state === NOTE_STATE_HIT) {
        if (fadeStartTime !== NO_FADE_TIME) {
          const fadeElapsed = now - fadeStartTime;
          if (fadeElapsed < FADE_DURATION) {
            const fadeOpacity = 1 - fadeElapsed / FADE_DURATION;
            const fadeNotePath = Skia.Path.Make();
            const fadeDashPath = Skia.Path.Make();
            if (isHold) {
              fadeNotePath.addRRect(holdShape);
              const indicatorHeight = Math.max(4, noteDiameter * 0.2);
              const indicatorRect = Skia.XYWHRect(
                laneCenterX - noteWidth * 0.3,
                holdTop + indicatorHeight,
                noteWidth * 0.6,
                indicatorHeight
              );
              const indicatorShape = Skia.RRectXY(indicatorRect, indicatorHeight / 2, indicatorHeight / 2);
              fadeDashPath.addRRect(indicatorShape);
            } else {
              fadeNotePath.addCircle(laneCenterX, circleCenterY, noteRadius);
              const dashWidth = noteDiameter * 0.6;
              const dashHeight = Math.max(4, noteDiameter * 0.18);
              const dashX = laneCenterX - dashWidth / 2;
              const dashY = circleCenterY - dashHeight / 2;
              const dashRect = Skia.XYWHRect(dashX, dashY, dashWidth, dashHeight);
              const dashRrect = Skia.RRectXY(dashRect, dashHeight / 2, dashHeight / 2);
              fadeDashPath.addRRect(dashRrect);
            }
            fadeNotes.push({ path: fadeNotePath, dashPath: fadeDashPath, opacity: fadeOpacity });
          } else {
            continue;
          }
        } else {
          continue;
        }
      } else if (state === NOTE_STATE_MISS) {
        if (isHold) {
          missPath.addRRect(holdShape);
        } else {
          missPath.addCircle(laneCenterX, circleCenterY, noteRadius);
        }
      } else {
        if (isHold) {
          activePath.addRRect(holdShape);
          const indicatorHeight = Math.max(4, noteDiameter * 0.2);
          const indicatorRect = Skia.XYWHRect(
            laneCenterX - noteWidth * 0.3,
            holdTop + indicatorHeight,
            noteWidth * 0.6,
            indicatorHeight
          );
          const indicatorShape = Skia.RRectXY(indicatorRect, indicatorHeight / 2, indicatorHeight / 2);
          dashPath.addRRect(indicatorShape);
        } else {
          activePath.addCircle(laneCenterX, circleCenterY, noteRadius);
          if (isSwipe) {
            const arrowPath = Skia.Path.Make();
            const arrowSize = noteDiameter * 0.7;
            switch (noteDirection) {
              case SWIPE_DIR_LEFT:
                arrowPath.moveTo(laneCenterX - arrowSize * 0.6, circleCenterY);
                arrowPath.lineTo(laneCenterX + arrowSize * 0.4, circleCenterY - arrowSize * 0.4);
                arrowPath.lineTo(laneCenterX + arrowSize * 0.4, circleCenterY + arrowSize * 0.4);
                break;
              case SWIPE_DIR_RIGHT:
                arrowPath.moveTo(laneCenterX + arrowSize * 0.6, circleCenterY);
                arrowPath.lineTo(laneCenterX - arrowSize * 0.4, circleCenterY - arrowSize * 0.4);
                arrowPath.lineTo(laneCenterX - arrowSize * 0.4, circleCenterY + arrowSize * 0.4);
                break;
              case SWIPE_DIR_DOWN:
                arrowPath.moveTo(laneCenterX, circleCenterY + arrowSize * 0.6);
                arrowPath.lineTo(laneCenterX - arrowSize * 0.4, circleCenterY - arrowSize * 0.4);
                arrowPath.lineTo(laneCenterX + arrowSize * 0.4, circleCenterY - arrowSize * 0.4);
                break;
              case SWIPE_DIR_UP:
              default:
                arrowPath.moveTo(laneCenterX, circleCenterY - arrowSize * 0.6);
                arrowPath.lineTo(laneCenterX - arrowSize * 0.4, circleCenterY + arrowSize * 0.4);
                arrowPath.lineTo(laneCenterX + arrowSize * 0.4, circleCenterY + arrowSize * 0.4);
                break;
            }
            arrowPath.close();
            dashPath.addPath(arrowPath);
          } else {
            const dashWidth = noteDiameter * 0.6;
            const dashHeight = Math.max(4, noteDiameter * 0.18);
            const dashX = laneCenterX - dashWidth / 2;
            const dashY = circleCenterY - dashHeight / 2;
            const dashRect = Skia.XYWHRect(dashX, dashY, dashWidth, dashHeight);
            const dashRrect = Skia.RRectXY(dashRect, dashHeight / 2, dashHeight / 2);
            dashPath.addRRect(dashRrect);
          }
        }
      }
    }

    return { active: activePath, hit: hitPath, miss: missPath, dash: dashPath, fadeNotes };
  }, []);

  const activePath = useDerivedValue(() => notePathsShared.value.active, [notePathsShared]);
  const hitPath = useDerivedValue(() => notePathsShared.value.hit, [notePathsShared]);
  const missPath = useDerivedValue(() => notePathsShared.value.miss, [notePathsShared]);
  const dashPath = useDerivedValue(() => notePathsShared.value.dash, [notePathsShared]);
  const fadeNotes = useDerivedValue(() => notePathsShared.value.fadeNotes, [notePathsShared]);

  const coinFlashTextStyle = useAnimatedStyle(() => {
    return {
      color: interpolateColor(
        coinFlashOpacity.value,
        [0, 0.3],
        ['#ffffff', '#00ff00']
      ),
    };
  });
  const laneTapGestures = useMemo(() => {
    return Array.from({ length: LANE_COUNT }).map((_, laneIndex) =>
      Gesture.Pan()
        .maxPointers(1)
        .onBegin(() => {
          'worklet';
          const laneStates = laneInteractionShared.value;
          const laneState = laneStates[laneIndex];
          laneState.isPressing = true;
          laneState.swipeSatisfied = false;
          laneState.noteIndex = -1;
          if (gameStateShared.value !== 'playing') {
            laneState.isPressing = false;
            return;
          }
          const chartBuffers = noteChartShared.value;
          const totalNotes = chartBuffers.count;
          if (!totalNotes) {
            registerManualMiss();
            laneState.isPressing = false;
            return;
          }
          const states = noteVisualShared.value.states;
          const fades = noteVisualShared.value.fadeTimes;
          const laneMetrics = laneMetricsShared.value;
          const { height, width } = laneMetrics;
          const playableHeight = Math.max(0, height - HIT_LINE_OFFSET);
          const laneWidth = width > 0 ? width / LANE_COUNT : 0;
          const noteWidth = laneWidth > 0 ? Math.max(NOTE_MIN_WIDTH, laneWidth * NOTE_WIDTH_RATIO) : 0;
          if (!playableHeight || !laneWidth || !noteWidth) {
            registerManualMiss();
            laneState.isPressing = false;
            return;
          }
          const noteLength = Math.min(
            Math.max(playableHeight * 0.28, NOTE_MIN_LENGTH),
            NOTE_MAX_LENGTH,
            playableHeight
          );
          const noteSize = noteWidth && noteLength ? Math.min(noteWidth, noteLength) : 0;
          if (!noteLength || !noteSize) {
            registerManualMiss();
            laneState.isPressing = false;
            return;
          }
          const hitZoneCenter = height - HIT_LINE_OFFSET - noteSize / 2;
          const now = playbackTimeShared.value;
          const start = Math.max(0, firstVisibleIndexShared.value);
          const end = lastVisibleIndexShared.value >= start ? lastVisibleIndexShared.value : totalNotes - 1;
          let bestIndex = -1;
          let bestCoverage = 0;
          let bestAbsDelta = Number.POSITIVE_INFINITY;
          let bestJudgement: 'perfect' | 'great' | 'good' | null = null;
          for (let i = start; i <= end && i < totalNotes; i += 1) {
            if (chartBuffers.lanes[i] !== laneIndex) {
              continue;
            }
            if (states[i] !== NOTE_STATE_PENDING) {
              continue;
            }
            const noteTime = chartBuffers.times[i];
            const delta = noteTime - now;
            const absDelta = Math.abs(delta);
            if (absDelta > MISS_WINDOW) {
              continue;
            }
            const progress = 1 - delta / TRAVEL_TIME;
            const yBottom = progress * playableHeight;
            const noteCenter = yBottom - noteSize / 2;
            const centerDistance = Math.abs(noteCenter - hitZoneCenter);
            if (centerDistance >= noteSize) {
              continue;
            }
            const radius = noteSize / 2;
            const coverage = computeCircleOverlapRatio(centerDistance, radius);
            let candidateJudgement = getJudgementFromDelta(absDelta);
            if (candidateJudgement === 'perfect' && coverage < PERFECT_COVERAGE_MIN) {
              candidateJudgement = 'great';
            }
            if (candidateJudgement === 'great' && coverage < GREAT_COVERAGE_MIN) {
              candidateJudgement = 'good';
            }
            runOnJS(logCircleOverlap)(
              laneIndex,
              coverage,
              centerDistance,
              candidateJudgement ?? 'miss'
            );
            if (!candidateJudgement) {
              continue;
            }
            if (absDelta < bestAbsDelta || (absDelta === bestAbsDelta && coverage > bestCoverage)) {
              bestAbsDelta = absDelta;
              bestCoverage = coverage;
              bestIndex = i;
              bestJudgement = candidateJudgement;
            }
          }
          if (bestIndex === -1) {
            registerManualMiss();
            laneState.isPressing = false;
            return;
          }
          const judgement = bestJudgement ?? 'good';
          const noteTypeArray = chartBuffers.types;
          const noteDurationArray = chartBuffers.durations;
          const noteDirectionArray = chartBuffers.directions;
          const noteType = noteTypeArray ? noteTypeArray[bestIndex] : NOTE_TYPE_TAP;
          if (noteType === NOTE_TYPE_TAP) {
            registerWorkletHit(bestIndex, judgement, bestCoverage);
            return;
          }
          const stateArray = noteVisualShared.value.states;
          const fadeArray = noteVisualShared.value.fadeTimes;
          stateArray[bestIndex] = NOTE_STATE_HOLD_ACTIVE;
          noteVisualShared.value = {
            states: stateArray,
            fadeTimes: fadeArray,
          };
          laneState.active = true;
          laneState.noteIndex = bestIndex;
          laneState.type = noteType;
          laneState.judgement = judgement;
          laneState.coverage = bestCoverage;
          laneState.swipeDir =
            noteType === NOTE_TYPE_SWIPE && noteDirectionArray
              ? noteDirectionArray[bestIndex]
              : SWIPE_DIR_NONE;
          laneState.swipeSatisfied = false;
          laneState.releaseTime =
            noteType === NOTE_TYPE_HOLD && noteDurationArray
              ? chartBuffers.times[bestIndex] + noteDurationArray[bestIndex]
              : 0;
        })
        .onChange((event) => {
          'worklet';
          const laneState = laneInteractionShared.value[laneIndex];
          if (!laneState.active) {
            return;
          }
          if (laneState.type === NOTE_TYPE_SWIPE && !laneState.swipeSatisfied) {
            if (isSwipeDirectionSatisfied(laneState.swipeDir, event.translationX, event.translationY)) {
              laneState.swipeSatisfied = true;
              registerWorkletHit(laneState.noteIndex, laneState.judgement, laneState.coverage);
              resetLaneInteractionState(laneState);
              laneState.isPressing = false;
            }
          }
        })
        .onEnd(() => {
          'worklet';
          const laneState = laneInteractionShared.value[laneIndex];
          laneState.isPressing = false;
          if (!laneState.active) {
            return;
          }
          if (laneState.type === NOTE_TYPE_HOLD) {
            const now = playbackTimeShared.value;
            if (now >= laneState.releaseTime - GOOD_WINDOW) {
              registerWorkletHit(laneState.noteIndex, laneState.judgement, laneState.coverage);
            } else {
              registerManualMiss(laneState.noteIndex);
            }
            resetLaneInteractionState(laneState);
            return;
          }
          if (laneState.type === NOTE_TYPE_SWIPE) {
            if (!laneState.swipeSatisfied) {
              registerManualMiss(laneState.noteIndex);
            }
            resetLaneInteractionState(laneState);
          }
        })
        .onFinalize(() => {
          'worklet';
          laneInteractionShared.value[laneIndex].isPressing = false;
        })
    );
  }, [
    firstVisibleIndexShared,
    gameStateShared,
    handleLaneTapMiss,
    laneInteractionShared,
    laneMetricsShared,
    lastVisibleIndexShared,
    noteChartShared,
    noteVisualShared,
    playbackTimeShared,
    registerManualMiss,
    registerWorkletHit,
    resetLaneInteractionState,
  ]);

  const scoreAnimatedProps = useAnimatedProps(() => {
    return { text: formatNumberWithSeparators(scoreShared.value) };
  });
  const comboAnimatedProps = useAnimatedProps(() => {
    return { text: formatNumberWithSeparators(comboShared.value) };
  });
  const accuracyAnimatedProps = useAnimatedProps(() => {
    const noteCount = totalNotesShared.value;
    if (!noteCount) {
      return { text: '0.0%' };
    }
    const maxScore = noteCount * PERFECT_POINTS;
    const ratio = maxScore > 0 ? scoreShared.value / maxScore : 0;
    return { text: formatPercentageFromRatio(ratio) };
  });
  const perfectAnimatedProps = useAnimatedProps(() => {
    return { text: formatNumberWithSeparators(judgementCountsShared.value.perfect) };
  });
  const greatAnimatedProps = useAnimatedProps(() => {
    return { text: formatNumberWithSeparators(judgementCountsShared.value.great) };
  });
  const goodAnimatedProps = useAnimatedProps(() => {
    return { text: formatNumberWithSeparators(judgementCountsShared.value.good) };
  });
  const missAnimatedProps = useAnimatedProps(() => {
    return { text: formatNumberWithSeparators(judgementCountsShared.value.miss) };
  });
  const overlapDebugProps = useAnimatedProps(() => {
    const label = lastTapLabelShared.value;
    if (!label) {
      return { text: '' };
    }
    const percent = Math.round(Math.max(0, Math.min(1, lastTapCoverageShared.value)) * 100);
    const upper = label.toUpperCase();
    return { text: label === 'miss' ? 'Overlap 0% (MISS)' : `Overlap ${percent}% (${upper})` };
  });
  const overlapDebugStyle = useAnimatedStyle(() => {
    if (!lastTapLabelShared.value) {
      return { opacity: 0 };
    }
    const age = playbackTimeShared.value - lastTapTimestampShared.value;
    const opacity =
      lastTapTimestampShared.value < 0
        ? 0
        : Math.max(0, 1 - Math.max(0, age) / 2);
    return { opacity };
  });

  const renderGameBoard = () => {
    if (!chart) {
      return null;
    }
    const laneWidth = laneLayout.width > 0 ? laneLayout.width / LANE_COUNT : 0;
    const playableHeight = Math.max(0, laneLayout.height - HIT_LINE_OFFSET);
    const noteWidth = laneWidth > 0 ? Math.max(NOTE_MIN_WIDTH, laneWidth * NOTE_WIDTH_RATIO) : 0;
    const noteLength = playableHeight
      ? Math.min(Math.max(playableHeight * 0.28, NOTE_MIN_LENGTH), NOTE_MAX_LENGTH, playableHeight)
      : 0;
    const noteDiameter = noteWidth && noteLength ? Math.min(noteWidth, noteLength) : 0;
    const laneColor = '#000000';
    return (
      <View
        style={styles.laneWrapper}
        onLayout={(event) => {
          const { width, height } = event.nativeEvent.layout;
          setLaneLayout({ width, height });
          laneMetricsShared.value = { width, height };
        }}
      >
        <Canvas style={styles.skiaCanvas}>
          <Rect
            x={0}
            y={0}
            width={laneLayout.width || windowWidth}
            height={laneLayout.height || windowHeight}
            color="#000000"
          />
          {laneWidth > 0 && (
            <Group>
              {Array.from({ length: LANE_COUNT }).map((_, laneIndex) => (
                <Group key={`lane-bg-${laneIndex}`}>
                  <Rect
                    x={laneWidth * laneIndex}
                    y={0}
                    width={laneWidth}
                    height={laneLayout.height}
                    color={laneColor}
                  />
                  <Rect
                    x={laneWidth * laneIndex}
                    y={0}
                    width={laneWidth}
                    height={laneLayout.height}
                    color={laneColor}
                  />
                </Group>
              ))}
              {Array.from({ length: LANE_COUNT - 1 }).map((_, index) => (
                <Rect
                  key={`separator-${index}`}
                  x={laneWidth * (index + 1)}
                  y={0}
                  width={1}
                  height={laneLayout.height}
                  color="rgba(255,255,255,0.2)"
                />
              ))}
            </Group>
          )}
          {laneLayout.width > 0 && laneLayout.height > 0 && (
            <>
              <Group>
                <Path path={activePath} color="#ffffff" />
                <Path path={missPath} color="rgba(255,255,255,0.16)" />
                <Path path={dashPath} color="#000000" />
                {Array.from({ length: fadeNotes.value.length }).map((_, index) => {
                  const fadeNote = fadeNotes.value[index];
                  if (!fadeNote) return null;
                  return (
                    <Group key={`fade-${index}`} opacity={fadeNote.opacity}>
                      <Path path={fadeNote.path} color="#ffffff" />
                      <Path path={fadeNote.dashPath} color="#000000" />
                    </Group>
                  );
                })}
              </Group>
              {noteDiameter > 0 && (
                <Group>
                  {Array.from({ length: LANE_COUNT }).map((_, laneIndex) => {
                    const laneCenterX = laneWidth * laneIndex + laneWidth / 2;
                    const circleX = laneCenterX - noteDiameter / 2;
                    const circleY = laneLayout.height - HIT_LINE_OFFSET - noteDiameter;
                    const innerInset = Math.min(noteDiameter * 0.3, 10);
                    const innerSize = Math.max(0, noteDiameter - innerInset * 2);
                    return (
                      <Group key={`hit-target-${laneIndex}`}>
                        <RoundedRect
                          x={circleX}
                          y={circleY}
                          width={noteDiameter}
                          height={noteDiameter}
                          r={noteDiameter / 2}
                          color="rgba(255,255,255,0.08)"
                        />
                        {innerSize > 0 && (
                          <RoundedRect
                            x={circleX + innerInset}
                            y={circleY + innerInset}
                            width={innerSize}
                            height={innerSize}
                            r={innerSize / 2}
                            color="rgba(255,255,255,0.18)"
                          />
                        )}
                      </Group>
                    );
                  })}
                </Group>
              )}
            </>
          )}
        </Canvas>
        <View pointerEvents="none" style={styles.hud}>
          <View style={styles.hudPillRow}>
            <View style={styles.hudPill}>
              <Text style={styles.hudPillLabel}>Score</Text>
              <AnimatedHUDText animatedProps={scoreAnimatedProps} style={styles.hudPillValue} />
            </View>
            <View style={styles.hudPill}>
              <Text style={styles.hudPillLabel}>Combo</Text>
              <AnimatedHUDText animatedProps={comboAnimatedProps} style={styles.hudPillValue} />
            </View>
            <View style={styles.hudPill}>
              <Text style={styles.hudPillLabel}>Accuracy</Text>
              <AnimatedHUDText animatedProps={accuracyAnimatedProps} style={styles.hudPillValue} />
            </View>
          </View>
          <View style={styles.hudJudgementRow}>
            <View style={styles.hudBadge}>
              <Text style={styles.hudBadgeLabel}>Perfect</Text>
              <AnimatedHUDText animatedProps={perfectAnimatedProps} style={styles.hudBadgeValue} />
            </View>
            <View style={styles.hudBadge}>
              <Text style={styles.hudBadgeLabel}>Great</Text>
              <AnimatedHUDText animatedProps={greatAnimatedProps} style={styles.hudBadgeValue} />
            </View>
            <View style={styles.hudBadge}>
              <Text style={styles.hudBadgeLabel}>Good</Text>
              <AnimatedHUDText animatedProps={goodAnimatedProps} style={styles.hudBadgeValue} />
            </View>
            <View style={styles.hudBadge}>
              <Text style={styles.hudBadgeLabel}>Miss</Text>
              <AnimatedHUDText animatedProps={missAnimatedProps} style={styles.hudBadgeValue} />
            </View>
          </View>
        </View>
        {laneWidth > 0 && (
          <View
            style={styles.laneTouchOverlay}
            pointerEvents={gameState === 'playing' ? 'auto' : 'none'}
          >
            {laneTapGestures.map((gesture, laneIndex) => (
              <GestureDetector key={`lane-touch-${laneIndex}`} gesture={gesture}>
                <View
                  style={[
                    styles.laneTouchZone,
                    {
                      width: laneWidth,
                      left: laneWidth * laneIndex,
                    },
                  ]}
                />
              </GestureDetector>
            ))}
          </View>
        )}
        <View pointerEvents="none" style={styles.overlapDebugContainer}>
          <AnimatedHUDText
            animatedProps={overlapDebugProps}
            style={[styles.overlapDebugText, overlapDebugStyle]}
          />
        </View>
        {feedback && <Text style={styles.feedbackText}>{feedback}</Text>}
      </View>
    );
  };

  const currentDrop = shuffledDrops[currentDropIndex];

  if (validDrops.length === 0 && !fetching && !fetchError) {
    return (
      <LinearGradient colors={BACKGROUND_GRADIENT} style={styles.gradient}>
        <SafeAreaView style={styles.safeArea}>
          <View style={styles.centered}>
            <ActivityIndicator size="large" color="#A9B5FF" />
            <Text style={styles.statusText}>Loading your songs...</Text>
          </View>
        </SafeAreaView>
      </LinearGradient>
    );
  }

  const showFullScreenGame = chart && currentDrop && !fetchError && !fetching;

  return (
    <LinearGradient colors={BACKGROUND_GRADIENT} style={styles.gradient}>
      <Stack.Screen options={{ headerShown: false }} />
      <SafeAreaView style={styles.safeArea}>
        {showFullScreenGame ? (
          <View style={styles.fullScreenContainer}>
            <View style={styles.topBar}>
              <TouchableOpacity style={styles.backButton} onPress={() => router.back()}>
                <Text style={styles.backButtonText}>Back</Text>
              </TouchableOpacity>
              <View style={styles.statsHeader}>
                <View style={styles.statChip}>
                  <Text style={styles.statChipLabel}>Songs</Text>
                  <Text style={styles.statChipValue}>{songsPlayed}</Text>
                </View>
                <View style={styles.statChip}>
                  <Text style={styles.statChipLabel}>Coins</Text>
                  <Animated.Text style={[styles.statChipValue, coinFlashTextStyle]}>
                    {totalCoinsEarned}
                  </Animated.Text>
                </View>
              </View>
            </View>
            <View style={styles.gameContainer}>
              {renderGameBoard()}
              {gameState === 'ready' && isAudioReady && (
                <TouchableOpacity
                  style={styles.tapToStartOverlay}
                  activeOpacity={0.8}
                  onPress={handleStart}
                >
                  <Text style={styles.tapToStartText}>Tap to Start</Text>
                </TouchableOpacity>
              )}
              {gameState === 'playing' && (
                <View style={styles.controlsRowFullScreen}>
                  <TouchableOpacity
                    style={[styles.secondaryButton, { flex: 1 }]}
                    onPress={handleStop}
                  >
                    <Text style={styles.secondaryButtonText}>Stop</Text>
                  </TouchableOpacity>
                </View>
              )}
            </View>
          </View>
        ) : (
          <ScrollView
            contentContainerStyle={styles.scrollContainer}
            scrollEnabled={gameState !== 'playing'}
            keyboardShouldPersistTaps="handled"
            nestedScrollEnabled={true}
          >
            <View style={[styles.topBar, { position: 'relative', marginBottom: 16 }]}>
              <TouchableOpacity style={styles.backButton} onPress={() => router.back()}>
                <Text style={styles.backButtonText}>Back</Text>
              </TouchableOpacity>
              <View style={styles.statsHeader}>
                <View style={styles.statChip}>
                  <Text style={styles.statChipLabel}>Songs</Text>
                  <Text style={styles.statChipValue}>{songsPlayed}</Text>
                </View>
                <View style={styles.statChip}>
                  <Text style={styles.statChipLabel}>Coins</Text>
                  <Animated.Text style={[styles.statChipValue, coinFlashTextStyle]}>
                    {totalCoinsEarned}
                  </Animated.Text>
                </View>
              </View>
            </View>

            {fetchError && validDrops.length === 0 ? (
              <View style={styles.centered}>
                <Text style={styles.errorText}>{fetchError}</Text>
                <TouchableOpacity style={styles.primaryButton} onPress={() => router.back()}>
                  <Text style={styles.primaryButtonText}>Go Back</Text>
                </TouchableOpacity>
              </View>
            ) : fetching ? (
              <View style={styles.centered}>
                <ActivityIndicator size="large" color="#A9B5FF" />
                <Text style={styles.statusText}>Loading beat map...</Text>
              </View>
            ) : fetchError ? (
              <View style={styles.centered}>
                <Text style={styles.errorText}>{fetchError}</Text>
                <TouchableOpacity style={styles.primaryButton} onPress={() => currentDrop && fetchChart(currentDrop.id)}>
                  <Text style={styles.primaryButtonText}>Retry</Text>
                </TouchableOpacity>
              </View>
            ) : null}
          </ScrollView>
        )}
      </SafeAreaView>
    </LinearGradient>
  );
}

const styles = StyleSheet.create({
  safeArea: {
    flex: 1,
  },
  gradient: {
    flex: 1,
  },
  scrollContainer: {
    padding: 16,
    paddingBottom: 64,
  },
  fullScreenContainer: {
    flex: 1,
    position: 'relative',
  },
  topBar: {
    position: 'absolute',
    top: 0,
    left: 0,
    right: 0,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: 16,
    paddingTop: 8,
    paddingBottom: 8,
    zIndex: 20,
  },
  backButton: {
    paddingVertical: 8,
    paddingHorizontal: 14,
    borderRadius: 999,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.3)',
  },
  backButtonText: {
    color: '#fff',
    fontWeight: '600',
  },
  statsHeader: {
    flexDirection: 'row',
    gap: 12,
  },
  statChip: {
    borderRadius: 999,
    paddingHorizontal: 14,
    paddingVertical: 8,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.12)',
    backgroundColor: 'rgba(3,5,28,0.7)',
  },
  statChipLabel: {
    color: '#8f92d9',
    fontSize: 10,
    textTransform: 'uppercase',
    marginBottom: 2,
    letterSpacing: 0.5,
  },
  statChipValue: {
    color: '#fff',
    fontWeight: '700',
    fontSize: 16,
  },
  gameContainer: {
    flex: 1,
    position: 'relative',
  },
  laneWrapper: {
    flex: 1,
    overflow: 'hidden',
    backgroundColor: '#000000',
    position: 'relative',
  },
  skiaCanvas: {
    ...StyleSheet.absoluteFillObject,
  },
  hud: {
    position: 'absolute',
    top: 14,
    left: 14,
    right: 14,
    flexDirection: 'column',
    gap: 10,
    zIndex: 4,
  },
  hudPillRow: {
    flexDirection: 'row',
    gap: 10,
  },
  hudPill: {
    flex: 1,
    borderRadius: 18,
    paddingVertical: 10,
    paddingHorizontal: 14,
    backgroundColor: 'rgba(6,7,30,0.85)',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.08)',
  },
  hudPillLabel: {
    color: '#aaa',
    fontSize: 11,
    textTransform: 'uppercase',
    letterSpacing: 0.8,
    marginBottom: 4,
  },
  hudPillValue: {
    color: '#fff',
    fontSize: 18,
    fontWeight: '700',
  },
  hudJudgementRow: {
    flexDirection: 'row',
    gap: 8,
  },
  hudBadge: {
    flex: 1,
    borderRadius: 12,
    paddingVertical: 8,
    paddingHorizontal: 10,
    backgroundColor: 'rgba(6,7,30,0.85)',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.06)',
  },
  hudBadgeLabel: {
    color: '#b7b9f5',
    textTransform: 'uppercase',
    fontSize: 10,
    letterSpacing: 0.6,
  },
  hudBadgeValue: {
    color: '#fff',
    fontWeight: '700',
    fontSize: 14,
    marginTop: 2,
  },
  laneTouchOverlay: {
    ...StyleSheet.absoluteFillObject,
    zIndex: 10,
  },
  laneTouchZone: {
    position: 'absolute',
    bottom: HIT_LINE_OFFSET,
    height: NOTE_MAX_LENGTH,
    alignItems: 'center',
    justifyContent: 'center',
  },
  overlapDebugContainer: {
    position: 'absolute',
    left: 0,
    right: 0,
    bottom: HIT_LINE_OFFSET + NOTE_MAX_LENGTH + 8,
    alignItems: 'center',
    zIndex: 12,
  },
  overlapDebugText: {
    color: '#8ef5ff',
    fontSize: 14,
    fontWeight: '600',
  },
  lanePad: {
    width: '80%',
    borderRadius: 999,
    paddingVertical: 14,
    alignItems: 'center',
    justifyContent: 'center',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.25)',
    overflow: 'hidden',
    position: 'relative',
  },
  lanePadGlow: {
    position: 'absolute',
    top: -24,
    left: -24,
    right: -24,
    bottom: -24,
    backgroundColor: 'transparent',
    opacity: 0,
  },
  lanePadLabel: {
    color: '#fff',
    fontWeight: '700',
    fontSize: 18,
    textTransform: 'uppercase',
  },
  feedbackText: {
    position: 'absolute',
    top: '40%',
    left: 0,
    right: 0,
    textAlign: 'center',
    color: '#ffffff',
    fontSize: 32,
    fontWeight: '700',
    letterSpacing: 2,
  },
  laneShimmer: {
    ...StyleSheet.absoluteFillObject,
    zIndex: 1,
  },
  hitLineGlow: {
    position: 'absolute',
    left: 20,
    right: 20,
    height: 140,
    bottom: HIT_LINE_OFFSET - 40,
    zIndex: 1,
  },
  hitLineMarker: {
    position: 'absolute',
    left: 24,
    right: 24,
    height: 4,
    bottom: HIT_LINE_OFFSET - 6,
    borderRadius: 999,
    backgroundColor: 'rgba(255,255,255,0.4)',
    zIndex: 2,
  },
  trackHeader: {
    flexDirection: 'row',
    marginBottom: 18,
    alignItems: 'center',
    padding: 16,
    borderRadius: 24,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.08)',
    backgroundColor: 'rgba(6,7,26,0.85)',
    gap: 16,
  },
  artwork: {
    width: 82,
    height: 82,
    borderRadius: 20,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.2)',
  },
  artworkPlaceholder: {
    backgroundColor: '#1f213a',
  },
  trackDetails: {
    flex: 1,
  },
  trackTitle: {
    color: '#fff',
    fontSize: 22,
    fontWeight: '700',
  },
  trackArtist: {
    color: '#cfd2ff',
    marginTop: 6,
    fontSize: 15,
  },
  trackMetaRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 8,
    marginTop: 10,
  },
  trackMeta: {
    color: '#8b8fc7',
    fontSize: 13,
  },
  trackBadgeRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    marginTop: 10,
  },
  trackBadge: {
    borderRadius: 999,
    paddingHorizontal: 12,
    paddingVertical: 6,
    backgroundColor: 'rgba(255,255,255,0.08)',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.08)',
  },
  trackBadgeText: {
    color: '#fff',
    fontSize: 12,
    fontWeight: '600',
  },
  controlsRow: {
    flexDirection: 'row',
    alignItems: 'center',
    marginBottom: 20,
  },
  controlsRowFullScreen: {
    position: 'absolute',
    bottom: 0,
    left: 0,
    right: 0,
    flexDirection: 'row',
    alignItems: 'center',
    paddingHorizontal: 16,
    paddingBottom: 16,
    paddingTop: 8,
    zIndex: 20,
  },
  primaryButton: {
    flex: 1,
    backgroundColor: '#3942ff',
    paddingVertical: 14,
    borderRadius: 16,
    alignItems: 'center',
  },
  primaryButtonText: {
    color: '#fff',
    fontWeight: '700',
    fontSize: 16,
  },
  secondaryButton: {
    borderWidth: 1,
    borderColor: '#5b5f99',
    paddingVertical: 10,
    paddingHorizontal: 16,
    borderRadius: 16,
  },
  secondaryButtonText: {
    color: '#cfd2ff',
    fontWeight: '600',
  },
  endRunButton: {
    marginLeft: 12,
  },
  statsCard: {
    backgroundColor: 'rgba(8,9,22,0.8)',
    padding: 16,
    borderRadius: 20,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.05)',
    marginBottom: 20,
  },
  statsRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingVertical: 6,
  },
  statLabel: {
    color: '#a2a6d4',
  },
  statValue: {
    color: '#fff',
    fontWeight: '600',
  },
  sectionTitle: {
    color: '#fff',
    fontWeight: '700',
    fontSize: 18,
    marginBottom: 12,
  },
  statusText: {
    color: '#cfd2ff',
    textAlign: 'center',
    marginTop: 12,
  },
  errorText: {
    color: '#ff9494',
    textAlign: 'center',
    marginBottom: 12,
  },
  centered: {
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: 80,
  },
  buttonDisabled: {
    opacity: 0.5,
  },
  tapToStartOverlay: {
    ...StyleSheet.absoluteFillObject,
    backgroundColor: 'rgba(0, 0, 0, 0.6)',
    alignItems: 'center',
    justifyContent: 'center',
    borderRadius: 20,
    zIndex: 5,
  },
  tapToStartText: {
    color: '#fff',
    fontSize: 24,
    fontWeight: '700',
  },
});

```

## FILE: tune64/app/rhythm-game/[dropId].tsx

```tsx
import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  Dimensions,
  Image,
  SafeAreaView,
  ScrollView,
  StyleSheet,
  Text,
  TouchableOpacity,
  View,
} from 'react-native';
import { Audio, AVPlaybackStatus } from 'expo-av';
import { LinearGradient } from 'expo-linear-gradient';
import { Canvas, Group, Path, Rect, Skia } from '@shopify/react-native-skia';
import { SharedValue, useDerivedValue, useSharedValue } from 'react-native-reanimated';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { supabase } from '@/lib/supabase';
import { useUserProfile } from '@/src/providers/UserProfileProvider';

const LANE_COUNT = 3;
const TRAVEL_TIME = 2.2; // seconds for a note to travel from top to hit line
const PERFECT_WINDOW = 0.08;
const GREAT_WINDOW = 0.14;
const GOOD_WINDOW = 0.22;
const MISS_WINDOW = 0.28;
const HIT_LINE_OFFSET = 90;
const PERFECT_POINTS = 300;
const INPUT_OFFSET = 0.06;

const HIT_WINDOW_CONFIG = {
  perfect: PERFECT_WINDOW,
  great: GREAT_WINDOW,
  good: GOOD_WINDOW,
  miss: MISS_WINDOW,
};

interface RhythmChartResponse {
  dropId: number;
  trackId: string;
  trackTitle: string | null;
  artistName: string | null;
  albumTitle: string | null;
  imageUrl: string | null;
  previewUrl: string;
  duration: number | null;
  colors: {
    background: string | null;
    border: string | null;
  };
  beats: {
    times: number[];
    count: number;
    tempo: number | null;
    version: string;
    source: string;
    refreshedAt: string;
    wasRefreshed: boolean;
  };
}

interface SubmitRunResponse {
  coinsAwarded: number;
  score: number;
  accuracy: number;
  noteCount: number;
  trackId: string;
  maxCombo: number;
  newBalance: number | null;
}

type GameState = 'loading' | 'ready' | 'playing' | 'finished';

type Note = {
  id: string;
  time: number;
  lane: number;
  hit: boolean;
  missed: boolean;
  renderIndex: number;
};

type NoteRenderNode = {
  time: number;
  lane: number;
  state: 0 | 1 | 2; // 0 active, 1 hit, 2 missed
};

const laneLabels = ['A', 'B', 'C'];
const NOTE_HEIGHT = 18;
const NOTE_RADIUS = 9;
const LANE_PADDING = 16;

const windowWidth = Dimensions.get('window').width;

export default function RhythmGameScreen() {
  const { dropId } = useLocalSearchParams<{ dropId?: string | string[] }>();
  const router = useRouter();
  const { refreshUserProfile } = useUserProfile();

  const dropParam = Array.isArray(dropId) ? dropId[0] : dropId;
  const dropNumericId = dropParam ? Number(dropParam) : NaN;

  const [gameState, setGameState] = useState<GameState>('loading');
  const [chart, setChart] = useState<RhythmChartResponse | null>(null);
  const [isAudioReady, setIsAudioReady] = useState(false);
  const [fetching, setFetching] = useState(true);
  const [fetchError, setFetchError] = useState<string | null>(null);
  const [score, setScore] = useState(0);
  const [judgements, setJudgements] = useState({ perfect: 0, great: 0, good: 0, miss: 0 });
  const [combo, setCombo] = useState(0);
  const [maxCombo, setMaxCombo] = useState(0);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [laneLayout, setLaneLayout] = useState({ width: 0, height: 0 });
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState<string | null>(null);
  const [submitResult, setSubmitResult] = useState<SubmitRunResponse | null>(null);
  const [runDurationMs, setRunDurationMs] = useState(0);

  const notesRef = useRef<Note[]>([]);
  const notesByLaneRef = useRef<Note[][]>(Array.from({ length: LANE_COUNT }, () => []));
  const noteRenderStateRef = useRef<NoteRenderNode[]>([]);
  const nextMissIndexRef = useRef(0);
  const soundRef = useRef<Audio.Sound | null>(null);
  const runStartRef = useRef<number | null>(null);
  const playbackTimeRef = useRef(0);
  const playbackTimeShared = useSharedValue(0);
  const notesRenderShared = useSharedValue<NoteRenderNode[]>([]);
  const laneMetricsShared = useSharedValue({ width: 0, height: 0 });

  const updateNoteRenderState = useCallback(
    (renderIndex: number, newState: NoteRenderNode['state']) => {
      const current = noteRenderStateRef.current;
      const target = current[renderIndex];
      if (!target || target.state === newState) {
        return;
      }
      const next = current.slice();
      next[renderIndex] = { ...target, state: newState };
      noteRenderStateRef.current = next;
      notesRenderShared.value = next;
    },
    [notesRenderShared]
  );
  const gameStateRef = useRef<GameState>('loading');

  const accuracy = useMemo(() => {
    if (!chart || !chart.beats.count) {
      return 0;
    }
    const maxScore = chart.beats.count * PERFECT_POINTS;
    return maxScore > 0 ? score / maxScore : 0;
  }, [chart, score]);

  useEffect(() => {
    gameStateRef.current = gameState;
  }, [gameState]);

  const loadNotes = useCallback((beatTimes: number[]) => {
    const allNotes: Note[] = [];
    const byLane: Note[][] = Array.from({ length: LANE_COUNT }, () => []);
    const renderNodes: NoteRenderNode[] = [];

    beatTimes.forEach((time, idx) => {
      const lane = idx % LANE_COUNT;
      const note: Note = {
        id: `${idx}-${time.toFixed(3)}`,
        time,
        lane,
        hit: false,
        missed: false,
        renderIndex: idx,
      };
      allNotes.push(note);
      byLane[lane].push(note);
      renderNodes.push({ time, lane, state: 0 });
    });

    notesRef.current = allNotes;
    notesByLaneRef.current = byLane;
    noteRenderStateRef.current = renderNodes;
    notesRenderShared.value = renderNodes;
    nextMissIndexRef.current = 0;
  }, []);

  const resetStats = useCallback(() => {
    setScore(0);
    setJudgements({ perfect: 0, great: 0, good: 0, miss: 0 });
    setCombo(0);
    setMaxCombo(0);
    setFeedback(null);
    setSubmitError(null);
    setSubmitResult(null);
    notesRef.current.forEach((note) => {
      note.hit = false;
      note.missed = false;
    });
    noteRenderStateRef.current = noteRenderStateRef.current.map((node) => ({ ...node, state: 0 }));
    notesRenderShared.value = noteRenderStateRef.current;
    nextMissIndexRef.current = 0;
  }, [notesRenderShared]);

  const evaluateMisses = useCallback((currentTime: number) => {
    if (gameStateRef.current !== 'playing') {
      return;
    }
    const notes = notesRef.current;
    let index = nextMissIndexRef.current;
    let missesToAdd = 0;

    while (index < notes.length && currentTime - notes[index].time > MISS_WINDOW) {
      const note = notes[index];
      if (!note.hit && !note.missed) {
        note.missed = true;
        updateNoteRenderState(note.renderIndex, 2);
        missesToAdd += 1;
      }
      index += 1;
    }

    nextMissIndexRef.current = index;

    if (missesToAdd > 0) {
      setJudgements((prev) => ({ ...prev, miss: prev.miss + missesToAdd }));
      setCombo(0);
    }
  }, [updateNoteRenderState]);

  const fetchChart = useCallback(
    async (forceRefresh = false) => {
      if (!dropNumericId) {
        setFetchError('Missing drop identifier.');
        return;
      }
      setFetching(true);
      setFetchError(null);
      setGameState('loading');
      setIsAudioReady(false);
      try {
        const { data, error } = await supabase.functions.invoke<RhythmChartResponse>(
          'rhythm-game-get-chart',
          {
            body: {
              drop_id: dropNumericId,
              force_refresh: forceRefresh,
            },
          }
        );
        if (error) {
          throw new Error(error.message);
        }
        if (!data) {
          throw new Error('No beat data returned.');
        }
        setChart(data);
        loadNotes(data.beats.times);
      } catch (error) {
        console.error('Failed to load rhythm chart', error);
        setFetchError(error instanceof Error ? error.message : 'Unable to load chart');
      } finally {
        setFetching(false);
      }
    },
    [dropNumericId, loadNotes]
  );

  useEffect(() => {
    fetchChart();
    return () => {
      soundRef.current?.unloadAsync().catch(() => undefined);
    };
  }, [fetchChart]);

  const finishGame = useCallback(() => {
    soundRef.current?.stopAsync().catch(() => undefined);
    if (runStartRef.current) {
      setRunDurationMs(Date.now() - runStartRef.current);
      runStartRef.current = null;
    }
    setGameState('finished');
  }, []);

  const fetchDeezerPreviewUrl = useCallback(async (trackId: string): Promise<string> => {
    try {
      const apiUrl = `https://api.deezer.com/track/${trackId}`;
      const response = await fetch(apiUrl);
      if (!response.ok) {
        throw new Error(`Deezer API request failed: ${response.status}`);
      }
      const trackData = await response.json();
      if (trackData.error) {
        throw new Error(trackData.error.message || 'Track not found on Deezer');
      }
      if (!trackData.preview) {
        throw new Error('No preview available for this track on Deezer');
      }
      return trackData.preview;
    } catch (error) {
      console.error('Failed to fetch Deezer preview URL', error);
      throw error;
    }
  }, []);

  const prepareAudio = useCallback(
    async (previewUrl: string) => {
      try {
        setIsAudioReady(false);
        if (soundRef.current) {
          await soundRef.current.stopAsync().catch(() => undefined);
          await soundRef.current.unloadAsync().catch(() => undefined);
          soundRef.current.setOnPlaybackStatusUpdate(null);
        }
        const { sound } = await Audio.Sound.createAsync(
          { uri: previewUrl },
          { shouldPlay: false, volume: 1 }
        );
        playbackTimeRef.current = 0;
        playbackTimeShared.value = 0;
        // Use 16ms interval (~60fps) for smooth time updates
        // This ensures playbackTimeShared updates frequently for smooth animation
        await sound.setProgressUpdateIntervalAsync(8);
        sound.setOnPlaybackStatusUpdate((status: AVPlaybackStatus) => {
          if (!status.isLoaded) {
            return;
          }
          const timeSeconds = status.positionMillis / 1000;
          playbackTimeRef.current = timeSeconds;
          playbackTimeShared.value = timeSeconds;
          evaluateMisses(timeSeconds);
          if (status.didJustFinish) {
            finishGame();
          }
        });
        soundRef.current = sound;
        setIsAudioReady(true);
      } catch (audioError) {
        console.error('Unable to prepare audio', audioError);
        setFetchError('Unable to load track preview.');
      }
    },
    [evaluateMisses, finishGame, playbackTimeShared]
  );

  useEffect(() => {
    if (chart?.trackId) {
      fetchDeezerPreviewUrl(chart.trackId)
        .then((previewUrl) => {
          prepareAudio(previewUrl);
        })
        .catch((error) => {
          console.error('Failed to fetch Deezer preview', error);
          setFetchError(error instanceof Error ? error.message : 'Unable to fetch track preview from Deezer.');
        });
    }
  }, [chart?.trackId, fetchDeezerPreviewUrl, prepareAudio]);

  useEffect(() => {
    if (chart && isAudioReady && !fetching) {
      setGameState('ready');
    }
  }, [chart, isAudioReady, fetching]);

  const handleLanePress = useCallback(
    (laneIndex: number) => {
      if (gameState !== 'playing' || !chart) {
        return;
      }
      const now = playbackTimeRef.current + INPUT_OFFSET;
      const laneNotes = notesByLaneRef.current[laneIndex] ?? [];
      const candidates = laneNotes.filter(
        (note) => !note.hit && !note.missed && Math.abs(note.time - now) <= MISS_WINDOW
      );
      if (!candidates.length) {
        setFeedback('Miss');
        setCombo(0);
        return;
      }
      const target = candidates.reduce((best, current) =>
        Math.abs(current.time - now) < Math.abs(best.time - now) ? current : best
      );
      const error = Math.abs(target.time - now);
      let judgement: 'perfect' | 'great' | 'good' = 'good';
      if (error <= PERFECT_WINDOW) {
        judgement = 'perfect';
      } else if (error <= GREAT_WINDOW) {
        judgement = 'great';
      }
      const points = judgement === 'perfect' ? 300 : judgement === 'great' ? 200 : 100;
      target.hit = true;
      updateNoteRenderState(target.renderIndex, 1);
      setScore((prev) => prev + points);
      setJudgements((prev) => ({ ...prev, [judgement]: prev[judgement] + 1 }));
      setCombo((prev) => {
        const nextCombo = prev + 1;
        setMaxCombo((prevMax) => Math.max(prevMax, nextCombo));
        return nextCombo;
      });
      setFeedback(judgement === 'perfect' ? 'Perfect' : judgement === 'great' ? 'Great' : 'Good');
    },
    [chart, gameState, updateNoteRenderState]
  );

  const handleStart = useCallback(async () => {
    if (!chart || !isAudioReady || !soundRef.current) {
      return;
    }
    resetStats();
    playbackTimeRef.current = 0;
    playbackTimeShared.value = 0;
    runStartRef.current = Date.now();
    setRunDurationMs(0);
    try {
      await soundRef.current.setPositionAsync(0);
      await soundRef.current.playAsync();
      setGameState('playing');
    } catch (error) {
      console.error('Failed to start audio', error);
      setFetchError('Unable to start playback.');
    }
  }, [chart, isAudioReady, playbackTimeShared, resetStats]);

  const handleSubmitRun = useCallback(async () => {
    if (!chart || !dropNumericId || submitting || gameState !== 'finished') {
      return;
    }
    setSubmitting(true);
    setSubmitError(null);
    try {
      const { data, error } = await supabase.functions.invoke<SubmitRunResponse>(
        'rhythm-game-submit-run',
        {
          body: {
            drop_id: dropNumericId,
            perfect: judgements.perfect,
            great: judgements.great,
            good: judgements.good,
            miss: judgements.miss,
            max_combo: maxCombo,
            duration_ms: runDurationMs,
            hit_windows: HIT_WINDOW_CONFIG,
          },
        }
      );
      if (error) {
        throw new Error(error.message);
      }
      if (!data) {
        throw new Error('No response received');
      }
      setSubmitResult(data);
      refreshUserProfile().catch(() => undefined);
    } catch (error) {
      console.error('Failed to submit run', error);
      setSubmitError(error instanceof Error ? error.message : 'Could not submit run');
    } finally {
      setSubmitting(false);
    }
  }, [chart, dropNumericId, gameState, judgements, maxCombo, refreshUserProfile, runDurationMs, submitting]);

  const notePathsShared = useDerivedValue(() => {
    'worklet';
    const { width, height } = laneMetricsShared.value;
    const laneWidth = width > 0 ? width / LANE_COUNT : 0;
    const noteWidth = Math.max(10, laneWidth - LANE_PADDING * 2);
    const playableHeight = Math.max(0, height - HIT_LINE_OFFSET);
    const activePath = Skia.Path.Make();
    const hitPath = Skia.Path.Make();
    const missPath = Skia.Path.Make();

    if (!width || !height || !laneWidth || !playableHeight || !noteWidth) {
      return { active: activePath, hit: hitPath, miss: missPath };
    }

    const now = playbackTimeShared.value;
    const noteData = notesRenderShared.value;

    // Pre-calculate constants outside the loop for better performance
    const invTravelTime = 1 / TRAVEL_TIME;
    const laneWidthHalf = laneWidth / 2;
    const noteWidthHalf = noteWidth / 2;

    for (let i = 0; i < noteData.length; i += 1) {
      const node = noteData[i];
      const delta = node.time - now;

      // Early exit: skip notes that are too far in the future
      if (delta > TRAVEL_TIME) {
        continue;
      }

      // Early exit: skip notes that are too far in the past
      if (delta < -MISS_WINDOW) {
        continue;
      }

      const progress = 1 - delta * invTravelTime;
      const y = Math.min(playableHeight, Math.max(0, progress * playableHeight));
      const x = laneWidth * node.lane + laneWidthHalf - noteWidthHalf;
      const rect = Skia.XYWHRect(x, y, noteWidth, NOTE_HEIGHT);
      const rrect = Skia.RRectXY(rect, NOTE_RADIUS, NOTE_RADIUS);

      if (node.state === 1) {
        hitPath.addRRect(rrect);
      } else if (node.state === 2) {
        missPath.addRRect(rrect);
      } else {
        activePath.addRRect(rrect);
      }
    }

    return { active: activePath, hit: hitPath, miss: missPath };
  }, []);

  // Direct access to avoid extra derived value overhead
  const activePath = useDerivedValue(() => notePathsShared.value.active, [notePathsShared]);
  const hitPath = useDerivedValue(() => notePathsShared.value.hit, [notePathsShared]);
  const missPath = useDerivedValue(() => notePathsShared.value.miss, [notePathsShared]);

  const renderGameBoard = () => {
    if (!chart) {
      return null;
    }
    const laneWidth = laneLayout.width > 0 ? laneLayout.width / LANE_COUNT : 0;
    return (
      <View
        style={styles.laneWrapper}
        onLayout={(event) => {
          const { width, height } = event.nativeEvent.layout;
          setLaneLayout({ width, height });
          laneMetricsShared.value = { width, height };
        }}
      >
        <Canvas style={styles.skiaCanvas}>
          <Rect
            x={0}
            y={0}
            width={laneLayout.width || windowWidth - 48}
            height={laneLayout.height || 0}
            color="rgba(12,14,35,0.9)"
          />
          {laneWidth > 0 && (
            <Group>
              {Array.from({ length: LANE_COUNT }).map((_, laneIndex) => (
                <Rect
                  key={`lane-bg-${laneIndex}`}
                  x={laneWidth * laneIndex + 6}
                  y={0}
                  width={laneWidth - 12}
                  height={laneLayout.height}
                  color="rgba(255,255,255,0.05)"
                />
              ))}
            </Group>
          )}
          <Rect
            x={0}
            y={Math.max(0, laneLayout.height - HIT_LINE_OFFSET)}
            width={laneLayout.width}
            height={4}
            color="rgba(255,255,255,0.35)"
          />
          {laneLayout.width > 0 && laneLayout.height > 0 && (
            <Group>
              <Path path={activePath} color="#ff6fd8" />
              <Path path={hitPath} color="#6fffcf" />
              <Path path={missPath} color="rgba(255,255,255,0.25)" />
            </Group>
          )}
        </Canvas>
        <View pointerEvents="none" style={styles.hud}>
          <Text style={styles.hudText}>Score {score.toLocaleString()}</Text>
          <Text style={styles.hudText}>Combo {combo}</Text>
          <Text style={styles.hudText}>{(accuracy * 100).toFixed(1)}%</Text>
        </View>
        {laneWidth > 0 && (
          <View style={styles.laneTouchOverlay} pointerEvents="box-none">
            {Array.from({ length: LANE_COUNT }).map((_, laneIndex) => (
              <TouchableOpacity
                key={`lane-touch-${laneIndex}`}
                activeOpacity={0.7}
                style={[styles.laneTouchZone, { width: laneWidth, left: laneWidth * laneIndex }]}
                onPress={() => handleLanePress(laneIndex)}
              >
                <Text style={styles.laneLabel}>{laneLabels[laneIndex]}</Text>
              </TouchableOpacity>
            ))}
          </View>
        )}
        {feedback && <Text style={styles.feedbackText}>{feedback}</Text>}
      </View>
    );
  };

  if (Number.isNaN(dropNumericId)) {
    return (
      <SafeAreaView style={styles.safeArea}>
        <View style={styles.centered}>
          <Text style={styles.errorText}>Invalid drop ID.</Text>
          <TouchableOpacity style={styles.secondaryButton} onPress={() => router.replace('/(tabs)/my-cards')}>
            <Text style={styles.secondaryButtonText}>Go Back</Text>
          </TouchableOpacity>
        </View>
      </SafeAreaView>
    );
  }

  return (
    <LinearGradient colors={["#050510", "#141633"]} style={styles.gradient}>
      <SafeAreaView style={styles.safeArea}>
        <ScrollView
          contentContainerStyle={styles.scrollContainer}
          scrollEnabled={gameState !== 'playing'}
        >
          <View style={styles.topBar}>
            <TouchableOpacity style={styles.backButton} onPress={() => router.replace('/(tabs)/my-cards')}>
              <Text style={styles.backButtonText}>Back</Text>
            </TouchableOpacity>
            <TouchableOpacity
              style={[styles.secondaryButton, { marginLeft: 12 }]}
              onPress={() => fetchChart(true)}
              disabled={gameState === 'playing'}
            >
              <Text style={styles.secondaryButtonText}>Refresh Beats</Text>
            </TouchableOpacity>
          </View>

          {fetching ? (
            <View style={styles.centered}>
              <ActivityIndicator size="large" color="#A9B5FF" />
              <Text style={styles.statusText}>Loading beat map...</Text>
            </View>
          ) : fetchError ? (
            <View style={styles.centered}>
              <Text style={styles.errorText}>{fetchError}</Text>
              <TouchableOpacity style={styles.primaryButton} onPress={() => fetchChart()}>
                <Text style={styles.primaryButtonText}>Retry</Text>
              </TouchableOpacity>
            </View>
          ) : chart ? (
            <>
              <View style={styles.trackHeader}>
                {chart.imageUrl ? (
                  <Image source={{ uri: chart.imageUrl }} style={styles.artwork} />
                ) : (
                  <View style={[styles.artwork, styles.artworkPlaceholder]} />
                )}
                <View style={{ flex: 1 }}>
                  <Text style={styles.trackTitle}>{chart.trackTitle ?? 'Unknown Track'}</Text>
                  <Text style={styles.trackArtist}>{chart.artistName ?? 'Unknown Artist'}</Text>
                  <Text style={styles.trackMeta}>
                    {chart.beats.tempo ? `${chart.beats.tempo.toFixed(1)} BPM` : 'Tempo TBD'} ·{' '}
                    {chart.beats.count} beats
                  </Text>
                </View>
              </View>

              <View style={styles.gameContainer}>{renderGameBoard()}</View>

              <View style={styles.controlsRow}>
                <TouchableOpacity
                  style={[styles.primaryButton, gameState === 'playing' && styles.buttonDisabled]}
                  disabled={gameState === 'playing' || !isAudioReady}
                  onPress={handleStart}
                >
                  <Text style={styles.primaryButtonText}>
                    {gameState === 'playing' ? 'Playing...' : 'Start Run'}
                  </Text>
                </TouchableOpacity>
                {gameState === 'playing' && (
                  <TouchableOpacity
                    style={[styles.secondaryButton, styles.endRunButton]}
                    onPress={finishGame}
                  >
                    <Text style={styles.secondaryButtonText}>End Run</Text>
                  </TouchableOpacity>
                )}
              </View>

              <View style={styles.statsCard}>
                <Text style={styles.sectionTitle}>Judgements</Text>
                <View style={styles.statsRow}>
                  <Text style={styles.statLabel}>Perfect</Text>
                  <Text style={styles.statValue}>{judgements.perfect}</Text>
                </View>
                <View style={styles.statsRow}>
                  <Text style={styles.statLabel}>Great</Text>
                  <Text style={styles.statValue}>{judgements.great}</Text>
                </View>
                <View style={styles.statsRow}>
                  <Text style={styles.statLabel}>Good</Text>
                  <Text style={styles.statValue}>{judgements.good}</Text>
                </View>
                <View style={styles.statsRow}>
                  <Text style={styles.statLabel}>Misses</Text>
                  <Text style={[styles.statValue, { color: '#ff7676' }]}>{judgements.miss}</Text>
                </View>
                <View style={styles.statsRow}>
                  <Text style={styles.statLabel}>Max Combo</Text>
                  <Text style={styles.statValue}>{maxCombo}</Text>
                </View>
                <View style={styles.statsRow}>
                  <Text style={styles.statLabel}>Accuracy</Text>
                  <Text style={styles.statValue}>{(accuracy * 100).toFixed(2)}%</Text>
                </View>
              </View>

              {gameState === 'finished' && (
                <View style={styles.submitCard}>
                  <Text style={styles.sectionTitle}>Submit Run</Text>
                  <Text style={styles.statusText}>
                    {submitResult
                      ? `You earned ${submitResult.coinsAwarded} coins!`
                      : 'Share your score to earn coins.'}
                  </Text>
                  {submitError && <Text style={styles.errorText}>{submitError}</Text>}
                  <TouchableOpacity
                    style={[styles.primaryButton, submitting && styles.buttonDisabled]}
                    disabled={submitting || Boolean(submitResult)}
                    onPress={handleSubmitRun}
                  >
                    <Text style={styles.primaryButtonText}>
                      {submitResult ? 'Submitted' : submitting ? 'Submitting...' : 'Submit Score'}
                    </Text>
                  </TouchableOpacity>
                  {submitResult?.newBalance != null && (
                    <Text style={styles.statusText}>
                      New Balance: {Math.round(Number(submitResult.newBalance)).toLocaleString()} coins
                    </Text>
                  )}
                </View>
              )}
            </>
          ) : null}
        </ScrollView>
      </SafeAreaView>
    </LinearGradient>
  );
}

const styles = StyleSheet.create({
  safeArea: {
    flex: 1,
  },
  gradient: {
    flex: 1,
  },
  scrollContainer: {
    padding: 16,
    paddingBottom: 64,
  },
  topBar: {
    flexDirection: 'row',
    alignItems: 'center',
    marginBottom: 16,
  },
  backButton: {
    paddingVertical: 8,
    paddingHorizontal: 14,
    borderRadius: 999,
    borderWidth: 1,
    borderColor: '#6f7dff',
  },
  backButtonText: {
    color: '#fff',
    fontWeight: '600',
  },
  gameContainer: {
    borderRadius: 24,
    padding: 12,
    backgroundColor: 'rgba(255,255,255,0.04)',
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.08)',
    marginBottom: 20,
  },
  laneWrapper: {
    borderRadius: 20,
    overflow: 'hidden',
    backgroundColor: '#050510',
    height: windowWidth > 420 ? 520 : 480,
    position: 'relative',
  },
  skiaCanvas: {
    ...StyleSheet.absoluteFillObject,
  },
  hud: {
    position: 'absolute',
    top: 12,
    left: 12,
    right: 12,
    flexDirection: 'row',
    justifyContent: 'space-between',
    zIndex: 2,
  },
  hudText: {
    color: '#fff',
    fontSize: 13,
  },
  laneTouchOverlay: {
    ...StyleSheet.absoluteFillObject,
  },
  laneTouchZone: {
    position: 'absolute',
    top: 0,
    bottom: 0,
    alignItems: 'center',
    justifyContent: 'flex-end',
    paddingBottom: 16,
  },
  laneLabel: {
    color: '#9292b8',
    fontSize: 13,
    textTransform: 'uppercase',
  },
  feedbackText: {
    position: 'absolute',
    top: '45%',
    left: 0,
    right: 0,
    textAlign: 'center',
    color: '#fff',
    fontSize: 24,
    fontWeight: '700',
    textShadowColor: 'rgba(0,0,0,0.5)',
    textShadowOffset: { width: 0, height: 2 },
    textShadowRadius: 6,
  },
  trackHeader: {
    flexDirection: 'row',
    marginBottom: 16,
    alignItems: 'center',
  },
  artwork: {
    width: 72,
    height: 72,
    borderRadius: 16,
    marginRight: 14,
  },
  artworkPlaceholder: {
    backgroundColor: '#1f213a',
  },
  trackTitle: {
    color: '#fff',
    fontSize: 20,
    fontWeight: '700',
  },
  trackArtist: {
    color: '#cfd2ff',
    marginTop: 4,
  },
  trackMeta: {
    color: '#8b8fc7',
    marginTop: 2,
    fontSize: 12,
  },
  controlsRow: {
    flexDirection: 'row',
    alignItems: 'center',
    marginBottom: 20,
  },
  primaryButton: {
    flex: 1,
    backgroundColor: '#3942ff',
    paddingVertical: 14,
    borderRadius: 16,
    alignItems: 'center',
  },
  primaryButtonText: {
    color: '#fff',
    fontWeight: '700',
    fontSize: 16,
  },
  secondaryButton: {
    borderWidth: 1,
    borderColor: '#5b5f99',
    paddingVertical: 10,
    paddingHorizontal: 16,
    borderRadius: 16,
  },
  secondaryButtonText: {
    color: '#cfd2ff',
    fontWeight: '600',
  },
  endRunButton: {
    marginLeft: 12,
  },
  statsCard: {
    backgroundColor: 'rgba(8,9,22,0.8)',
    padding: 16,
    borderRadius: 20,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.05)',
    marginBottom: 20,
  },
  submitCard: {
    backgroundColor: 'rgba(12,14,32,0.9)',
    padding: 16,
    borderRadius: 20,
    borderWidth: 1,
    borderColor: 'rgba(255,255,255,0.05)',
  },
  statsRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    paddingVertical: 6,
  },
  statLabel: {
    color: '#a2a6d4',
  },
  statValue: {
    color: '#fff',
    fontWeight: '600',
  },
  sectionTitle: {
    color: '#fff',
    fontWeight: '700',
    fontSize: 18,
    marginBottom: 12,
  },
  statusText: {
    color: '#cfd2ff',
    textAlign: 'center',
    marginTop: 12,
  },
  errorText: {
    color: '#ff9494',
    textAlign: 'center',
    marginBottom: 12,
  },
  centered: {
    alignItems: 'center',
    justifyContent: 'center',
    paddingVertical: 80,
  },
  buttonDisabled: {
    opacity: 0.5,
  },
});

```

## FILE: tune64/android/app/src/main/java/com/tune64/rhythm/GameRenderer.kt

```kotlin
package com.tune64.rhythm

import android.content.Context
import android.opengl.GLSurfaceView
import android.os.Handler
import android.os.Looper
import com.tune64.rhythm.chart.SampleCharts
import com.tune64.rhythm.judgement.JudgementResult
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10

class GameRenderer(
    private val context: Context,
    var judgementListener: (List<JudgementResult>) -> Unit,
    var onSongFinished: () -> Unit,
) : GLSurfaceView.Renderer {

    private val mainHandler = Handler(Looper.getMainLooper())
    private var surfaceWidth = 0
    private var surfaceHeight = 0
    private var startTimeNs = 0L
    private var chartConfigured = false
    private var isPlaying = false
    private var pendingChart: com.tune64.rhythm.chart.ChartData? = null

    fun setChart(chart: com.tune64.rhythm.chart.ChartData) {
        pendingChart = chart
        chartConfigured = false
    }

    override fun onSurfaceCreated(unused: GL10?, config: EGLConfig?) {
        // Don't start time automatically
    }

    fun startGame(startNs: Long) {
        startTimeNs = startNs
        isPlaying = true
        // We don't restart the engine here because we want to keep the chart loaded
        // But we might want to reset the engine's internal state if it was running
        GameNative.restartEngine()
    }

    override fun onSurfaceChanged(unused: GL10?, width: Int, height: Int) {
        surfaceWidth = width
        surfaceHeight = height
        val handle = GameNative.engineHandle
        if (handle == 0L) {
            GameNative.engineHandle = GameNative.nativeCreateEngine(width, height)
            chartConfigured = false
        } else {
            GameNative.nativeResize(handle, width, height)
        }
        configureHarnessIfNeeded()
    }

    override fun onDrawFrame(unused: GL10?) {
        val handle = GameNative.engineHandle
        if (handle == 0L) {
            chartConfigured = false
            if (surfaceWidth > 0 && surfaceHeight > 0) {
                GameNative.engineHandle = GameNative.nativeCreateEngine(surfaceWidth, surfaceHeight)
            }
            return
        }

        configureHarnessIfNeeded()

        val elapsedSeconds = if (isPlaying) {
            (System.nanoTime() - startTimeNs) / 1_000_000_000.0
        } else {
            0.0
        }

        GameNative.nativeUpdateAndRender(handle, elapsedSeconds)
        dispatchJudgements()

        if (isPlaying && GameNative.isFinished()) {
            isPlaying = false
            mainHandler.post {
                onSongFinished()
            }
        }
    }

    fun restartGame(startNs: Long) {
        startTimeNs = startNs
        isPlaying = true
        chartConfigured = false
        GameNative.restartEngine()
        configureHarnessIfNeeded()
        dispatchJudgements()
    }

    private fun configureHarnessIfNeeded() {
        if (chartConfigured) return
        val handle = GameNative.engineHandle
        if (handle == 0L) return

        val chart = pendingChart ?: SampleCharts.defaultChart(context)

        GameNative.setTravelTimeSeconds(SampleCharts.DEFAULT_TRAVEL_TIME)
        GameNative.setChart(chart)
        chartConfigured = true
    }

    private fun dispatchJudgements() {
        val events = GameNative.pollJudgements()
        if (events.isEmpty()) return
        mainHandler.post {
            judgementListener(events)
        }
    }
}

```

## FILE: tune64/android/app/src/main/java/com/tune64/rhythm/GameGLView.kt

```kotlin
package com.tune64.rhythm

import android.content.Context
import android.opengl.GLSurfaceView
import android.util.AttributeSet
import android.view.MotionEvent
import com.tune64.rhythm.judgement.JudgementResult

class GameGLView @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
) : GLSurfaceView(context, attrs) {

    var judgementListener: (List<JudgementResult>) -> Unit = {}
        set(value) {
            field = value
            renderer.judgementListener = value
        }

    var onSongFinished: () -> Unit = {}
        set(value) {
            field = value
            renderer.onSongFinished = value
        }

    private val renderer: GameRenderer = GameRenderer(context.applicationContext, judgementListener, onSongFinished)
    private var startTimeNs: Long = 0
    private var isPlaying = false

    init {
        setEGLContextClientVersion(2)
        preserveEGLContextOnPause = true
        setRenderer(renderer)
        renderMode = RENDERMODE_CONTINUOUSLY
    }

    fun setChart(chart: com.tune64.rhythm.chart.ChartData) {
        queueEvent {
            renderer.setChart(chart)
        }
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (!isPlaying) return true

        // Use current time in nanoseconds for consistency with game timing
        val eventTimeNs = System.nanoTime()
        val timeSeconds = (eventTimeNs - startTimeNs) / 1_000_000_000.0

        val action = event.actionMasked
        val actionIndex = event.actionIndex

        when (action) {
            MotionEvent.ACTION_DOWN,
            MotionEvent.ACTION_POINTER_DOWN -> {
                val id = event.getPointerId(actionIndex)
                val x = event.getX(actionIndex)
                val y = event.getY(actionIndex)
                queueEvent { GameNative.onInput(0, id, x, y, timeSeconds) }
            }
            MotionEvent.ACTION_MOVE -> {
                // ACTION_MOVE might contain updates for multiple pointers.
                // To avoid spamming the queue too much, we can just send them all.
                // Alternatively, we could batch them, but queueEvent is simple.
                val count = event.pointerCount
                for (i in 0 until count) {
                    val id = event.getPointerId(i)
                    val x = event.getX(i)
                    val y = event.getY(i)
                    // We need to capture the values for the lambda
                    queueEvent { GameNative.onInput(2, id, x, y, timeSeconds) }
                }
            }
            MotionEvent.ACTION_UP,
            MotionEvent.ACTION_POINTER_UP -> {
                val id = event.getPointerId(actionIndex)
                val x = event.getX(actionIndex)
                val y = event.getY(actionIndex)
                queueEvent { GameNative.onInput(1, id, x, y, timeSeconds) }
            }
        }
        return true
    }

    fun release() {
        queueEvent { GameNative.destroyEngine() }
    }

    fun startGame(startNs: Long) {
        startTimeNs = startNs
        isPlaying = true
        queueEvent { renderer.startGame(startNs) }
    }

    fun restartGame(startNs: Long) {
        startTimeNs = startNs
        isPlaying = true
        queueEvent { renderer.restartGame(startNs) }
    }

    override fun onDetachedFromWindow() {
        release()
        super.onDetachedFromWindow()
    }
}

```

## FILE: tune64/android/app/src/main/java/com/tune64/rhythm/GameNative.kt

```kotlin
package com.tune64.rhythm

import com.tune64.rhythm.chart.ChartData
import com.tune64.rhythm.chart.NoteType
import com.tune64.rhythm.chart.SwipeDirection
import com.tune64.rhythm.judgement.JudgementResult
import com.tune64.rhythm.judgement.JudgementType

object GameNative {

    init {
        System.loadLibrary("rhythmengine")
    }

    @Volatile
    var engineHandle: Long = 0L

    private external fun nativeDestroyEngine(handle: Long)
    private external fun nativeSetChart(
        handle: Long,
        times: DoubleArray,
        lanes: IntArray,
        types: IntArray,
        durations: DoubleArray,
        directions: IntArray,
        count: Int,
    )
    private external fun nativeSetOptions(handle: Long, travelTimeSeconds: Float)
    private external fun nativeRestart(handle: Long)
    private external fun nativePollEvents(handle: Long): IntArray?

    external fun nativeCreateEngine(width: Int, height: Int): Long
    external fun nativeResize(handle: Long, width: Int, height: Int)
    external fun nativeUpdateAndRender(handle: Long, audioTimeSeconds: Double)
    external fun nativeOnInput(handle: Long, action: Int, pointerId: Int, x: Float, y: Float, timeSeconds: Double)
    external fun nativeGetAverageAccuracy(handle: Long): Float
    external fun nativeIsFinished(handle: Long): Boolean

    fun onInput(action: Int, pointerId: Int, x: Float, y: Float, timeSeconds: Double) {
        val handle = engineHandle
        if (handle != 0L) {
            nativeOnInput(handle, action, pointerId, x, y, timeSeconds)
        }
    }

    fun destroyEngine() {
        val handle = engineHandle
        if (handle != 0L) {
            nativeDestroyEngine(handle)
            engineHandle = 0L
        }
    }

    fun setChart(chart: ChartData) {
        val handle = engineHandle
        if (handle == 0L) return

        val count = chart.notes.size
        val times = DoubleArray(count)
        val lanes = IntArray(count)
        val types = IntArray(count)
        val durations = DoubleArray(count)
        val directions = IntArray(count)

        for (i in chart.notes.indices) {
            val note = chart.notes[i]
            times[i] = note.timeSeconds
            lanes[i] = note.lane
            types[i] = when (note.type) {
                NoteType.TAP -> 0
                NoteType.HOLD -> 1
                NoteType.SWIPE -> 2
            }
            durations[i] = note.durationSeconds
            directions[i] = when (note.swipeDirection) {
                SwipeDirection.NONE -> 0
                SwipeDirection.UP -> 1
                SwipeDirection.DOWN -> 2
                SwipeDirection.LEFT -> 3
                SwipeDirection.RIGHT -> 4
            }
        }

        nativeSetChart(handle, times, lanes, types, durations, directions, count)
    }

    fun setTravelTimeSeconds(seconds: Float) {
        val handle = engineHandle
        if (handle == 0L) return
        nativeSetOptions(handle, seconds)
    }

    fun restartEngine() {
        val handle = engineHandle
        if (handle == 0L) return
        nativeRestart(handle)
    }

    fun pollJudgements(): List<JudgementResult> {
        val handle = engineHandle
        if (handle == 0L) return emptyList()
        val raw = nativePollEvents(handle) ?: return emptyList()
        if (raw.isEmpty()) return emptyList()
        val stride = 5
        val count = raw.size / stride
        val results = ArrayList<JudgementResult>(count)
        var index = 0
        while (index + stride - 1 < raw.size) {
            val type = when (raw[index]) {
                4 -> JudgementType.PERFECT
                3 -> JudgementType.GREAT
                2 -> JudgementType.GOOD
                1 -> JudgementType.OKAY
                else -> JudgementType.MISS
            }
            val lane = raw[index + 1]
            val deltaMs = raw[index + 2]
            val coveragePercent = raw[index + 3]

            val detectedDirection = when (raw[index + 4]) {
                1 -> SwipeDirection.UP
                2 -> SwipeDirection.DOWN
                3 -> SwipeDirection.LEFT
                4 -> SwipeDirection.RIGHT
                else -> SwipeDirection.NONE
            }

            results += JudgementResult(type, lane, deltaMs, coveragePercent, detectedDirection)
            index += stride
        }
        return results
    }

    fun getAverageAccuracy(): Float {
        val handle = engineHandle
        if (handle == 0L) return 0.0f
        return nativeGetAverageAccuracy(handle)
    }

    fun isFinished(): Boolean {
        val handle = engineHandle
        if (handle == 0L) return false
        return nativeIsFinished(handle)
    }
}

```

## FILE: tune64/android/app/src/main/java/com/tune64/rhythm/chart/ChartModels.kt

```kotlin
package com.tune64.rhythm.chart

enum class NoteType {
    TAP,
    HOLD,
    SWIPE,
}

enum class SwipeDirection {
    NONE,
    UP,
    DOWN,
    LEFT,
    RIGHT,
}

data class ChartNote(
    val timeSeconds: Double,
    val lane: Int,
    val type: NoteType = NoteType.TAP,
    val durationSeconds: Double = 0.0,
    val swipeDirection: SwipeDirection = SwipeDirection.NONE,
)

data class ChartData(
    val notes: List<ChartNote>,
)

```

## FILE: tune64/android/app/src/main/java/com/tune64/rhythm/chart/SampleCharts.kt

```kotlin
package com.tune64.rhythm.chart

import android.content.Context
import android.util.Log
import androidx.annotation.RawRes
// import com.tune64.rhythm.R
import org.json.JSONArray
import java.io.IOException
import java.util.Locale

object SampleCharts {
    const val DEFAULT_TRAVEL_TIME = 2.2f

    private const val TAG = "SampleCharts"
    @Volatile
    private var cachedDefault: ChartData? = null

    fun defaultChart(context: Context): ChartData {
        cachedDefault?.let { return it }
        return synchronized(this) {
            cachedDefault ?: run {
                val parsed = fallbackChart()
                cachedDefault = parsed
                parsed
            }
        }
    }

    fun loadChartFromJsonResource(context: Context, @RawRes resId: Int): ChartData {
        val jsonText = context.resources.openRawResource(resId).bufferedReader().use { it.readText() }
        return parseChartJson(jsonText)
    }

    private fun parseChartJson(json: String): ChartData {
        val array = JSONArray(json)
        val notes = mutableListOf<ChartNote>()
        for (i in 0 until array.length()) {
            val obj = array.getJSONObject(i)
            val timeSeconds = obj.optDouble("time", 0.0)
            val lane = obj.optInt("lane", 0).coerceIn(0, 2)
            val type = when (obj.optString("type", "tap").lowercase(Locale.US)) {
                "hold" -> NoteType.HOLD
                "swipe" -> NoteType.SWIPE
                else -> NoteType.TAP
            }
            val duration = obj.optDouble("duration", 0.0).coerceAtLeast(0.0)
            val direction = parseDirection(obj.optString("dir", null))
            notes += ChartNote(
                timeSeconds = timeSeconds,
                lane = lane,
                type = type,
                durationSeconds = if (type == NoteType.HOLD) duration else 0.0,
                swipeDirection = if (type == NoteType.SWIPE) direction else SwipeDirection.NONE,
            )
        }
        return ChartData(notes.sortedBy { it.timeSeconds })
    }

    private fun parseDirection(raw: String?): SwipeDirection {
        return when (raw?.lowercase(Locale.US)) {
            "up" -> SwipeDirection.UP
            "down" -> SwipeDirection.DOWN
            "left" -> SwipeDirection.LEFT
            "right" -> SwipeDirection.RIGHT
            else -> SwipeDirection.NONE
        }
    }

    // Retain a simple procedural fallback in case JSON loading fails at runtime.
    private fun fallbackChart(): ChartData {
        val notes = mutableListOf<ChartNote>()
        val basePattern = listOf(0, 1, 2, 1, 0, 2, 1, 2)
        var time = 1.0
        repeat(3) { section ->
            basePattern.forEachIndexed { index, lane ->
                val type = when {
                    (index + section) % 5 == 0 -> NoteType.SWIPE
                    (index + section) % 4 == 0 -> NoteType.HOLD
                    else -> NoteType.TAP
                }

                val duration = if (type == NoteType.HOLD) {
                    0.8 + 0.1 * ((index + section) % 3)
                } else {
                    0.0
                }

                val swipeDirection = when ((index + section) % 4) {
                    0 -> SwipeDirection.UP
                    1 -> SwipeDirection.DOWN
                    2 -> SwipeDirection.LEFT
                    else -> SwipeDirection.RIGHT
                }

                notes += ChartNote(
                    timeSeconds = time,
                    lane = lane,
                    type = type,
                    durationSeconds = duration,
                    swipeDirection = if (type == NoteType.SWIPE) swipeDirection else SwipeDirection.NONE,
                )
                time += 0.36
            }
            time += 0.25
        }
        return ChartData(notes)
    }
}

```

## FILE: tune64/android/app/src/main/java/com/tune64/rhythm/judgement/JudgementModels.kt

```kotlin
package com.tune64.rhythm.judgement

import com.tune64.rhythm.chart.SwipeDirection

enum class JudgementType {
    PERFECT,
    GREAT,
    GOOD,
    OKAY,
    MISS,
}

data class JudgementResult(
    val type: JudgementType,
    val lane: Int,
    val deltaMs: Int,
    val coveragePercent: Int,
    val detectedDirection: SwipeDirection = SwipeDirection.NONE,
)

```

## FILE: tune64/android/app/src/main/cpp/RhythmGameEngine.h

```cpp
#pragma once

#include <GLES2/gl2.h>
#include <array>
#include <vector>
#include <map>

enum class NoteType {
    Tap,
    Hold,
    Swipe,
};

enum class SwipeDirection {
    None,
    Up,
    Down,
    Left,
    Right
};

struct ChartNote {
    double timeSeconds = 0.0;
    int lane = 0;
    double durationSeconds = 0.0;
    NoteType type = NoteType::Tap;
    SwipeDirection swipeDirection = SwipeDirection::None;
};

struct ChartData {
    std::vector<ChartNote> notes;
};

struct GameOptions {
    float travelTimeSeconds = 2.2f;
};

struct NoteState {
    bool hit = false;
    bool missed = false;
    bool isHolding = false;
    double fadeStartSeconds = 0.0;
    double missTimeSeconds = 0.0;
    double holdStartSeconds = 0.0;
    double holdReleaseTargetSeconds = 0.0;
    float holdStartCoverage = 0.0f;
    int holdingPointerId = -1;
};

struct LaneVisualState {
    float hitTimer = 0.0f;
    float missTimer = 0.0f;
};

struct Color {
    float r = 1.0f;
    float g = 1.0f;
    float b = 1.0f;
    float a = 1.0f;
};

struct Vertex {
    float x;
    float y;
    float r;
    float g;
    float b;
    float a;
};

enum class JudgementType {
    Perfect,
    Great,
    Good,
    Okay,
    Miss
};

struct JudgementEvent {
    JudgementType type;
    int lane;
    double noteTimeSeconds;
    double inputTimeSeconds;
    double deltaSeconds;
    float coverage;
    SwipeDirection detectedDirection = SwipeDirection::None;
};

struct TouchState {
    float startX;
    float startY;
    double startTime;
    bool processed; // If true, this touch has already triggered a hit (e.g. Tap)
    int lane = -1;
    int holdNoteIndex = -1;
    bool holdActive = false;
};

class RhythmGameEngine {
public:
    RhythmGameEngine(int width, int height);
    ~RhythmGameEngine();

    void resize(int width, int height);

    void setChart(const ChartData& chart);
    void setOptions(const GameOptions& options);

    void start();
    void stop();

    void update(double audioTimeSeconds);
    void render();

    // Replaces onTouch with more detailed input handling
    // action: 0=DOWN, 1=UP, 2=MOVE (matching Android constants roughly, or custom)
    void onInput(int action, int pointerId, float x, float y, double timeSeconds);

    int pollEvents(JudgementEvent* out, int maxEvents);
    float getAverageAccuracy() const;
    bool isFinished() const;

private:
    void initializeChart();
    void initializeGlResources();
    void releaseGlResources();
    void buildBackground();
    void updateLaneMetrics();
    void drawBackground() const;
    void drawLanes();
    void drawLanePads();
    void drawHitLine();
    void drawHitCircles();
    void drawNotes();
    void drawVertices(const std::vector<Vertex>& vertices, GLenum mode) const;
    void rebuildLaneLookups();
    void advanceLaneCursor(int lane);

    // Input helpers
    int handleTap(int lane, double timeSeconds, float x, float y, int pointerId);
    void handleSwipe(int lane, double timeSeconds, float startX, float startY, float endX, float endY);
    void handleHoldRelease(int noteIndex, int pointerId, double timeSeconds);
    int pickLaneFromX(float normalizedX) const;
    float timeToY(double noteTime) const;
    float overlapRatio(float distance) const;
    void highlightLane(int lane, bool hit);
    void processMisses();
    void enqueueJudgement(JudgementType type, int lane, double noteTime, double inputTime, double delta, float coverage, SwipeDirection detectedDirection = SwipeDirection::None);

    static void addGradientQuad(std::vector<Vertex>& buffer, float left, float top, float right, float bottom, const Color& topColor, const Color& bottomColor);
    static void addSolidQuad(std::vector<Vertex>& buffer, float left, float top, float right, float bottom, const Color& color);
    static void addCircle(std::vector<Vertex>& buffer, float centerX, float centerY, float radius, const Color& color, int segments = 32);
    static void addArrow(std::vector<Vertex>& buffer, float centerX, float centerY, float size, SwipeDirection dir, const Color& color);

    int width_ = 0;
    int height_ = 0;
    bool running_ = false;
    ChartData chart_;
    GameOptions options_;

    // State
    double currentAudioTimeSeconds_ = 0.0;
    double lastUpdateSeconds_ = 0.0;
    bool hasUpdatedOnce_ = false;
    int score_ = 0;
    int combo_ = 0;
    int maxCombo_ = 0;
    float totalAccuracy_ = 0.0f;
    int noteCount_ = 0;

    std::vector<NoteState> noteStates_;
    std::array<LaneVisualState, 3> laneVisuals_;
    std::vector<JudgementEvent> pendingEvents_;
    std::array<std::vector<size_t>, 3> laneNoteIndices_;
    std::array<size_t, 3> laneNextCursor_;
    std::map<int, TouchState> activeTouches_;
    std::array<int, 3> laneTouchCounts_{};

    // Graphics
    GLuint program_ = 0;
    GLuint vertexBuffer_ = 0;
    GLint positionHandle_ = -1;
    GLint colorHandle_ = -1;
    GLint aspectRatioHandle_ = -1;

    std::vector<Vertex> backgroundVertices_;
    std::vector<Vertex> tempVertices_;

    // Layout metrics
    float laneWidth_ = 0.0f;
    float circleRadius_ = 0.0f;
    float hitCircleCenterY_ = 0.0f;
    std::vector<std::pair<float, float>> laneBounds_;
    std::vector<float> laneCenters_;

    // Constants/Settings
    const float laneAreaWidth_ = 1.8f; // Total width of lanes in normalized coords (unscaled)
    const float laneSpacing_ = 0.02f;
    const float hitLineY_ = -0.6f;
    const float spawnY_ = 1.2f;
    const float lanePadHeight_ = 0.3f;
    const Color backgroundTop_{0.1f, 0.1f, 0.2f, 1.0f};
    const Color backgroundBottom_{0.05f, 0.05f, 0.1f, 1.0f};
    const Color laneBaseColor_{0.2f, 0.2f, 0.2f, 0.5f};
    const Color laneHighlightColor_{0.4f, 0.4f, 0.8f, 0.8f};
    const Color laneMissColor_{0.8f, 0.2f, 0.2f, 0.8f};
    const Color laneHoldColor_{0.6f, 0.6f, 1.0f, 0.9f};
    const Color hitLineColor_{1.0f, 1.0f, 1.0f, 0.8f};
    const Color noteBodyColor_{0.4f, 0.8f, 1.0f, 1.0f};
    const Color noteOutlineColor_{1.0f, 1.0f, 1.0f, 1.0f};
    const Color hitCircleBase_{1.0f, 1.0f, 1.0f, 0.2f};
    const Color hitCircleHighlight_{1.0f, 1.0f, 1.0f, 0.6f};

    // Judgement Windows (seconds)
    const double missWindow_ = 0.200;

    // Coverage Thresholds (overlap ratio 0.0 to 1.0)
    const float minimumTapCoverage_ = 0.2f;
    const float okayCoverageMin_ = 0.3f;
    const float goodCoverageMin_ = 0.5f;
    const float greatCoverageMin_ = 0.7f;
    const float perfectCoverageMin_ = 0.85f;

    // Swipe constants
    const float minSwipeDistance_ = 0.05f; // Normalized coordinates

    float travelTimeSeconds_ = 2.2f;
};

```

## FILE: tune64/android/app/src/main/cpp/RhythmGameEngine.cpp

```cpp
#include "RhythmGameEngine.h"

#include <android/log.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <string>
#include <utility>

namespace {
constexpr const char* kTag = "RhythmGameEngine";
constexpr int kLaneCount = 3;
constexpr float kHighlightDuration = 0.35f;
constexpr float kMissFlashDuration = 0.4f;
constexpr float kNoteFadeDuration = 0.3f;
constexpr float kPi = 3.1415926535f;
constexpr float kMinSelectionCoverage = 0.05f;

Color mixColor(const Color& from, const Color& to, float t) {
    const float clamped = std::max(0.0f, std::min(1.0f, t));
    Color result{};
    result.r = from.r + (to.r - from.r) * clamped;
    result.g = from.g + (to.g - from.g) * clamped;
    result.b = from.b + (to.b - from.b) * clamped;
    result.a = from.a + (to.a - from.a) * clamped;
    return result;
}

GLuint compileShader(GLenum type, const char* source) {
    GLuint shader = glCreateShader(type);
    glShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    GLint compiled = 0;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &compiled);
    if (compiled == GL_FALSE) {
        GLint infoLen = 0;
        glGetShaderiv(shader, GL_INFO_LOG_LENGTH, &infoLen);
        std::string info(infoLen, '\0');
        if (infoLen > 1) {
            glGetShaderInfoLog(shader, infoLen, nullptr, info.data());
        }
        __android_log_print(ANDROID_LOG_ERROR, kTag, "Shader compile error: %s", info.c_str());
        glDeleteShader(shader);
        return 0;
    }
    return shader;
}

GLuint buildProgram(const char* vertexSrc, const char* fragmentSrc) {
    GLuint vertexShader = compileShader(GL_VERTEX_SHADER, vertexSrc);
    GLuint fragmentShader = compileShader(GL_FRAGMENT_SHADER, fragmentSrc);
    if (vertexShader == 0 || fragmentShader == 0) {
        glDeleteShader(vertexShader);
        glDeleteShader(fragmentShader);
        return 0;
    }

    GLuint program = glCreateProgram();
    glAttachShader(program, vertexShader);
    glAttachShader(program, fragmentShader);
    glLinkProgram(program);

    GLint linked = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &linked);
    if (linked == GL_FALSE) {
        GLint infoLen = 0;
        glGetProgramiv(program, GL_INFO_LOG_LENGTH, &infoLen);
        std::string info(infoLen, '\0');
        if (infoLen > 1) {
            glGetProgramInfoLog(program, infoLen, nullptr, info.data());
        }
        __android_log_print(ANDROID_LOG_ERROR, kTag, "Program link error: %s", info.c_str());
        glDeleteProgram(program);
        program = 0;
    }

    glDeleteShader(vertexShader);
    glDeleteShader(fragmentShader);
    return program;
}
}  // namespace

RhythmGameEngine::RhythmGameEngine(int width, int height) : width_(width), height_(height) {
    initializeChart();
    noteStates_ = std::vector<NoteState>(chart_.notes.size());
    pendingEvents_.clear();
    initializeGlResources();
    buildBackground();
    updateLaneMetrics();
}

RhythmGameEngine::~RhythmGameEngine() {
    releaseGlResources();
}

void RhythmGameEngine::initializeChart() {
    chart_.notes.clear();
    // Basic chart for testing if none provided
    double time = 1.0;
    const double beat = 0.4;
    for (int i = 0; i < 48; ++i) {
        ChartNote note{};
        note.timeSeconds = time;
        note.lane = i % kLaneCount;
        note.type = (i % 7 == 0) ? NoteType::Hold : NoteType::Tap;
        // Add some random swipe notes
        if (i % 5 == 0 && note.type == NoteType::Tap) {
            note.type = NoteType::Swipe;
            int dir = (i / 5) % 4;
            if (dir == 0) note.swipeDirection = SwipeDirection::Up;
            else if (dir == 1) note.swipeDirection = SwipeDirection::Down;
            else if (dir == 2) note.swipeDirection = SwipeDirection::Left;
            else note.swipeDirection = SwipeDirection::Right;
        }

        if (note.type == NoteType::Hold) {
            note.durationSeconds = 0.8 + 0.15 * (i % 3);
        }
        chart_.notes.push_back(note);
        time += beat;
    }
}

void RhythmGameEngine::initializeGlResources() {
    const char* vertexShader = R"(
        attribute vec2 aPosition;
        attribute vec4 aColor;
        uniform float uAspectRatio;
        varying vec4 vColor;
        void main() {
            vec2 pos = aPosition;
            pos.x /= uAspectRatio;
            gl_Position = vec4(pos, 0.0, 1.0);
            vColor = aColor;
        }
    )";

    const char* fragmentShader = R"(
        precision mediump float;
        varying vec4 vColor;
        void main() {
            gl_FragColor = vColor;
        }
    )";

    program_ = buildProgram(vertexShader, fragmentShader);
    if (program_ == 0) {
        __android_log_print(ANDROID_LOG_ERROR, kTag, "Failed to build shader program");
        return;
    }

    positionHandle_ = glGetAttribLocation(program_, "aPosition");
    colorHandle_ = glGetAttribLocation(program_, "aColor");
    aspectRatioHandle_ = glGetUniformLocation(program_, "uAspectRatio");

    glGenBuffers(1, &vertexBuffer_);
}

void RhythmGameEngine::releaseGlResources() {
    if (vertexBuffer_ != 0) {
        glDeleteBuffers(1, &vertexBuffer_);
        vertexBuffer_ = 0;
    }
    if (program_ != 0) {
        glDeleteProgram(program_);
        program_ = 0;
    }
}

void RhythmGameEngine::buildBackground() {
    backgroundVertices_.clear();
    addGradientQuad(backgroundVertices_, -1.0f, 1.0f, 1.0f, -1.0f, backgroundTop_, backgroundBottom_);
}

void RhythmGameEngine::resize(int width, int height) {
    width_ = width;
    height_ = height;
    updateLaneMetrics();
}

void RhythmGameEngine::setChart(const ChartData& chart) {
    chart_ = chart;
    for (auto& note : chart_.notes) {
        note.lane = std::max(0, std::min(kLaneCount - 1, note.lane));
        if (note.type == NoteType::Hold && note.durationSeconds <= 0.01) {
            note.type = NoteType::Tap;
            note.durationSeconds = 0.0;
        }
    }
    std::sort(chart_.notes.begin(), chart_.notes.end(),
              [](const ChartNote& a, const ChartNote& b) { return a.timeSeconds < b.timeSeconds; });
    noteStates_ = std::vector<NoteState>(chart_.notes.size());
    rebuildLaneLookups();
    pendingEvents_.clear();
}

void RhythmGameEngine::setOptions(const GameOptions& options) {
    options_ = options;
    travelTimeSeconds_ = std::max(0.5f, options.travelTimeSeconds);
}

void RhythmGameEngine::start() {
    running_ = true;
    currentAudioTimeSeconds_ = 0.0;
    lastUpdateSeconds_ = 0.0;
    hasUpdatedOnce_ = false;
    score_ = 0;
    combo_ = 0;
    maxCombo_ = 0;
    totalAccuracy_ = 0.0f;
    noteCount_ = 0;
    for (auto& state : noteStates_) {
        state = {};
    }
    for (auto& lane : laneVisuals_) {
        lane = {};
    }
    for (auto& cursor : laneNextCursor_) {
        cursor = 0;
    }
    for (auto& count : laneTouchCounts_) {
        count = 0;
    }
    pendingEvents_.clear();
    activeTouches_.clear();
}

void RhythmGameEngine::stop() {
    running_ = false;
}

void RhythmGameEngine::update(double audioTimeSeconds) {
    if (!running_) {
        return;
    }
    const double deltaSeconds = hasUpdatedOnce_ ? (audioTimeSeconds - lastUpdateSeconds_) : 0.0;
    hasUpdatedOnce_ = true;
    lastUpdateSeconds_ = audioTimeSeconds;
    currentAudioTimeSeconds_ = audioTimeSeconds;

    const float dt = static_cast<float>(std::max(0.0, deltaSeconds));
    for (auto& lane : laneVisuals_) {
        lane.hitTimer = std::max(0.0f, lane.hitTimer - dt);
        lane.missTimer = std::max(0.0f, lane.missTimer - dt);
    }

    processMisses();
}

void RhythmGameEngine::render() {
    if (program_ == 0) {
        return;
    }

    glViewport(0, 0, width_, height_);
    glClearColor(backgroundBottom_.r, backgroundBottom_.g, backgroundBottom_.b, backgroundBottom_.a);
    glClear(GL_COLOR_BUFFER_BIT);

    glUseProgram(program_);
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    if (aspectRatioHandle_ >= 0) {
        glUniform1f(aspectRatioHandle_, aspectRatio);
    }
    drawBackground();
    drawLanes();
    drawHitCircles();
    drawNotes();
}

void RhythmGameEngine::drawBackground() const {
    drawVertices(backgroundVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawLanes() {
    tempVertices_.clear();
    const float top = 1.0f;
    // Extend lanes down to include hit circles with padding
    const float bottom = hitCircleCenterY_ - circleRadius_ - 0.1f;

    for (int i = 0; i < kLaneCount; ++i) {
        const auto bounds = laneBounds_[i];
        Color color = laneBaseColor_;
        if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            color = mixColor(color, laneMissColor_, t);
        }
        if (laneVisuals_[i].hitTimer > 0.0f) {
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            color = mixColor(color, laneHighlightColor_, t);
        }
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.4f + 0.2f * laneTouchCounts_[i]);
            color = mixColor(color, laneHoldColor_, holdIntensity);
        }
        addSolidQuad(tempVertices_, bounds.first, top, bounds.second, bottom, color);
    }
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawLanePads() {
    tempVertices_.clear();
    const float padTop = hitLineY_ - 0.02f;
    const float padBottom = std::max(-1.0f, padTop - lanePadHeight_);
    for (int i = 0; i < kLaneCount; ++i) {
        auto bounds = laneBounds_[i];
        Color color = mixColor(laneBaseColor_, laneHighlightColor_, 0.25f);
        if (laneVisuals_[i].hitTimer > 0.0f) {
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            color = mixColor(color, laneHighlightColor_, t);
        } else if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            color = mixColor(color, laneMissColor_, t);
        }
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.5f + 0.15f * laneTouchCounts_[i]);
            color = mixColor(color, laneHoldColor_, holdIntensity);
        }
        addSolidQuad(tempVertices_, bounds.first, padTop, bounds.second, padBottom, color);
    }
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawHitLine() {
    tempVertices_.clear();
    const float lineThickness = 0.01f;
    const float top = hitLineY_;
    const float bottom = hitLineY_ - lineThickness;
    // Use scaled lane width to match the actual lane area
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    const float scaledLaneWidth = laneAreaWidth_ * aspectRatio;
    addSolidQuad(tempVertices_, -scaledLaneWidth * 0.55f, top, scaledLaneWidth * 0.55f, bottom, hitLineColor_);
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawNotes() {
    tempVertices_.clear();
    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        const auto& note = chart_.notes[i];
        const auto& state = noteStates_[i];

        const bool isHold = (note.type == NoteType::Hold);
        const float centerY = timeToY(note.timeSeconds);
        float tailY = centerY;
        if (isHold) {
            tailY = timeToY(note.timeSeconds + note.durationSeconds);
        }

        const float maxY = std::max(centerY, tailY);
        const float minY = std::min(centerY, tailY);
        const float viewTop = spawnY_ + 0.2f;
        const float viewBottom = hitCircleCenterY_ - 1.2f;
        if (maxY < viewBottom || minY > viewTop) {
            continue;
        }

        float alpha = 1.0f;
        Color fillColor = noteBodyColor_;

        if (note.type == NoteType::Swipe) {
            fillColor = {0.8f, 0.4f, 1.0f, 1.0f}; // Purple for swipes
        } else if (isHold) {
            fillColor = {1.0f, 0.8f, 0.4f, 1.0f}; // Orange for holds
        }

        if (state.hit) {
            const float elapsed = static_cast<float>(currentAudioTimeSeconds_ - state.fadeStartSeconds);
            if (elapsed > kNoteFadeDuration) {
                continue;
            }
            const float t = 1.0f - (elapsed / kNoteFadeDuration);
            alpha = std::max(0.0f, t);
            fillColor = mixColor(fillColor, laneHighlightColor_, 0.7f);
        } else if (state.missed) {
            const float elapsed = static_cast<float>(currentAudioTimeSeconds_ - state.missTimeSeconds);
            if (elapsed > kNoteFadeDuration) {
                continue;
            }
            const float t = 1.0f - (elapsed / kNoteFadeDuration);
            alpha = std::max(0.0f, t);
            fillColor = mixColor(fillColor, laneMissColor_, 0.8f);
        }

        if (isHold && state.isHolding && !state.hit && !state.missed) {
            fillColor = mixColor(fillColor, laneHighlightColor_, 0.3f);
        }

        fillColor.a *= alpha;
        Color outlineColor = noteOutlineColor_;
        outlineColor.a *= alpha;

        const float centerX = laneCenters_[note.lane];
        const float outlineRadius = circleRadius_ * 1.1f;

        if (isHold) {
            const float left = centerX - laneWidth_ * 0.35f;
            const float right = centerX + laneWidth_ * 0.35f;
            addSolidQuad(tempVertices_, left, maxY, right, minY, fillColor);
            addCircle(tempVertices_, centerX, tailY, circleRadius_ * 0.8f, fillColor);
        }

        addCircle(tempVertices_, centerX, centerY, outlineRadius, outlineColor);
        addCircle(tempVertices_, centerX, centerY, circleRadius_, fillColor);

        // Draw Arrow for Swipe Notes
        if (note.type == NoteType::Swipe && !state.hit) {
            addArrow(tempVertices_, centerX, centerY, circleRadius_ * 0.7f, note.swipeDirection, outlineColor);
        }
    }

    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::drawHitCircles() {
    tempVertices_.clear();
    for (int i = 0; i < kLaneCount; ++i) {
        const float centerX = laneCenters_[i];
        Color base = hitCircleBase_;
        if (laneVisuals_[i].hitTimer > 0.0f) {
            const float t = laneVisuals_[i].hitTimer / kHighlightDuration;
            base = mixColor(base, hitCircleHighlight_, t);
        } else if (laneVisuals_[i].missTimer > 0.0f) {
            const float t = laneVisuals_[i].missTimer / kMissFlashDuration;
            base = mixColor(base, laneMissColor_, t);
        }
        if (laneTouchCounts_[i] > 0) {
            const float holdIntensity = std::min(1.0f, 0.6f + 0.2f * laneTouchCounts_[i]);
            base = mixColor(base, laneHoldColor_, holdIntensity);
        }
        addCircle(tempVertices_, centerX, hitCircleCenterY_, circleRadius_ * 1.15f, noteOutlineColor_);
        addCircle(tempVertices_, centerX, hitCircleCenterY_, circleRadius_, base);
    }
    drawVertices(tempVertices_, GL_TRIANGLES);
}

void RhythmGameEngine::addGradientQuad(std::vector<Vertex>& buffer,
                                       float left,
                                       float top,
                                       float right,
                                       float bottom,
                                       const Color& topColor,
                                       const Color& bottomColor) {
    const Vertex v1{left, top, topColor.r, topColor.g, topColor.b, topColor.a};
    const Vertex v2{left, bottom, bottomColor.r, bottomColor.g, bottomColor.b, bottomColor.a};
    const Vertex v3{right, bottom, bottomColor.r, bottomColor.g, bottomColor.b, bottomColor.a};
    const Vertex v4{right, top, topColor.r, topColor.g, topColor.b, topColor.a};

    buffer.insert(buffer.end(), {v1, v2, v3, v1, v3, v4});
}

void RhythmGameEngine::addSolidQuad(std::vector<Vertex>& buffer,
                                    float left,
                                    float top,
                                    float right,
                                    float bottom,
                                    const Color& color) {
    addGradientQuad(buffer, left, top, right, bottom, color, color);
}

void RhythmGameEngine::addCircle(std::vector<Vertex>& buffer,
                                 float centerX,
                                 float centerY,
                                 float radius,
                                 const Color& color,
                                 int segments) {
    if (radius <= 0.0f) {
        return;
    }
    segments = std::max(segments, 12);
    const float step = (2.0f * kPi) / static_cast<float>(segments);
    const Vertex center{centerX, centerY, color.r, color.g, color.b, color.a};
    for (int i = 0; i < segments; ++i) {
        const float angle0 = step * static_cast<float>(i);
        const float angle1 = step * static_cast<float>(i + 1);
        const Vertex v0{centerX + radius * std::cos(angle0), centerY + radius * std::sin(angle0),
                        color.r, color.g, color.b, color.a};
        const Vertex v1{centerX + radius * std::cos(angle1), centerY + radius * std::sin(angle1),
                        color.r, color.g, color.b, color.a};
        buffer.push_back(center);
        buffer.push_back(v0);
        buffer.push_back(v1);
    }
}

void RhythmGameEngine::addArrow(std::vector<Vertex>& buffer, float centerX, float centerY, float size, SwipeDirection dir, const Color& color) {
    float angle = 0.0f;
    switch (dir) {
        case SwipeDirection::Up: angle = 0.0f; break;
        case SwipeDirection::Down: angle = kPi; break;
        case SwipeDirection::Left: angle = -kPi * 0.5f; break; // -90 degrees points Left (-X)
        case SwipeDirection::Right: angle = kPi * 0.5f; break; // 90 degrees points Right (+X)
        default: return;
    }

    // Simple triangle arrow
    const float cosA = std::cos(angle);
    const float sinA = std::sin(angle);
    const float cosA90 = std::cos(angle + kPi * 0.5f);
    const float sinA90 = std::sin(angle + kPi * 0.5f);

    // Tip
    const float x1 = centerX + size * sinA;
    const float y1 = centerY + size * cosA;
    // Base left
    const float x2 = centerX - size * 0.5f * sinA + size * 0.5f * sinA90;
    const float y2 = centerY - size * 0.5f * cosA + size * 0.5f * cosA90;
    // Base right
    const float x3 = centerX - size * 0.5f * sinA - size * 0.5f * sinA90;
    const float y3 = centerY - size * 0.5f * cosA - size * 0.5f * cosA90;

    const Vertex v1{x1, y1, color.r, color.g, color.b, color.a};
    const Vertex v2{x2, y2, color.r, color.g, color.b, color.a};
    const Vertex v3{x3, y3, color.r, color.g, color.b, color.a};

    buffer.push_back(v1);
    buffer.push_back(v2);
    buffer.push_back(v3);
}

void RhythmGameEngine::highlightLane(int lane, bool hit) {
    if (lane < 0 || lane >= kLaneCount) {
        return;
    }
    if (hit) {
        laneVisuals_[lane].hitTimer = kHighlightDuration;
    } else {
        laneVisuals_[lane].missTimer = kMissFlashDuration;
    }
}

void RhythmGameEngine::processMisses() {
    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        auto& state = noteStates_[i];
        if (state.hit || state.missed) {
            continue;
        }
        const auto& note = chart_.notes[i];
        if (note.type == NoteType::Hold) {
            if (!state.isHolding) {
                if (currentAudioTimeSeconds_ - note.timeSeconds > missWindow_) {
                    state.missed = true;
                    state.missTimeSeconds = currentAudioTimeSeconds_;
                    combo_ = 0;
                    highlightLane(note.lane, false);
                    totalAccuracy_ += 0.0f;
                    noteCount_++;
                    enqueueJudgement(JudgementType::Miss, note.lane, note.timeSeconds, currentAudioTimeSeconds_,
                                     currentAudioTimeSeconds_ - note.timeSeconds, 0.0f);
                    advanceLaneCursor(note.lane);
                }
            } else {
                const double releaseTarget = (state.holdReleaseTargetSeconds > 0.0)
                                                  ? state.holdReleaseTargetSeconds
                                                  : (note.timeSeconds + note.durationSeconds);
                const int pointerId = state.holdingPointerId;
                const bool pointerActive = (pointerId >= 0) && (activeTouches_.find(pointerId) != activeTouches_.end());
                if (pointerActive && currentAudioTimeSeconds_ >= releaseTarget) {
                    handleHoldRelease(static_cast<int>(i), pointerId, currentAudioTimeSeconds_);
                    auto touchIt = activeTouches_.find(pointerId);
                    if (touchIt != activeTouches_.end()) {
                        touchIt->second.holdActive = false;
                        touchIt->second.holdNoteIndex = -1;
                        touchIt->second.processed = false;
                    }
                } else if (currentAudioTimeSeconds_ - releaseTarget > missWindow_) {
                    state.isHolding = false;
                    state.holdingPointerId = -1;
                    state.missed = true;
                    state.missTimeSeconds = currentAudioTimeSeconds_;
                    combo_ = 0;
                    highlightLane(note.lane, false);
                    totalAccuracy_ += 0.0f;
                    noteCount_++;
                    enqueueJudgement(JudgementType::Miss, note.lane, releaseTarget, currentAudioTimeSeconds_,
                                     currentAudioTimeSeconds_ - releaseTarget, 0.0f);
                    advanceLaneCursor(note.lane);

                    if (pointerId >= 0) {
                        auto touchIt = activeTouches_.find(pointerId);
                        if (touchIt != activeTouches_.end()) {
                            touchIt->second.holdActive = false;
                            touchIt->second.holdNoteIndex = -1;
                            touchIt->second.processed = false;
                        }
                    }
                }
            }
            continue;
        }

        if (currentAudioTimeSeconds_ - note.timeSeconds > missWindow_) {
            state.missed = true;
            state.missTimeSeconds = currentAudioTimeSeconds_;
            combo_ = 0;
            highlightLane(note.lane, false);
            // Track missed notes with 0% accuracy
            totalAccuracy_ += 0.0f;
            noteCount_++;
            enqueueJudgement(JudgementType::Miss, note.lane, note.timeSeconds, currentAudioTimeSeconds_,
                             currentAudioTimeSeconds_ - note.timeSeconds, 0.0f);
            advanceLaneCursor(note.lane);
        }
    }
}

float RhythmGameEngine::timeToY(double noteTime) const {
    const double relative = noteTime - currentAudioTimeSeconds_;
    const float travelDistance = spawnY_ - hitCircleCenterY_;
    return hitCircleCenterY_ + static_cast<float>((relative / travelTimeSeconds_) * travelDistance);
}

int RhythmGameEngine::pickLaneFromX(float normalizedX) const {
    for (int i = 0; i < static_cast<int>(laneBounds_.size()); ++i) {
        if (normalizedX >= laneBounds_[i].first && normalizedX <= laneBounds_[i].second) {
            return i;
        }
    }
    return -1;
}

float RhythmGameEngine::overlapRatio(float distance) const {
    const float radius = circleRadius_;
    if (radius <= 0.0f) {
        return 0.0f;
    }
    const float r = radius;
    const float clamped = std::max(0.0f, std::min(distance, r * 2.0f));
    if (clamped <= 0.0f) {
        return 1.0f;
    }
    if (clamped >= r * 2.0f) {
        return 0.0f;
    }
    const float term1 = 2.0f * r * r * std::acos(clamped / (2.0f * r));
    const float term2 = 0.5f * clamped * std::sqrt(std::max(0.0f, 4.0f * r * r - clamped * clamped));
    const float overlapArea = term1 - term2;
    const float circleArea = kPi * r * r;
    return overlapArea / circleArea;
}

void RhythmGameEngine::drawVertices(const std::vector<Vertex>& vertices, GLenum mode) const {
    if (vertices.empty() || program_ == 0 || vertexBuffer_ == 0) {
        return;
    }

    glBindBuffer(GL_ARRAY_BUFFER, vertexBuffer_);
    glBufferData(GL_ARRAY_BUFFER, vertices.size() * sizeof(Vertex), vertices.data(), GL_DYNAMIC_DRAW);
    glEnableVertexAttribArray(positionHandle_);
    glVertexAttribPointer(positionHandle_, 2, GL_FLOAT, GL_FALSE, sizeof(Vertex), reinterpret_cast<void*>(0));
    glEnableVertexAttribArray(colorHandle_);
    glVertexAttribPointer(colorHandle_, 4, GL_FLOAT, GL_FALSE, sizeof(Vertex), reinterpret_cast<void*>(sizeof(float) * 2));
    glDrawArrays(mode, 0, static_cast<GLsizei>(vertices.size()));
    glDisableVertexAttribArray(positionHandle_);
    glDisableVertexAttribArray(colorHandle_);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
}

float RhythmGameEngine::getAverageAccuracy() const {
    if (noteCount_ == 0) {
        return 0.0f;
    }
    return (totalAccuracy_ / static_cast<float>(noteCount_)) * 100.0f;
}

bool RhythmGameEngine::isFinished() const {
    if (chart_.notes.empty()) {
        return false; // Or true if empty chart means finished immediately
    }
    // Get the last note's time (assuming sorted)
    const double lastNoteTime = chart_.notes.back().timeSeconds;
    // Add some buffer (e.g. 2 seconds) after the last note
    return currentAudioTimeSeconds_ > (lastNoteTime + 2.0);
}

void RhythmGameEngine::updateLaneMetrics() {
    laneBounds_.clear();
    laneCenters_.clear();
    // Scale lane area width by aspect ratio to account for shader transformation
    // The shader divides X by aspectRatio, so we need to scale down for portrait screens
    const float aspectRatio = (height_ > 0) ? (static_cast<float>(width_) / static_cast<float>(height_)) : 1.0f;
    const float scaledLaneWidth = laneAreaWidth_ * aspectRatio;
    const float totalWidth = scaledLaneWidth;
    laneWidth_ = (totalWidth - laneSpacing_ * (kLaneCount - 1)) / kLaneCount;
    const float start = -totalWidth * 0.5f;
    for (int i = 0; i < kLaneCount; ++i) {
        const float left = start + i * (laneWidth_ + laneSpacing_);
        const float right = left + laneWidth_;
        laneBounds_.push_back({left, right});
        laneCenters_.push_back((left + right) * 0.5f);
    }
    circleRadius_ = laneWidth_ * 0.35f;
    // Position hit circles at the hit line, centered on the lanes
    hitCircleCenterY_ = hitLineY_;
}

void RhythmGameEngine::onInput(int action, int pointerId, float x, float y, double timeSeconds) {
    if (!running_ || width_ <= 0 || height_ <= 0) {
        return;
    }

    // Normalize X coordinate and account for aspect ratio transformation in shader
    // The shader divides X by aspectRatio, so we need to multiply by aspectRatio here
    const float aspectRatio = static_cast<float>(width_) / static_cast<float>(height_);
    const float normalizedX = ((x / static_cast<float>(width_)) * 2.0f - 1.0f) * aspectRatio;
    // Normalize Y: 0 (top) to height (bottom) -> 1.0 to -1.0
    const float normalizedY = 1.0f - (y / static_cast<float>(height_)) * 2.0f;

    if (action == 0) { // ACTION_DOWN
        TouchState touch{normalizedX, normalizedY, timeSeconds, false};
        touch.lane = pickLaneFromX(normalizedX);
        if (touch.lane < 0) {
            combo_ = 0;
        } else {
            laneTouchCounts_[touch.lane] += 1;
            const int holdIndex = handleTap(touch.lane, timeSeconds, normalizedX, normalizedY, pointerId);
            if (holdIndex >= 0) {
                touch.holdNoteIndex = holdIndex;
                touch.holdActive = true;
                touch.processed = true;
            }
        }
        activeTouches_[pointerId] = touch;
    } else if (action == 1) { // ACTION_UP
        auto it = activeTouches_.find(pointerId);
        if (it != activeTouches_.end()) {
            if (it->second.holdActive && it->second.holdNoteIndex >= 0) {
                handleHoldRelease(it->second.holdNoteIndex, pointerId, timeSeconds);
            }
            if (it->second.lane >= 0) {
                laneTouchCounts_[it->second.lane] = std::max(0, laneTouchCounts_[it->second.lane] - 1);
            }
            activeTouches_.erase(it);
        }
    } else if (action == 2) { // ACTION_MOVE
        auto it = activeTouches_.find(pointerId);
        if (it != activeTouches_.end()) {
            TouchState& state = it->second;
            if (!state.processed) {
                const float dx = normalizedX - state.startX;
                const float dy = normalizedY - state.startY;
                const float dist = std::sqrt(dx * dx + dy * dy);
                if (dist > minSwipeDistance_) {
                    const int lane = (state.lane >= 0) ? state.lane : pickLaneFromX(state.startX);
                    if (lane >= 0) {
                        handleSwipe(lane, timeSeconds, state.startX, state.startY, normalizedX, normalizedY);
                    }
                    state.processed = true;
                }
            }
        }
    }
}

int RhythmGameEngine::handleTap(int lane, double timeSeconds, float x, float y, int pointerId) {
    size_t bestIndex = chart_.notes.size();
    float bestCoverage = 0.0f;
    float bestDistance = 10.0f;
    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        const auto& note = chart_.notes[i];
        auto& state = noteStates_[i];
        // Only check for Tap or Hold notes on touch down
        if (note.lane != lane || state.hit || state.missed || state.isHolding || note.type == NoteType::Swipe) {
            continue;
        }
        const float centerY = timeToY(note.timeSeconds);
        const float distance = std::fabs(centerY - hitCircleCenterY_);
        const float coverage = overlapRatio(distance);
        if (coverage < kMinSelectionCoverage) {
            continue;
        }
        if (coverage > bestCoverage || (std::abs(coverage - bestCoverage) < 1e-3f && distance < bestDistance)) {
            bestCoverage = coverage;
            bestDistance = distance;
            bestIndex = i;
        }
    }

    if (bestIndex == chart_.notes.size()) {
        highlightLane(lane, false);
        combo_ = 0;
        return -1;
    }

    auto& state = noteStates_[bestIndex];
    const auto& note = chart_.notes[bestIndex];

    if (bestCoverage < minimumTapCoverage_) {
        state.hit = false;
        state.missed = true;
        state.missTimeSeconds = timeSeconds;
        highlightLane(lane, false);
        combo_ = 0;
        totalAccuracy_ += bestCoverage;
        noteCount_++;
        enqueueJudgement(JudgementType::Miss, lane, note.timeSeconds, timeSeconds, timeSeconds - note.timeSeconds, bestCoverage);
        advanceLaneCursor(lane);
        return -1;
    }

    if (note.type == NoteType::Hold) {
        state.isHolding = true;
        state.holdStartSeconds = timeSeconds;
        state.holdReleaseTargetSeconds = note.timeSeconds + note.durationSeconds;
        state.holdStartCoverage = bestCoverage;
        state.holdingPointerId = pointerId;
        highlightLane(lane, true);
        return static_cast<int>(bestIndex);
    }

    JudgementType resultType = JudgementType::Miss;
    bool isSuccessfulHit = false;
    if (bestCoverage >= perfectCoverageMin_) {
        resultType = JudgementType::Perfect;
        isSuccessfulHit = true;
        score_ += 300;
    } else if (bestCoverage >= greatCoverageMin_) {
        resultType = JudgementType::Great;
        isSuccessfulHit = true;
        score_ += 200;
    } else if (bestCoverage >= goodCoverageMin_) {
        resultType = JudgementType::Good;
        isSuccessfulHit = true;
        score_ += 100;
    } else if (bestCoverage >= okayCoverageMin_) {
        resultType = JudgementType::Okay;
        isSuccessfulHit = true;
        score_ += 50;
    }

    if (isSuccessfulHit) {
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);
    } else {
        state.hit = false;
        state.missed = true;
        state.missTimeSeconds = timeSeconds;
        highlightLane(lane, false);
        combo_ = 0;
    }

    const double signedDelta = timeSeconds - note.timeSeconds;
    totalAccuracy_ += bestCoverage;
    noteCount_++;
    enqueueJudgement(resultType, lane, note.timeSeconds, timeSeconds, signedDelta, bestCoverage);
    advanceLaneCursor(lane);
    return -1;
}

void RhythmGameEngine::handleSwipe(int lane, double timeSeconds, float startX, float startY, float endX, float endY) {
    const float dx = endX - startX;
    const float dy = endY - startY;

    size_t bestIndex = chart_.notes.size();
    float bestCoverage = 0.0f;
    float bestDistance = 10.0f;

    // Allow +/- 60 degrees tolerance (tan(60) approx 1.732)
    // This allows diagonal swipes to register for both adjacent directions
    const float kSwipeToleranceRatio = 1.732f;

    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        const auto& note = chart_.notes[i];
        auto& state = noteStates_[i];
        // Only check for Swipe notes
        if (note.lane != lane || state.hit || state.missed || note.type != NoteType::Swipe) {
            continue;
        }
        const float centerY = timeToY(note.timeSeconds);
        const float distance = std::fabs(centerY - hitCircleCenterY_);
        const float coverage = overlapRatio(distance);

        if (coverage < kMinSelectionCoverage) {
            continue;
        }

        // Check if input matches note direction with tolerance
        bool directionMatch = false;
        switch (note.swipeDirection) {
            case SwipeDirection::Right:
                if (dx > 0 && std::abs(dy) < dx * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Left:
                if (dx < 0 && std::abs(dy) < -dx * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Up:
                if (dy > 0 && std::abs(dx) < dy * kSwipeToleranceRatio) directionMatch = true;
                break;
            case SwipeDirection::Down:
                if (dy < 0 && std::abs(dx) < -dy * kSwipeToleranceRatio) directionMatch = true;
                break;
            default:
                break;
        }

        if (!directionMatch) {
            continue;
        }

        if (coverage > bestCoverage || (std::abs(coverage - bestCoverage) < 1e-3f && distance < bestDistance)) {
            bestCoverage = coverage;
            bestDistance = distance;
            bestIndex = i;
        }
    }

    if (bestIndex == chart_.notes.size()) {
        return; // Swipes that miss just don't register as anything
    }

    auto& state = noteStates_[bestIndex];
    const auto& note = chart_.notes[bestIndex];

    // Swipes are generally lenient on timing if direction is correct, but let's apply same thresholds
    if (bestCoverage < minimumTapCoverage_) {
        // Too early/late
        return;
    }

    JudgementType resultType = JudgementType::Miss;
    bool isSuccessfulHit = false;
    if (bestCoverage >= perfectCoverageMin_) {
        resultType = JudgementType::Perfect;
        isSuccessfulHit = true;
        score_ += 300;
    } else if (bestCoverage >= greatCoverageMin_) {
        resultType = JudgementType::Great;
        isSuccessfulHit = true;
        score_ += 200;
    } else if (bestCoverage >= goodCoverageMin_) {
        resultType = JudgementType::Good;
        isSuccessfulHit = true;
        score_ += 100;
    } else if (bestCoverage >= okayCoverageMin_) {
        resultType = JudgementType::Okay;
        isSuccessfulHit = true;
        score_ += 50;
    }

    if (isSuccessfulHit) {
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);

        const double signedDelta = timeSeconds - note.timeSeconds;
        totalAccuracy_ += bestCoverage;
        noteCount_++;

        // Determine dominant direction for debug purposes
        SwipeDirection debugDir = SwipeDirection::None;
        if (std::abs(dx) > std::abs(dy)) {
            debugDir = (dx > 0) ? SwipeDirection::Right : SwipeDirection::Left;
        } else {
            debugDir = (dy > 0) ? SwipeDirection::Up : SwipeDirection::Down;
        }

        enqueueJudgement(resultType, lane, note.timeSeconds, timeSeconds, signedDelta, bestCoverage, debugDir);
        advanceLaneCursor(lane);
    }
}

void RhythmGameEngine::handleHoldRelease(int noteIndex, int pointerId, double timeSeconds) {
    if (noteIndex < 0 || noteIndex >= static_cast<int>(chart_.notes.size())) {
        return;
    }
    auto& state = noteStates_[noteIndex];
    const auto& note = chart_.notes[noteIndex];
    if (!state.isHolding || state.holdingPointerId != pointerId) {
        return;
    }

    state.isHolding = false;
    state.holdingPointerId = -1;

    const double releaseTarget = (state.holdReleaseTargetSeconds > 0.0)
                                     ? state.holdReleaseTargetSeconds
                                     : (note.timeSeconds + note.durationSeconds);
    const double signedDelta = timeSeconds - releaseTarget;
    const double absDelta = std::fabs(signedDelta);
    float releaseCoverage = 0.0f;
    if (missWindow_ > 0.0) {
        releaseCoverage = std::max(0.0f, 1.0f - static_cast<float>(absDelta / missWindow_));
    }
    releaseCoverage = std::min(1.0f, releaseCoverage);

    const float finalCoverage = std::min(state.holdStartCoverage, releaseCoverage);
    if (releaseCoverage < minimumTapCoverage_ || finalCoverage < minimumTapCoverage_) {
        state.hit = false;
        state.missed = true;
        state.missTimeSeconds = timeSeconds;
        highlightLane(note.lane, false);
        combo_ = 0;
        totalAccuracy_ += std::max(0.0f, finalCoverage);
        noteCount_++;
        enqueueJudgement(JudgementType::Miss, note.lane, releaseTarget, timeSeconds, signedDelta, finalCoverage);
        advanceLaneCursor(note.lane);
        return;
    }

    JudgementType resultType = JudgementType::Miss;
    bool isSuccessfulHit = false;
    if (finalCoverage >= perfectCoverageMin_) {
        resultType = JudgementType::Perfect;
        isSuccessfulHit = true;
        score_ += 300;
    } else if (finalCoverage >= greatCoverageMin_) {
        resultType = JudgementType::Great;
        isSuccessfulHit = true;
        score_ += 200;
    } else if (finalCoverage >= goodCoverageMin_) {
        resultType = JudgementType::Good;
        isSuccessfulHit = true;
        score_ += 100;
    } else if (finalCoverage >= okayCoverageMin_) {
        resultType = JudgementType::Okay;
        isSuccessfulHit = true;
        score_ += 50;
    }

    if (isSuccessfulHit) {
        state.hit = true;
        state.missed = false;
        state.fadeStartSeconds = timeSeconds;
        highlightLane(note.lane, true);
        combo_ += 1;
        maxCombo_ = std::max(maxCombo_, combo_);
    } else {
        state.hit = false;
        state.missed = true;
        state.missTimeSeconds = timeSeconds;
        highlightLane(note.lane, false);
        combo_ = 0;
    }

    totalAccuracy_ += finalCoverage;
    noteCount_++;
    enqueueJudgement(resultType, note.lane, releaseTarget, timeSeconds, signedDelta, finalCoverage);
    advanceLaneCursor(note.lane);
}

void RhythmGameEngine::enqueueJudgement(JudgementType type,
                                        int lane,
                                        double noteTime,
                                        double inputTime,
                                        double delta,
                                        float coverage,
                                        SwipeDirection detectedDirection) {
    pendingEvents_.push_back(JudgementEvent{type, lane, noteTime, inputTime, delta, coverage, detectedDirection});
    constexpr size_t kMaxEvents = 128;
    if (pendingEvents_.size() > kMaxEvents) {
        pendingEvents_.erase(pendingEvents_.begin(),
                             pendingEvents_.begin() + static_cast<long>(pendingEvents_.size() - kMaxEvents));
    }
}

int RhythmGameEngine::pollEvents(JudgementEvent* out, int maxEvents) {
    if (!out || maxEvents <= 0) {
        return 0;
    }
    const int available = static_cast<int>(pendingEvents_.size());
    const int toCopy = std::min(maxEvents, available);
    for (int i = 0; i < toCopy; ++i) {
        out[i] = pendingEvents_[i];
    }
    pendingEvents_.erase(pendingEvents_.begin(), pendingEvents_.begin() + toCopy);
    return toCopy;
}

void RhythmGameEngine::rebuildLaneLookups() {
    for (auto& list : laneNoteIndices_) {
        list.clear();
    }
    for (size_t i = 0; i < chart_.notes.size(); ++i) {
        int lane = chart_.notes[i].lane;
        laneNoteIndices_[lane].push_back(i);
    }
    for (auto& cursor : laneNextCursor_) {
        cursor = 0;
    }
}

void RhythmGameEngine::advanceLaneCursor(int lane) {
    if (lane < 0 || lane >= kLaneCount) {
        return;
    }
    auto& cursor = laneNextCursor_[lane];
    auto& laneList = laneNoteIndices_[lane];
    while (cursor < laneList.size()) {
        size_t noteIndex = laneList[cursor];
        const auto& state = noteStates_[noteIndex];
        if (!state.hit && !state.missed) {
            break;
        }
        ++cursor;
    }
}

```

## FILE: tune64/android/app/src/main/cpp/GameNative.cpp

```cpp
#include <jni.h>
#include <android/log.h>

#include <cmath>
#include <vector>

#include "RhythmGameEngine.h"

namespace {
constexpr const char* kTag = "GameNative";

RhythmGameEngine* fromHandle(jlong handle) {
    return reinterpret_cast<RhythmGameEngine*>(handle);
}

int encodeJudgement(JudgementType type) {
    switch (type) {
        case JudgementType::Perfect:
            return 4;
        case JudgementType::Great:
            return 3;
        case JudgementType::Good:
            return 2;
        case JudgementType::Okay:
            return 1;
        default:
            return 0;
    }
}
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_tune64_rhythm_GameNative_nativeCreateEngine(
    JNIEnv* env,
    jobject /*thiz*/,
    jint width,
    jint height
) {
    auto* engine = new RhythmGameEngine(width, height);
    engine->start();
    __android_log_print(ANDROID_LOG_INFO, kTag, "Engine created %p", engine);
    return reinterpret_cast<jlong>(engine);
}

extern "C" JNIEXPORT void JNICALL
Java_com_tune64_rhythm_GameNative_nativeDestroyEngine(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle
) {
    if (auto* engine = fromHandle(handle)) {
        __android_log_print(ANDROID_LOG_INFO, kTag, "Destroy engine %p", engine);
        delete engine;
    }
}

extern "C" JNIEXPORT void JNICALL
Java_com_tune64_rhythm_GameNative_nativeResize(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle,
    jint width,
    jint height
) {
    if (auto* engine = fromHandle(handle)) {
        engine->resize(width, height);
    }
}

extern "C" JNIEXPORT void JNICALL
Java_com_tune64_rhythm_GameNative_nativeUpdateAndRender(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle,
    jdouble audioTimeSeconds
) {
    if (auto* engine = fromHandle(handle)) {
        engine->update(audioTimeSeconds);
        engine->render();
    }
}

extern "C" JNIEXPORT void JNICALL
Java_com_tune64_rhythm_GameNative_nativeOnInput(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle,
    jint action,
    jint pointerId,
    jfloat x,
    jfloat y,
    jdouble timeSeconds
) {
    if (auto* engine = fromHandle(handle)) {
        engine->onInput(action, pointerId, x, y, timeSeconds);
    }
}

extern "C" JNIEXPORT void JNICALL
Java_com_tune64_rhythm_GameNative_nativeSetChart(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle,
    jdoubleArray times,
    jintArray lanes,
    jintArray types,
    jdoubleArray durations,
    jintArray directions,
    jint count
) {
    auto* engine = fromHandle(handle);
    if (!engine || count <= 0 || !times || !lanes || !types || !durations || !directions) {
        return;
    }

    const jint timesLength = env->GetArrayLength(times);
    const jint lanesLength = env->GetArrayLength(lanes);
    const jint typesLength = env->GetArrayLength(types);
    const jint durationsLength = env->GetArrayLength(durations);
    const jint directionsLength = env->GetArrayLength(directions);
    if (timesLength < count || lanesLength < count || typesLength < count || durationsLength < count || directionsLength < count) {
        return;
    }

    jdouble* timesPtr = env->GetDoubleArrayElements(times, nullptr);
    jdouble* durationsPtr = env->GetDoubleArrayElements(durations, nullptr);
    jint* lanesPtr = env->GetIntArrayElements(lanes, nullptr);
    jint* typesPtr = env->GetIntArrayElements(types, nullptr);
    jint* directionsPtr = env->GetIntArrayElements(directions, nullptr);

    if (!timesPtr || !durationsPtr || !lanesPtr || !typesPtr || !directionsPtr) {
        if (timesPtr) env->ReleaseDoubleArrayElements(times, timesPtr, JNI_ABORT);
        if (durationsPtr) env->ReleaseDoubleArrayElements(durations, durationsPtr, JNI_ABORT);
        if (lanesPtr) env->ReleaseIntArrayElements(lanes, lanesPtr, JNI_ABORT);
        if (typesPtr) env->ReleaseIntArrayElements(types, typesPtr, JNI_ABORT);
        if (directionsPtr) env->ReleaseIntArrayElements(directions, directionsPtr, JNI_ABORT);
        return;
    }

    ChartData chart;
    chart.notes.reserve(count);
    for (int i = 0; i < count; ++i) {
        ChartNote note{};
        note.timeSeconds = timesPtr[i];
        note.lane = lanesPtr[i];

        const int typeVal = typesPtr[i];
        if (typeVal == 1) {
            note.type = NoteType::Hold;
        } else if (typeVal == 2) {
            note.type = NoteType::Swipe;
        } else {
            note.type = NoteType::Tap;
        }

        note.durationSeconds = durationsPtr[i];
        note.swipeDirection = static_cast<SwipeDirection>(directionsPtr[i]);
        chart.notes.push_back(note);
    }

    engine->setChart(chart);

    env->ReleaseDoubleArrayElements(times, timesPtr, JNI_ABORT);
    env->ReleaseDoubleArrayElements(durations, durationsPtr, JNI_ABORT);
    env->ReleaseIntArrayElements(lanes, lanesPtr, JNI_ABORT);
    env->ReleaseIntArrayElements(types, typesPtr, JNI_ABORT);
    env->ReleaseIntArrayElements(directions, directionsPtr, JNI_ABORT);
}

extern "C" JNIEXPORT void JNICALL
Java_com_tune64_rhythm_GameNative_nativeSetOptions(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle,
    jfloat travelTimeSeconds
) {
    if (auto* engine = fromHandle(handle)) {
        GameOptions options;
        options.travelTimeSeconds = travelTimeSeconds;
        engine->setOptions(options);
    }
}

extern "C" JNIEXPORT void JNICALL
Java_com_tune64_rhythm_GameNative_nativeRestart(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle
) {
    if (auto* engine = fromHandle(handle)) {
        engine->start();
    }
}

extern "C" JNIEXPORT jintArray JNICALL
Java_com_tune64_rhythm_GameNative_nativePollEvents(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle
) {
    auto* engine = fromHandle(handle);
    if (!engine) {
        return nullptr;
    }

    constexpr int kMaxEvents = 64;
    constexpr int kFieldsPerEvent = 5;
    JudgementEvent events[kMaxEvents];
    const int count = engine->pollEvents(events, kMaxEvents);
    if (count <= 0) {
        return nullptr;
    }

    jintArray result = env->NewIntArray(count * kFieldsPerEvent);
    if (!result) {
        return nullptr;
    }

    std::vector<jint> flat(static_cast<size_t>(count * kFieldsPerEvent));
    for (int i = 0; i < count; ++i) {
        const int baseIndex = i * kFieldsPerEvent;
        flat[baseIndex] = encodeJudgement(events[i].type);
        flat[baseIndex + 1] = events[i].lane;
        flat[baseIndex + 2] = static_cast<jint>(std::lrint(events[i].deltaSeconds * 1000.0));
        flat[baseIndex + 3] = static_cast<jint>(std::lrint(events[i].coverage * 100.0));
        flat[baseIndex + 4] = static_cast<int>(events[i].detectedDirection);
    }

    env->SetIntArrayRegion(result, 0, static_cast<jsize>(flat.size()), flat.data());
    return result;
}

extern "C" JNIEXPORT jfloat JNICALL
Java_com_tune64_rhythm_GameNative_nativeGetAverageAccuracy(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle
) {
    if (auto* engine = fromHandle(handle)) {
        return engine->getAverageAccuracy();
    }
    return 0.0f;
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_tune64_rhythm_GameNative_nativeIsFinished(
    JNIEnv* env,
    jobject /*thiz*/,
    jlong handle
) {
    if (auto* engine = fromHandle(handle)) {
        return engine->isFinished() ? JNI_TRUE : JNI_FALSE;
    }
    return JNI_FALSE;
}

```

# End
