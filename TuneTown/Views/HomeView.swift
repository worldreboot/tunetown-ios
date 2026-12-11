import SwiftUI
import Supabase

struct HomeView: View {
    /// The boost multiplier badge above the coins. Off for now.
    private static let showsBoostIndicator = false
    var onSettingsPress: (() -> Void)? = nil
    private let isAlbumdleEnabled = false
    
    @StateObject private var viewModel = HomeViewModel()
    @State private var currentUserId: String?
    @State private var hoverAnimationY: CGFloat = 0

    /// The app icon hovers; the goal pack that takes its place, and everything placed around
    /// that pack, stays still.
    private var hoverY: CGFloat { viewModel.artistGoal == nil ? hoverAnimationY : 0 }
    @State private var showGoalInfo = false
    @ObservedObject private var gameState = GameState.shared
    /// Home stays alive under full screen covers: its 3D packs pause while one is up.
    private var packsAreCovered: Bool {
        showRhythmGameSelection || showGoalInfo || gameState.isPlaying
    }
    @State private var wallWidth: CGFloat = UIScreen.main.bounds.width - 30
    @State private var wallHeight: CGFloat = 500
    @State private var showRhythmGameSelection: Bool = false
    @State private var showGoalPicker: Bool = false
    /// The goal pack just redeemed from the offer after a run, being opened.
    @State private var packToOpen: PurchasedCrate?
    /// The "Get pack" question about the goal pack.
    @State private var showGetPack: Bool = false
    @State private var showSongdle: Bool = false
    @State private var activeGame: HomeGame?
    /// A crate drop guess left unfinished (the app was closed mid-guess), resumed on launch.
    @State private var pendingDropGuess: DropGuessState?
    @ObservedObject private var featureFlags = FeatureFlagService.shared
    @State private var showInviteShareOptions: Bool = false
    /// Waits a moment on Home before sliding up the invite pop-up; cancelled on leaving Home.
    @State private var invitePromptTask: Task<Void, Never>?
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
                                        text: "Tap to play songs and earn free crates",
                                        color: Color(red: 1.0, green: 0.84, blue: 0.0),
                                        isDismissed: $viewModel.isAppIconTooltipDismissed,
                                        arrowDirection: .down,
                                        fontSize: 11,
                                        verticalPadding: 8,
                                        horizontalPadding: 12,
                                        cornerRadius: 8
                                    )
                                    .offset(y: hoverY - 60)
                                }
                                
                                // App Icon
                                Button(action: {
                                    print("🎮 [HomeView] Rhythm game button tapped, setting showRhythmGameSelection = true")
                                    showRhythmGameSelection = true
                                }) {
                                    Group {
                                        if let goal = viewModel.artistGoal {
                                            // The pack the player's coins are working toward.
                                            SceneKitPackView(
                                                configuration: Pack3DConfiguration(
                                                    imageUrl: goal.artistImageUrl ?? "",
                                                    prizeImageUrl: goal.artistImageUrl ?? "",
                                                    title: "tune64",
                                                    artistName: goal.artistName,
                                                    showsPackLabels: true,
                                                    cardPreviews: []
                                                ),
                                                phase: .idle,
                                                tilt: CGPoint(x: -0.12, y: 0.08),
                                                isThumbnail: true,
                                                // Home stays alive under the game: a pack still
                                                // drawing there costs the game its frame rate.
                                                isCovered: packsAreCovered
                                            )
                                            .id(goal.crateId)
                                            .frame(width: 250, height: 342)
                                            .allowsHitTesting(false)
                                            .accessibilityLabel("\(goal.artistName) pack, your goal. Play songs to earn it.")
                                        } else {
                                            CachedAsyncImage(url: Bundle.main.url(forResource: "app-icon-transparent", withExtension: "png")) { image in
                                                image
                                                    .resizable()
                                                    .aspectRatio(contentMode: .fit)
                                            } placeholder: {
                                                Image(systemName: "music.note.circle.fill")
                                                    .resizable()
                                                    .aspectRatio(contentMode: .fit)
                                            }
                                            .foregroundColor(.white)
                                        }
                                    }
                                    .frame(
                                        width: viewModel.artistGoal == nil ? 200 : 250,
                                        height: viewModel.artistGoal == nil ? 200 : 342
                                    )
                                    .contentShape(Rectangle())
                                    .offset(y: hoverY)
                                }

                                // What the pack is, on its top right corner.
                                if viewModel.artistGoal != nil {
                                    Button(action: {
                                        showGoalInfo = true
                                    }) {
                                        Image(systemName: "info.circle.fill")
                                            .font(.system(size: 22, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.9))
                                            .shadow(color: .black.opacity(0.6), radius: 4, y: 2)
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("How opening a pack works")
                                    .offset(x: 128, y: hoverY - 4)

                                    // Beside the pack: aim the goal at another artist's pack.
                                    Button(action: {
                                        showGoalPicker = true
                                    }) {
                                        Image(systemName: "arrow.left.arrow.right")
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundColor(.white)
                                            .frame(width: 40, height: 40)
                                            .background(
                                                Circle()
                                                    .fill(Color.white.opacity(0.14))
                                                    .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 1))
                                            )
                                            .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                                            .frame(width: 48, height: 48)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Choose a different goal pack")
                                    .offset(x: -108, y: hoverY + 147)

                                }
                                
                                // Zero Coins Tooltip
                                if (viewModel.inGameCurrency ?? 0.0) == 0.0 && !viewModel.isTooltipDismissed && viewModel.artistGoal == nil {
                                    TooltipView(
                                        text: "Play your songs to earn free crates!",
                                        color: Color(red: 1.0, green: 0.84, blue: 0.0),
                                        isDismissed: $viewModel.isTooltipDismissed
                                    )
                                    .offset(y: hoverY + 220)
                                }
                            }
                        }
                        .frame(height: viewModel.artistGoal == nil ? 240 : 372)
                        .fullScreenCover(isPresented: $showGoalInfo) {
                            // How a pack is opened, with the goal artist's pack as the example.
                            if let goal = viewModel.artistGoal {
                                PackOpeningTutorialView(
                                    artistName: goal.artistName,
                                    artistImage: goal.artistImageUrl,
                                    catalogueArtistId: PackOpeningTutorial.catalogueId(from: goal.artistSpotifyId),
                                    includesGuess: FeatureFlagService.shared.isOn(.soundcheck),
                                    doneTitle: "GOT IT"
                                ) {
                                    showGoalInfo = false
                                }
                            }
                        }
                        // The 3D pack fills only the middle of its view: the goal's name and bar
                        // are pulled up into the empty space under it.
                        .padding(.bottom, viewModel.artistGoal == nil ? -30 : -96)
                        .zIndex(1)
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

                        // The goal, under its pack: whose pack it is and how much of its price the
                        // wallet covers.
                        if let goal = viewModel.goalWithWallet {
                            VStack(spacing: 8) {
                                Button(action: { showGoalPicker = true }) {
                                    HStack(spacing: 5) {
                                        Text("\(goal.artistName) pack")
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(.white.opacity(0.55))
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(goal.artistName) pack. Change goal artist")

                                ArtistGoalProgressBar(fraction: goal.fraction, height: 10)
                                    .frame(width: 230)
                                    .accessibilityLabel("Goal progress")
                                    .accessibilityValue("\(Int(goal.fraction * 100)) percent")

                                Text(goal.canRedeem ? "You have enough coins for it." : "Play songs to fill it.")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.white.opacity(0.65))

                                // Under the pack and its bar: get it with coins, or go and earn it.
                                Button(action: {
                                    EventLogger.log("get_pack_tapped")
                                    viewModel.goalRedeemError = nil
                                    showGetPack = true
                                }) {
                                    Text("Get pack")
                                        .font(.system(size: 14, weight: .heavy))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 22)
                                        .frame(height: 36)
                                        .background(
                                            Capsule().fill(
                                                LinearGradient(
                                                    colors: [
                                                        Color(red: 127 / 255, green: 108 / 255, blue: 1),
                                                        Color(red: 1, green: 0.43, blue: 0.78),
                                                    ],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                        )
                                        .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                                        .frame(height: 48)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Get this pack")
                            }
                            .padding(.bottom, 20)
                            // In front of the pack's view, whose tap area now reaches over these.
                            .zIndex(2)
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
                                    // Lazy so only the 3D packs in view are built and animated.
                                    LazyHStack(spacing: 16) {
                                        ForEach(viewModel.purchasedCrates) { crate in
                                            NavigationLink(destination: CrateDetailsView(crate: crate)) {
                                                CrateItemView(
                                                    crate: crate,
                                                    isUnboxing: false,
                                                    isCovered: packsAreCovered
                                                    // NavigationLink handles the tap - CrateDetailsView will handle unboxing
                                                )
                                            }
                                            .buttonStyle(PlainButtonStyle())
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                }
                            }
                            .padding(.bottom, 16)
                        }

                        // Artist goal: run coins fill a meter toward this artist's crate.
                        // With a goal, the pack and its bar are at the top of the page instead.
                        if viewModel.artistGoal == nil {
                            ArtistGoalCard(
                                goal: nil,
                                onPlay: { showRhythmGameSelection = true },
                                onChangeArtist: { showGoalPicker = true }
                            )
                            .padding(.horizontal, 16)
                        }

                        // Listening rewards: Last.fm plays fill a meter toward a free crate.
                        if ListeningRewards.isEnabled {
                            ListeningRewardsCard(
                                status: viewModel.listeningStatus,
                                isWorking: viewModel.isListeningWorking,
                                onConnect: { Task { await viewModel.connectLastfm() } },
                                onRefresh: { Task { await viewModel.syncListening() } }
                            )
                            .padding(.horizontal, 16)
                        }

                        // Currency Display and Get Songs Button
                        VStack(spacing: 16) {
                            // 100 Coins Tooltip
                            if (viewModel.inGameCurrency ?? 0.0) == 100.0 && !viewModel.isHundredCoinsTooltipDismissed {
                                TooltipView(
                                    text: "Purchase an artist crate to open for a drop!",
                                    color: Color(red: 127/255, green: 108/255, blue: 255/255),
                                    isDismissed: $viewModel.isHundredCoinsTooltipDismissed
                                )
                            }
                            
                            // Currency and Boost Display
                            VStack(spacing: 12) {
                                // Hidden for now; set to true to show the boost multiplier again.
                                if Self.showsBoostIndicator {
                                BoostIndicator(multiplier: viewModel.coinMultiplier) {
                                    // Trigger Superwall paywall for boost trigger
                                    SuperwallManager.shared.forcePresentPaywall(placement: "boost_trigger") {
                                        // After paywall is dismissed, refresh boost status in case user subscribed
                                        Task {
                                            await viewModel.loadProfile()
                                        }
                                    }
                                }
                                }
                                
                                HStack(spacing: 10) {
                                    Button(action: {
                                        print("🎮 [HomeView] Coin display tapped, setting showRhythmGameSelection = true")
                                        showRhythmGameSelection = true
                                    }) {
                                        CurrencyDisplay(
                                            amount: viewModel.inGameCurrency ?? 0.0,
                                            size: .large
                                        )
                                    }
                                    .buttonStyle(PlainButtonStyle())

                                    // Opens the coin shop
                                    Button(action: {
                                        viewModel.isCoinShopVisible = true
                                    }) {
                                        Image(systemName: "plus")
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundColor(.white)
                                            .frame(width: 40, height: 40)
                                            .background(
                                                LinearGradient(
                                                    colors: [
                                                        Color(red: 1.0, green: 0.43, blue: 0.78),
                                                        Color(red: 0.5, green: 0.42, blue: 1.0)
                                                    ],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .clipShape(Circle())
                                    }
                                    .accessibilityLabel("Get coins")
                                }
                            }
                            
                            Button(action: {
                                viewModel.isGetSongsModalVisible = true
                            }) {
                                HStack {
                                    Image(systemName: "music.note")
                                    Text("Get Songs")
                                        .font(.monumentExtended(size: 16))
                                }
                                .foregroundColor(.white)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 36)
                                .background(
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            Color(red: 1.0, green: 0.43, blue: 0.78),
                                            Color(red: 0.5, green: 0.42, blue: 1.0),
                                            Color(red: 0.31, green: 0.27, blue: 0.90)
                                        ]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(25)
                            }
                            
                            rhythmGameButton
                            
                            if isAlbumdleEnabled {
                                Button(action: {
                                    showSongdle = true
                                    EventLogger.log("feature_opened", ["feature": .string("songdle")])
                                }) {
                                    HStack {
                                        Image(systemName: "rectangle.grid.2x2.fill")
                                        Text("Albumdle")
                                            .font(.monumentExtended(size: 16))
                                    }
                                    .foregroundColor(.white)
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 36)
                                    .background(
                                        LinearGradient(
                                            gradient: Gradient(colors: [
                                                Color(red: 0.08, green: 0.54, blue: 0.34),
                                                Color(red: 0.12, green: 0.38, blue: 0.70)
                                            ]),
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .cornerRadius(25)
                                }
                            }
                        }
                        .padding(.vertical, 20)

                        // Collector features that are switched on (feature_flags).
                        HomeGamesSection(flags: featureFlags) { game in
                            activeGame = game
                            EventLogger.log("feature_opened", ["feature": .string(game.rawValue)])
                        }
                        
                        // Leaderboards Buttons
                        VStack(spacing: 12) {
                            NavigationLink(destination: LeaderboardsView()) {
                                HStack {
                                    Image(systemName: "trophy.fill")
                                    Text("Net Worth")
                                        .font(.monumentExtended(size: 16))
                                }
                                .foregroundColor(.white)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 36)
                                .background(
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            Color(red: 1.0, green: 0.84, blue: 0.0),
                                            Color(red: 1.0, green: 0.65, blue: 0.0)
                                        ]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(25)
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            NavigationLink(destination: ArtistLeaderboardsView()) {
                                HStack {
                                    Image(systemName: "music.note.list")
                                    Text("Artist Leaderboard")
                                        .font(.monumentExtended(size: 16))
                                }
                                .foregroundColor(.white)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 36)
                                .background(
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            Color(red: 127/255, green: 108/255, blue: 255/255),
                                            Color(red: 155/255, green: 66/255, blue: 180/255)
                                        ]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .cornerRadius(25)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                        .padding(.bottom, 16)
                        
                        // Discord Button
                        Button(action: {
                            if let url = URL(string: "https://discord.gg/6fngzdpDt7") {
                                UIApplication.shared.open(url)
                            }
                        }) {
                            Image("discord-icon")
                                .renderingMode(.template)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 48, height: 48)
                                .foregroundColor(Color(red: 88/255, green: 101/255, blue: 242/255)) // Discord purple #5865F2
                        }
                        .padding(.bottom, 40)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, {
                            // Tab bar height (60) + safe area + extra spacing
                            let tabBarHeight: CGFloat = 60
                            let safeAreaBottom = geometry.safeAreaInsets.bottom
                            let extraSpacing: CGFloat = 40
                            return tabBarHeight + safeAreaBottom + extraSpacing
                        }())
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // Inside the NavigationView, so it can push: opens the pack redeemed after a run.
            .background(
                NavigationLink(
                    destination: Group {
                        if let crate = packToOpen { CrateDetailsView(crate: crate) }
                    },
                    isActive: Binding(
                        get: { packToOpen != nil },
                        set: { if !$0 { packToOpen = nil } }
                    )
                ) { EmptyView() }
                .hidden()
            )
            .navigationBarHidden(true)
            .onAppear {
                let loading = Task {
                    await loadInitialData()
                }
                invitePromptTask?.cancel()
                invitePromptTask = Task {
                    await loading.value
                    await showInvitePromptIfDue()
                }
            }
            .onDisappear {
                invitePromptTask?.cancel()
                invitePromptTask = nil
            }
            .onChange(of: viewModel.inGameCurrency) { _ in
                viewModel.resetTooltips()
            }
        }
        .sheet(isPresented: $viewModel.isGetSongsModalVisible) {
            GetSongsModal(isVisible: $viewModel.isGetSongsModalVisible, viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.isConfirmModalVisible) {
            PurchaseConfirmationModal(isVisible: $viewModel.isConfirmModalVisible, viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.isCoinShopVisible) {
            CoinShopView(onBalanceChanged: { balance in
                viewModel.inGameCurrency = Double(balance)
            })
        }
        .sheet(isPresented: $showGetPack) {
            if let goal = viewModel.goalWithWallet {
                ArtistGoalGetPackSheet(
                    goal: goal,
                    isRedeeming: viewModel.isRedeemingGoal,
                    errorMessage: viewModel.goalRedeemError,
                    onRedeem: {
                        Task {
                            // The pack joins the packs on Home, ready to open.
                            if await viewModel.redeemGoalPack() {
                                EventLogger.log("get_pack_answered", ["choice": .string("redeem")])
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                showGetPack = false
                            }
                        }
                    },
                    onStart: {
                        EventLogger.log("get_pack_answered", ["choice": .string("start")])
                        showGetPack = false
                        // After this sheet has gone, or the next one can't come up.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            showRhythmGameSelection = true
                        }
                    },
                    onChange: {
                        EventLogger.log("get_pack_answered", ["choice": .string("change")])
                        showGetPack = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            showGoalPicker = true
                        }
                    },
                    onCancel: {
                        EventLogger.log("get_pack_answered", ["choice": .string("not_now")])
                        showGetPack = false
                    }
                )
                .presentationDetents([.height(560), .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $showGoalPicker) {
            ArtistGoalPickerSheet(currentGoal: viewModel.artistGoal) { goal in
                viewModel.artistGoal = goal
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .artistGoalDidChange)) { note in
            guard let goal = note.object as? ArtistGoal else { return }
            viewModel.artistGoal = goal
            // A run that completed the goal granted a crate: show it.
            if (goal.cratesGranted ?? 0) > 0 {
                Task { await viewModel.loadCrates() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .listeningStatusDidChange)) { note in
            // Linked or unlinked in Settings. Syncs (synced != nil) are handled by syncListening.
            guard let status = note.object as? ListeningStatus, status.synced == nil else { return }
            viewModel.listeningStatus = status
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            // Songs played while away may have earned a crate.
            if viewModel.listeningStatus?.connected == true {
                Task { await viewModel.syncListening() }
            }
        }
        .alert(
            "Last.fm",
            isPresented: Binding(
                get: { viewModel.listeningErrorMessage != nil },
                set: { if !$0 { viewModel.listeningErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.listeningErrorMessage ?? "")
        }
        .overlay(alignment: .top) {
            if let grants = viewModel.listeningPackToast {
                ListeningPackToast(grants: grants)
                    .padding(.top, 12)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { viewModel.listeningPackToast = nil }
                    .task {
                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                        withAnimation { viewModel.listeningPackToast = nil }
                    }
            }
        }
        .animation(.spring(), value: viewModel.listeningPackToast != nil)
        .onReceive(NotificationCenter.default.publisher(for: .openRhythmGame)) { _ in
            showRhythmGameSelection = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .openGoalPack)) { _ in
            // "Open pack now" after a run: close the game, get the pack, then open it.
            showRhythmGameSelection = false
            activeGame = nil
            Task {
                // After the game's covers have gone, or the pack screen can't be pushed.
                try? await Task.sleep(nanoseconds: 600_000_000)
                if let crate = await viewModel.redeemGoalPackToOpen() {
                    packToOpen = crate
                } else if viewModel.goalRedeemError != nil {
                    // The Get pack sheet shows what went wrong.
                    showGetPack = true
                }
                // Otherwise the pack was redeemed and is waiting among the packs on Home.
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pressingsOpenArtistCrate)) { note in
            // Release Radar's "Open crate": close it, then show that crate's purchase sheet as Get
            // Songs does, once the cover has gone.
            guard let crate = note.object as? ArtistCrate else { return }
            activeGame = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                viewModel.selectedCrate = crate
                viewModel.purchaseQuantity = 1
                viewModel.shouldReopenShopAfterConfirm = false
                viewModel.isConfirmModalVisible = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .subscriptionAccessDidChange)) { _ in
            // A purchase or renewal was just applied on the server: refresh the Pro/Boost badge.
            Task { await viewModel.loadProfile() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .coinBalanceDidChange)) { note in
            // Coins credited outside the shop (Ask to Buy approval, a retried purchase).
            if let balance = note.userInfo?["balance"] as? Int {
                viewModel.inGameCurrency = Double(balance)
            }
        }
        .sheet(isPresented: $showInviteShareOptions) {
            InviteShareOptionsModal(
                referredProfiles: referralInvitePreviews,
                onShareInvite: {
                    shareInvite()
                },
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
        .fullScreenCover(item: $activeGame, onDismiss: {
            // A collector screen may have granted cards or moved coins.
            Task {
                await viewModel.loadProfile()
                await viewModel.loadCrates()
            }
        }) { game in
            HomeGameCover(game: game) { activeGame = nil }
        }
        .task {
            if !featureFlags.hasLoaded {
                await featureFlags.load()
            }
            // Its crate is already spent, so finish naming the song and hand over the card.
            if let pending = await DropGuessService.pendingIfEnabled(), DropGuessResume.claim(pending.guessId) {
                pendingDropGuess = pending
            }
        }
        .fullScreenCover(item: $pendingDropGuess, onDismiss: {
            Task { await viewModel.loadCrates() }
        }) { guess in
            DropGuessResumeView(state: guess) { pendingDropGuess = nil }
        }
        .onChange(of: showRhythmGameSelection) { newValue in
            // Refresh currency when returning from rhythm game (user may have earned coins)
            if !newValue {
                print("🔄 [HomeView] Rhythm game selection dismissed, refreshing currency...")
                if let userId = currentUserId {
                    Task {
                        await viewModel.loadProfile()
                        await viewModel.loadRhythmGameStatus()
                        await viewModel.loadArtistGoal()
                        await viewModel.loadCrates()
                    }
                }
            }
        }
        .overlay {
            // Drop Reveal Modal
            if viewModel.isModalVisible, let drop = viewModel.selectedDrop {
                DropRevealModal(
                    drop: drop,
                    isVisible: $viewModel.isModalVisible,
                    onClose: {
                        viewModel.isModalVisible = false
                    },
                    onNextDrop: {
                        let nextIndex = viewModel.currentUnopenedIndex + 1
                        if nextIndex < viewModel.unopenedDrops.count {
                            viewModel.isModalVisible = false
                            viewModel.currentUnopenedIndex = nextIndex
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                Task {
                                    await viewModel.openDrop(dropId: viewModel.unopenedDrops[nextIndex].id)
                                }
                            }
                        } else {
                            viewModel.isModalVisible = false
                        }
                    },
                    hasNextDrop: viewModel.currentUnopenedIndex < viewModel.unopenedCount - 1
                )
            }
            
            // Unopened Drops Modal
            UnopenedDropsModal(
                drops: viewModel.unopenedDrops,
                isVisible: $viewModel.isUnopenedModalVisible,
                onClose: {
                    viewModel.isUnopenedModalVisible = false
                },
                onOpenDrop: { dropId in
                    let index = viewModel.unopenedDrops.firstIndex { $0.id == dropId }
                    if let index = index {
                        viewModel.currentUnopenedIndex = index
                    }
                    Task {
                        await viewModel.openDrop(dropId: dropId)
                    }
                }
            )
        }
    }
    
    private var rhythmGameButton: some View {
        Button(action: {
            print("🎮 [HomeView] Play rhythm game button tapped, setting showRhythmGameSelection = true")
            showRhythmGameSelection = true
        }) {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 15, weight: .bold))
                    
                    Text("Play Rhythm Game")
                        .font(.monumentExtended(size: 15))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .foregroundColor(.black)
                .padding(.vertical, 14)
                .padding(.horizontal, 28)
                .frame(maxWidth: 310)
                .background(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            Color(red: 0.98, green: 0.90, blue: 0.18),
                            Color(red: 0.18, green: 0.95, blue: 0.66),
                            Color(red: 0.24, green: 0.70, blue: 1.0)
                        ]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .cornerRadius(25)
                .shadow(color: Color(red: 0.24, green: 0.70, blue: 1.0).opacity(0.28), radius: 14, x: 0, y: 8)
                
                Text("Earn crates")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(.black)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 9)
                    .background(Color.white)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color.black.opacity(0.12), lineWidth: 1)
                    )
                    .offset(x: 6, y: -10)
            }
            .padding(.top, 10)
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    private func loadInitialData() async {
        // Get current user
        do {
            let session = try await SupabaseManager.client.auth.session
            currentUserId = session.user.id.uuidString
            viewModel.setUserId(session.user.id.uuidString)

            // Now that we're signed in, redeem any coin purchase that was paid for but not credited.
            Task { await CoinStoreService.shared.redeemUnfinished() }

            // Load all data in parallel
            async let profileTask = viewModel.loadProfile()
            async let dropsTask = viewModel.loadDrops()
            async let cratesTask = viewModel.loadCrates()
            async let topArtistsTask = viewModel.loadTopArtists()
            async let lastfmTask = viewModel.checkLastfmConnection()
            async let rhythmStatusTask = viewModel.loadRhythmGameStatus()
            async let goalTask = viewModel.loadArtistGoal()
            async let listeningTask = viewModel.syncListening()
            async let referralPreviewsTask = loadReferralInvitePreviews(for: session.user.id.uuidString)

            await goalTask
            await listeningTask
            await profileTask
            await dropsTask
            await cratesTask
            await topArtistsTask
            await lastfmTask
            await rhythmStatusTask
            await referralPreviewsTask
            
            // Load trade wall after profile is loaded
            await viewModel.loadTradeWall(wallWidth: wallWidth, wallHeight: wallHeight)
        } catch {
            print("Error loading initial data: \(error)")
        }
    }

    /// Slides the invite pop-up up by itself now and then, for players without Pro who have opened
    /// at least one crate. Waits so Home (and any paywall or rating prompt) comes first.
    private func showInvitePromptIfDue() async {
        try? await Task.sleep(nanoseconds: 6_000_000_000)
        guard !Task.isCancelled,
              !OnboardingService.shared.finishedThisLaunch,
              let userId = currentUserId,
              viewModel.userProfile != nil,
              !viewModel.isPro,
              !viewModel.openedDrops.isEmpty,
              !showInviteShareOptions,
              InvitePrompt.isDue(for: userId),
              InvitePrompt.isScreenFree else {
            return
        }
        InvitePrompt.noteShown(for: userId)
        showInviteShareOptions = true
    }

    private func loadReferralInvitePreviews(for userId: String) async {
        do {
            let previews = try await InviteTrackingService.shared.getReferredUserPreviews(for: userId)
            await MainActor.run {
                referralInvitePreviews = previews
            }
        } catch {
            print("⚠️ [HomeView] Failed to load referral previews: \(error)")
        }
    }

    private func shareInvite() {
        guard let userId = currentUserId else { return }

        AppsFlyerService.shared.generateInviteLinkWithHelper(referrerUserId: userId) { url in
            let inviteLink = url?.absoluteString ?? AppsFlyerService.shared.generateInviteLink(referrerUserId: userId)

            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "share_sheet")

            DispatchQueue.main.async {
                let activityVC = UIActivityViewController(
                    activityItems: [inviteLink],
                    applicationActivities: nil
                )

                activityVC.completionWithItemsHandler = { activityType, completed, _, _ in
                    if completed {
                        let method = activityType?.rawValue ?? "unknown"
                        AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: method)
                    }
                }

                presentShareSheet(activityVC)
            }
        }
    }

    private func openInstagramInvite(shareMethod: String) {
        guard let userId = currentUserId else { return }

        AppsFlyerService.shared.generateInviteLinkWithHelper(referrerUserId: userId) { url in
            let inviteLink = url?.absoluteString ?? AppsFlyerService.shared.generateInviteLink(referrerUserId: userId)

            DispatchQueue.main.async {
                let message = "Checkout my music taste on Tune64"
                let messageWithLink = "\(message) \(inviteLink)"

                if let encodedMessage = messageWithLink.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                   let instagramURL = URL(string: "instagram://sharesheet?text=\(encodedMessage)"),
                   UIApplication.shared.canOpenURL(instagramURL) {
                    UIPasteboard.general.string = messageWithLink

                    UIApplication.shared.open(instagramURL, options: [:]) { success in
                        if success {
                            AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: shareMethod)
                        } else {
                            showNativeShareSheet(message: message, inviteLink: inviteLink, userId: userId)
                        }
                    }
                } else {
                    showNativeShareSheet(message: message, inviteLink: inviteLink, userId: userId)
                }
            }
        }
    }

    private func showNativeShareSheet(message: String, inviteLink: String, userId: String) {
        guard let url = URL(string: inviteLink) else {
            let activityVC = UIActivityViewController(activityItems: [message], applicationActivities: nil)
            presentShareSheet(activityVC, userId: userId)
            return
        }

        let activityVC = UIActivityViewController(
            activityItems: [message, url],
            applicationActivities: nil
        )

        presentShareSheet(activityVC, userId: userId)
    }

    private func presentShareSheet(_ activityVC: UIActivityViewController, userId: String? = nil) {
        activityVC.excludedActivityTypes = [
            .assignToContact,
            .addToReadingList,
            .openInIBooks,
            .print,
            .saveToCameraRoll,
            .postToFacebook,
            .postToTwitter,
            .postToWeibo,
            .postToFlickr,
            .postToVimeo,
            .postToTencentWeibo
        ]

        if let userId {
            activityVC.completionWithItemsHandler = { activityType, completed, _, _ in
                if completed {
                    let method = activityType?.rawValue ?? "unknown"
                    AppsFlyerService.shared.logInviteShared(referrerUserId: userId, shareMethod: "instagram_\(method)")
                }
            }
        }

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootViewController = windowScene.windows.first?.rootViewController {
            var topViewController = rootViewController
            while let presented = topViewController.presentedViewController {
                topViewController = presented
            }

            if let popover = activityVC.popoverPresentationController {
                popover.sourceView = topViewController.view
                popover.sourceRect = CGRect(
                    x: topViewController.view.bounds.midX,
                    y: topViewController.view.bounds.midY,
                    width: 0,
                    height: 0
                )
                popover.permittedArrowDirections = []
            }

            topViewController.present(activityVC, animated: true)
        }
    }
}

#Preview {
    HomeView()
}
