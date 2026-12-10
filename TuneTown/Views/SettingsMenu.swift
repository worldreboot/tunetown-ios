import SwiftUI
import Supabase
import PhotosUI
import AppTrackingTransparency
import UserNotifications
import Contacts
import Photos
import StoreKit

struct SettingsMenu: View {
    var onClose: () -> Void
    var onAccountDeleted: (() -> Void)? = nil
    
    @State private var userProfile: UserProfile?
    @State private var currentUserId: String?
    @State private var isLoading = true
    @State private var showEditInfoDropdown = false
    @State private var showEditNameModal = false
    @State private var showEditUsernameModal = false
    @State private var showEditBioModal = false
    @State private var showDeleteAccountAlert = false
    @State private var showDeleteAccountError = false
    @State private var showDeleteAccountSuccess = false
    @State private var deleteAccountErrorMessage = ""
    @State private var isUpdating = false
    @State private var avatarRefreshKey = 0
    
    // Edit form states
    @State private var newName = ""
    @State private var newUsername = ""
    @State private var newBio = ""
    
    // Local state for immediate UI updates
    @State private var localAvatarUrl: String?
    @State private var localName: String?
    @State private var localUsername: String?
    @State private var localBio: String?
    
    // PhotosPicker
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    
    // IDFA for testing
    @State private var idfa: String?
    @State private var isRequestingIDFA = false
    @State private var showTradeContentDebug = false
    @State private var showPackOpeningDebug = false
    @State private var showCardEffectsTest = false
    @State private var nativePaywallToggleTick = 0
    @State private var showOnboardingPreview = false
    
    // Moderation and purchases
    @State private var showBlockedUsers = false
    @State private var isRestoringPurchases = false
    @State private var restoreMessage: String?
    
    // Invite count
    @State private var inviteCount: Int = 0
    @State private var isLoadingInviteCount = false
    
    // Last.fm (listening rewards)
    @State private var listeningStatus: ListeningStatus?
    @State private var isLinkingLastfm = false
    @State private var showUnlinkLastfmAlert = false
    @State private var lastfmMessage: String?

    // Subscription status
    @State private var isPro: Bool = false
    @State private var hasActiveBoost: Bool = false
    @State private var isLoadingSubscriptionStatus = false
    
    // Permission statuses
    @State private var trackingPermissionStatus: ATTrackingManager.AuthorizationStatus? = nil
    @State private var notificationPermissionStatus: UNAuthorizationStatus? = nil
    @State private var contactsPermissionStatus: CNAuthorizationStatus? = nil
    @State private var photoLibraryPermissionStatus: PHAuthorizationStatus? = nil

    // Appearance: classic or Liquid Glass (iOS 26+)
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue

    private var isGlass: Bool { AppTheme.resolve(themeRaw) == .liquidGlass }
    
    var body: some View {
        ZStack {
            // On glass the panel behind this view is the backdrop; black would hide it.
            if !isGlass {
                Color.black.ignoresSafeArea()
            }
            
            if isLoading {
                ProgressView()
                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
            } else {
                VStack(spacing: 0) {
                    // Header
                    HStack {
                        Button(action: onClose) {
                            Image(systemName: "arrow.left")
                                .font(.system(size: 24))
                                .foregroundColor(.white)
                                .padding(8)
                        }
                        
                        Text("Settings")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.leading, 16)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            // Profile Section
                            VStack(spacing: 16) {
                                // Avatar
                                if let avatarUrl = localAvatarUrl ?? userProfile?.avatarUrl, let url = URL(string: avatarUrl) {
                                    CachedAsyncImage(url: url) { phase in
                                        switch phase {
                                        case .empty:
                                            ProgressView()
                                        case .success(let image):
                                            image
                                                .resizable()
                                                .aspectRatio(contentMode: .fill)
                                        case .failure:
                                            DefaultAvatarView()
                                        }
                                    }
                                    .frame(width: 100, height: 100)
                                    .clipShape(RoundedRectangle(cornerRadius: 20))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20)
                                            .stroke(Color(red: 127/255, green: 108/255, blue: 255/255), lineWidth: 2)
                                    )
                                    .id(avatarRefreshKey)
                                } else {
                                    DefaultAvatarView()
                                        .frame(width: 100, height: 100)
                                        .clipShape(RoundedRectangle(cornerRadius: 20))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 20)
                                                .stroke(Color(red: 127/255, green: 108/255, blue: 255/255), lineWidth: 2)
                                        )
                                }
                                
                                // Name
                                Text(localName ?? userProfile?.fullName ?? localUsername ?? userProfile?.username ?? "User")
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundColor(.white)
                                
                                // Edit Info Button
                                ZStack(alignment: .top) {
                                    Button(action: {
                                        withAnimation {
                                            showEditInfoDropdown.toggle()
                                        }
                                    }) {
                                        Text("Edit Info")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.black)
                                            .padding(.horizontal, 24)
                                            .padding(.vertical, 8)
                                            .background(Color(red: 224/255, green: 224/255, blue: 224/255))
                                            .cornerRadius(20)
                                    }
                                    
                                    if showEditInfoDropdown {
                                        VStack(spacing: 0) {
                                            EditInfoDropdownItem(
                                                icon: "camera",
                                                title: "Change your avatar",
                                                action: {
                                                    showEditInfoDropdown = false
                                                    showPhotoPicker = true
                                                }
                                            )
                                            
                                            EditInfoDropdownItem(
                                                icon: "person",
                                                title: "Change your name",
                                                action: {
                                                    showEditInfoDropdown = false
                                                    newName = localName ?? userProfile?.fullName ?? ""
                                                    showEditNameModal = true
                                                }
                                            )
                                            
                                            EditInfoDropdownItem(
                                                icon: "at",
                                                title: "Change your username",
                                                action: {
                                                    showEditInfoDropdown = false
                                                    newUsername = localUsername ?? userProfile?.username ?? ""
                                                    showEditUsernameModal = true
                                                }
                                            )
                                            
                                            EditInfoDropdownItem(
                                                icon: "doc.text",
                                                title: "Change your bio",
                                                action: {
                                                    showEditInfoDropdown = false
                                                    newBio = localBio ?? userProfile?.bio ?? ""
                                                    showEditBioModal = true
                                                }
                                            )
                                        }
                                        .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                                        .cornerRadius(12)
                                        .padding(.top, 45)
                                        .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
                                    }
                                }
                            }
                            .padding(.vertical, 32)
                            .padding(.horizontal, 16)
                            
                            // SUBSCRIPTION Section
                            SettingsSection(title: "SUBSCRIPTION") {
                                // Pro Status
                                Button(action: {
                                    // Trigger Superwall paywall for Pro
                                    SuperwallManager.shared.forcePresentPaywall(placement: "campaign_trigger") {
                                        // After paywall is dismissed, refresh subscription status in case user subscribed
                                        Task {
                                            await fetchSubscriptionStatus()
                                        }
                                    }
                                }) {
                                    HStack(spacing: 12) {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 20))
                                            .foregroundColor(Color(red: 255/255, green: 215/255, blue: 0/255))
                                            .frame(width: 24)
                                        
                                        Text("Pro")
                                            .font(.system(size: 16))
                                            .foregroundColor(.white)
                                        
                                        Spacer()
                                        
                                        if isLoadingSubscriptionStatus {
                                            ProgressView()
                                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                                .scaleEffect(0.8)
                                        } else {
                                            Text(isPro ? "Active" : "Inactive")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(isPro ? Color(red: 76/255, green: 217/255, blue: 100/255) : Color(red: 160/255, green: 160/255, blue: 160/255))
                                        }
                                    }
                                    .padding(.vertical, 16)
                                    .padding(.horizontal, 16)
                                    .themedRowSurface()
                                }
                                
                                // Boost Status
                                Button(action: {
                                    // Trigger Superwall paywall for Boost
                                    SuperwallManager.shared.forcePresentPaywall(placement: "boost_trigger") {
                                        // After paywall is dismissed, refresh subscription status in case user subscribed
                                        Task {
                                            await fetchSubscriptionStatus()
                                        }
                                    }
                                }) {
                                    HStack(spacing: 12) {
                                        Image(systemName: "bolt.fill")
                                            .font(.system(size: 20))
                                            .foregroundColor(Color(red: 255/255, green: 193/255, blue: 7/255))
                                            .frame(width: 24)
                                        
                                        Text("Boost")
                                            .font(.system(size: 16))
                                            .foregroundColor(.white)
                                        
                                        Spacer()
                                        
                                        if isLoadingSubscriptionStatus {
                                            ProgressView()
                                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                                .scaleEffect(0.8)
                                        } else {
                                            Text(hasActiveBoost ? "Active" : "Inactive")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(hasActiveBoost ? Color(red: 76/255, green: 217/255, blue: 100/255) : Color(red: 160/255, green: 160/255, blue: 160/255))
                                        }
                                    }
                                    .padding(.vertical, 16)
                                    .padding(.horizontal, 16)
                                    .themedRowSurface()
                                }
                            }
                            
                            // PERMISSIONS Section
                            SettingsSection(title: "PERMISSIONS") {
                                // Tracking Permission
                                Button(action: {
                                    handleTrackingPermissionTap()
                                }) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Image(systemName: "hand.raised.fill")
                                                .font(.system(size: 20))
                                                .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                .frame(width: 32)
                                            
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("Tracking Permission")
                                                    .font(.system(size: 16, weight: .medium))
                                                    .foregroundColor(.white)
                                                
                                                if #available(iOS 14, *) {
                                                    Text(getTrackingStatusText())
                                                        .font(.system(size: 14, weight: .semibold))
                                                        .foregroundColor(trackingStatusColor)
                                                } else {
                                                    Text("Not Available")
                                                        .font(.system(size: 14, weight: .semibold))
                                                        .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                                                }
                                            }
                                            
                                            Spacer()
                                            
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                                        }
                                        .padding(.vertical, 8)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 16)
                                    .themedRowSurface()
                                }
                                
                                // Notification Permission
                                Button(action: {
                                    handleNotificationPermissionTap()
                                }) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Image(systemName: "bell.fill")
                                                .font(.system(size: 20))
                                                .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                .frame(width: 32)
                                            
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("Notification Permission")
                                                    .font(.system(size: 16, weight: .medium))
                                                    .foregroundColor(.white)
                                                
                                                Text(getNotificationStatusText())
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundColor(notificationStatusColor)
                                            }
                                            
                                            Spacer()
                                            
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                                        }
                                        .padding(.vertical, 8)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 16)
                                    .themedRowSurface()
                                }
                                
                                // Contacts Permission
                                Button(action: {
                                    handleContactsPermissionTap()
                                }) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Image(systemName: "person.2.fill")
                                                .font(.system(size: 20))
                                                .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                .frame(width: 32)
                                            
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("Contacts Permission")
                                                    .font(.system(size: 16, weight: .medium))
                                                    .foregroundColor(.white)
                                                
                                                Text(getContactsStatusText())
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundColor(contactsStatusColor)
                                            }
                                            
                                            Spacer()
                                            
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                                        }
                                        .padding(.vertical, 8)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 16)
                                    .themedRowSurface()
                                }
                                
                                // Photo Library Permission
                                Button(action: {
                                    handlePhotoLibraryPermissionTap()
                                }) {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Image(systemName: "photo.fill")
                                                .font(.system(size: 20))
                                                .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                .frame(width: 32)
                                            
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("Photo Library Permission")
                                                    .font(.system(size: 16, weight: .medium))
                                                    .foregroundColor(.white)
                                                
                                                Text(getPhotoLibraryStatusText())
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundColor(photoLibraryStatusColor)
                                            }
                                            
                                            Spacer()
                                            
                                            Image(systemName: "chevron.right")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                                        }
                                        .padding(.vertical, 8)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 16)
                                    .themedRowSurface()
                                }
                            }
                            
                            // APPEARANCE Section: only on phones that can draw Liquid Glass
                            if AppTheme.isLiquidGlassSupported {
                                SettingsSection(title: "APPEARANCE") {
                                    Toggle(isOn: Binding(
                                        get: { isGlass },
                                        set: { isOn in
                                            withAnimation(.easeInOut(duration: 0.25)) {
                                                themeRaw = (isOn ? AppTheme.liquidGlass : AppTheme.classic).rawValue
                                            }
                                        }
                                    )) {
                                        HStack(spacing: 12) {
                                            Image(systemName: "drop.fill")
                                                .font(.system(size: 20))
                                                .foregroundColor(.white)
                                                .frame(width: 24)

                                            Text("Liquid Glass")
                                                .font(.system(size: 16))
                                                .foregroundColor(.white)
                                        }
                                    }
                                    .tint(Color(red: 127/255, green: 108/255, blue: 255/255))
                                    .padding(.vertical, 11)
                                    .padding(.horizontal, 16)
                                    .themedRowSurface()
                                }
                            }

                            // APP Section - Hidden for now
                            /*
                            SettingsSection(title: "APP") {
                                SettingsItem(
                                    icon: "moon",
                                    title: "App Theme",
                                    action: {
                                        // Navigate to app theme
                                    }
                                )
                                
                                SettingsItem(
                                    icon: "music.note",
                                    title: "Last.fm Connection",
                                    value: userProfile?.lastfmUsername ?? "Not connected",
                                    valueColor: userProfile?.lastfmUsername == nil ? Color(red: 255/255, green: 107/255, blue: 107/255) : Color(red: 160/255, green: 160/255, blue: 160/255),
                                    action: {
                                        // Navigate to Last.fm connection
                                    }
                                )
                                
                                SettingsItem(
                                    icon: "ellipsis",
                                    title: "Advanced Settings",
                                    action: {
                                        // Navigate to advanced settings
                                    }
                                )
                            }
                            */
                            
                            // LISTENING Section: link Last.fm to earn crates for the songs you play
                            if ListeningRewards.isEnabled {
                                SettingsSection(title: "LISTENING") {
                                    SettingsItem(
                                        icon: "headphones",
                                        title: "Last.fm",
                                        value: isLinkingLastfm
                                            ? "Linking..."
                                            : (listeningStatus?.connected == true ? (listeningStatus?.username ?? "Linked") : "Not linked"),
                                        valueColor: listeningStatus?.connected == true
                                            ? Color(red: 76/255, green: 217/255, blue: 100/255)
                                            : Color(red: 160/255, green: 160/255, blue: 160/255),
                                        action: {
                                            if listeningStatus?.connected == true {
                                                showUnlinkLastfmAlert = true
                                            } else {
                                                Task { await linkLastfm() }
                                            }
                                        }
                                    )
                                }
                            }

                            // FRIENDS Section
                            SettingsSection(title: "FRIENDS") {
                                InviteCountView(userId: currentUserId ?? "")
                                
                                SettingsItem(
                                    icon: "nosign",
                                    title: "Blocked users",
                                    action: {
                                        showBlockedUsers = true
                                    }
                                )
                            }
                            
                            // NEED HELP Section
                            SettingsSection(title: "NEED HELP") {
                                SettingsItem(
                                    icon: "envelope",
                                    title: "Contact Us",
                                    action: {
                                        if let url = URL(string: "https://worldreboot.github.io/tune64-pages/support.html") {
                                            UIApplication.shared.open(url)
                                        }
                                    }
                                )
                            }
                            
                            // FOLLOW US Section
                            SettingsSection(title: "FOLLOW US") {
                                SettingsItem(
                                    icon: "discord-icon",
                                    title: "Discord",
                                    action: {
                                        if let url = URL(string: "https://discord.gg/6fngzdpDt7") {
                                            UIApplication.shared.open(url)
                                        }
                                    }
                                )
                            }
                            
                            // ACCOUNT Section
                            SettingsSection(title: "ACCOUNT") {
                                SettingsItem(
                                    icon: "arrow.clockwise",
                                    title: isRestoringPurchases ? "Restoring…" : "Restore Purchases",
                                    action: {
                                        guard !isRestoringPurchases else { return }
                                        Task { await restorePurchases() }
                                    }
                                )
                                
                                SettingsItem(
                                    icon: "info.circle",
                                    title: "Privacy Policy",
                                    action: {
                                        if let url = URL(string: "https://worldreboot.github.io/tune64-pages/privacy.html") {
                                            UIApplication.shared.open(url)
                                        }
                                    }
                                )
                                
                                SettingsItem(
                                    icon: "info.circle",
                                    title: "Terms of service",
                                    action: {
                                        if let url = URL(string: "https://worldreboot.github.io/tune64-pages/terms.html") {
                                            UIApplication.shared.open(url)
                                        }
                                    }
                                )
                                
                                SettingsItem(
                                    icon: "trash",
                                    title: "Delete Account",
                                    isDestructive: true,
                                    action: {
                                        showDeleteAccountAlert = true
                                    }
                                )
                            }
                            
                            // Test screens that also show in the "Tune64 Dev" build, which is
                            // compiled for release and so has no DEBUG section.
                            if DevBuild.isDev {
                                SettingsSection(title: "TEST SCREENS") {
                                    SettingsItem(
                                        icon: "sparkles",
                                        title: "Card Effects",
                                        action: {
                                            showCardEffectsTest = true
                                        }
                                    )
                                    SettingsItem(
                                        icon: "hand.wave",
                                        title: "Onboarding",
                                        action: {
                                            showOnboardingPreview = true
                                        }
                                    )
                                    SettingsItem(
                                        icon: "crown",
                                        title: "Pro Paywall (ours)",
                                        action: {
                                            NativePaywallPresenter.present(placement: "test_pro")
                                        }
                                    )
                                    SettingsItem(
                                        icon: "bolt",
                                        title: "Boost Paywall (ours)",
                                        action: {
                                            NativePaywallPresenter.present(placement: "boost_trigger")
                                        }
                                    )
                                    SettingsItem(
                                        icon: "switch.2",
                                        title: UserDefaults.standard.bool(forKey: NativePaywalls.localOverrideKey)
                                            ? "Our Paywalls Everywhere: ON"
                                            : "Our Paywalls Everywhere: OFF",
                                        action: {
                                            let key = NativePaywalls.localOverrideKey
                                            UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: key), forKey: key)
                                            nativePaywallToggleTick += 1
                                        }
                                    )
                                    .id(nativePaywallToggleTick)
                                }
                            }

                            // DEBUG Section (development builds only)
                            #if DEBUG
                            SettingsSection(title: "DEBUG") {
                                SettingsItem(
                                    icon: "arrow.left.arrow.right",
                                    title: "Trade Content Builder",
                                    action: {
                                        showTradeContentDebug = true
                                    }
                                )

                                SettingsItem(
                                    icon: "shippingbox",
                                    title: "Test Pack Opener",
                                    action: {
                                        showPackOpeningDebug = true
                                    }
                                )

                                SettingsItem(
                                    icon: "arrow.clockwise",
                                    title: "Clear Purchase State",
                                    action: {
                                        Task {
                                            await SuperwallManager.shared.clearCurrentUserPurchaseState()
                                        }
                                    }
                                )
                                
                                // IDFA Display for AppsFlyer Testing
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Image(systemName: "number")
                                            .font(.system(size: 20))
                                            .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                            .frame(width: 32)
                                        
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text("IDFA (AppsFlyer)")
                                                .font(.system(size: 16, weight: .medium))
                                                .foregroundColor(.white)
                                            
                                            if isRequestingIDFA {
                                                Text("Requesting...")
                                                    .font(.system(size: 12))
                                                    .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                                            } else if let idfa = idfa {
                                                Text(idfa)
                                                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                                                    .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                                                    .lineLimit(1)
                                                    .textSelection(.enabled)
                                            } else {
                                                Text("Not available")
                                                    .font(.system(size: 12))
                                                    .foregroundColor(Color(red: 255/255, green: 107/255, blue: 107/255))
                                            }
                                        }
                                        
                                        Spacer()
                                        
                                        Button(action: {
                                            Task {
                                                isRequestingIDFA = true
                                                idfa = await IDFAService.shared.requestIDFA()
                                                isRequestingIDFA = false
                                                if let idfa = idfa {
                                                    print("📱 [SettingsMenu] IDFA: \(idfa)")
                                                }
                                            }
                                        }) {
                                            Text("Get")
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 6)
                                                .background(Color(red: 127/255, green: 108/255, blue: 255/255).opacity(0.2))
                                                .cornerRadius(8)
                                        }
                                    }
                                    .padding(.vertical, 8)
                                }
                                .padding(.horizontal, 16)
                            }
                            #endif
                        }
                        .padding(.bottom, 20)
                    }
                }
            }
        }
        .photosPicker(
            isPresented: $showPhotoPicker,
            selection: $selectedPhotoItem,
            matching: .images,
            photoLibrary: .shared()
        )
        .onChange(of: selectedPhotoItem) { newItem in
            Task {
                if let newItem = newItem {
                    await handleAvatarChange(newItem)
                }
            }
        }
        .onAppear {
            // Try to get IDFA if already authorized (without prompting)
            if let idfa = IDFAService.shared.getIDFA() {
                self.idfa = idfa
            }
            
            // Load invite count
            if let userId = currentUserId {
                loadInviteCount(userId: userId)
            }
            
            #if DEBUG
            // Log auth token for stress testing (check Xcode console)
            Task {
                await EdgeFunctionClient.logAccessToken()
            }
            #endif
        }
        .sheet(isPresented: $showEditNameModal) {
            EditTextModal(
                title: "Change Your Name",
                text: $newName,
                placeholder: "Enter your name",
                onSave: {
                    Task {
                        await handleUpdateName()
                    }
                },
                onCancel: {
                    showEditNameModal = false
                },
                isUpdating: isUpdating
            )
        }
        .sheet(isPresented: $showEditUsernameModal) {
            EditTextModal(
                title: "Change Your Username",
                text: $newUsername,
                placeholder: "Enter your username",
                hint: "Username must be at least 3 characters long",
                onSave: {
                    Task {
                        await handleUpdateUsername()
                    }
                },
                onCancel: {
                    showEditUsernameModal = false
                },
                isUpdating: isUpdating
            )
        }
        .sheet(isPresented: $showEditBioModal) {
            EditBioModal(
                bio: $newBio,
                onSave: {
                    Task {
                        await handleUpdateBio()
                    }
                },
                onCancel: {
                    showEditBioModal = false
                },
                isUpdating: isUpdating
            )
        }
        .fullScreenCover(isPresented: $showTradeContentDebug) {
            TradeContentDebugView()
        }
        .fullScreenCover(isPresented: $showPackOpeningDebug) {
            PackOpeningDebugView()
        }
        .fullScreenCover(isPresented: $showCardEffectsTest) {
            CardEffectsTestView()
        }
        .fullScreenCover(isPresented: $showOnboardingPreview) {
            OnboardingPreviewScreen(onClose: { showOnboardingPreview = false })
        }
        .sheet(isPresented: $showBlockedUsers) {
            BlockedUsersView()
        }
        .alert("Restore Purchases", isPresented: Binding(
            get: { restoreMessage != nil },
            set: { if !$0 { restoreMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(restoreMessage ?? "")
        }
        .alert("Unlink Last.fm?", isPresented: $showUnlinkLastfmAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Unlink", role: .destructive) {
                Task { await unlinkLastfm() }
            }
        } message: {
            Text("Songs you play won't earn crates until you link again. Your progress toward the next crate is kept.")
        }
        .alert("Last.fm", isPresented: Binding(
            get: { lastfmMessage != nil },
            set: { if !$0 { lastfmMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(lastfmMessage ?? "")
        }
        .alert("Delete Account", isPresented: $showDeleteAccountAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                Task {
                    await handleDeleteAccount()
                }
            }
        } message: {
            Text("Are you sure you want to delete your account? This action cannot be undone.")
        }
        .alert("Error", isPresented: $showDeleteAccountError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteAccountErrorMessage)
        }
        .alert("Account Deleted", isPresented: $showDeleteAccountSuccess) {
            Button("OK") {
                onClose()
                // Notify parent that account was deleted to trigger session re-check
                onAccountDeleted?()
            }
        } message: {
            Text("Your account has been successfully deleted.")
        }
        .onAppear {
            loadTrackingPermissionStatus()
            loadNotificationPermissionStatus()
            loadContactsPermissionStatus()
            loadPhotoLibraryPermissionStatus()
            Task {
                await fetchCurrentUserId()
                await fetchProfile()
                await fetchSubscriptionStatus()
            }
            if ListeningRewards.isEnabled {
                Task {
                    listeningStatus = try? await LastfmService.shared.fetchStatus()
                }
            }
        }
    }

    // MARK: - Last.fm

    private func linkLastfm() async {
        isLinkingLastfm = true
        defer { isLinkingLastfm = false }
        do {
            listeningStatus = try await LastfmService.shared.connect()
            lastfmMessage = "Linked! Every \(listeningStatus?.playsPerPack ?? 25) songs you play from now on earns a free crate."
        } catch LastfmLinkError.cancelled {
            // The player closed the page.
        } catch {
            lastfmMessage = (error as? LocalizedError)?.errorDescription ?? "Couldn't link Last.fm. Please try again."
        }
    }

    private func unlinkLastfm() async {
        do {
            listeningStatus = try await LastfmService.shared.disconnect()
        } catch {
            lastfmMessage = "Couldn't unlink Last.fm. Please try again."
        }
    }

    // MARK: - Restore Purchases
    
    /// Re-syncs App Store transactions: the Starter Pack (non-consumable) and Pro / Boost subscriptions.
    private func restorePurchases() async {
        isRestoringPurchases = true
        defer { isRestoringPurchases = false }
        do {
            try await AppStore.sync()
        } catch {
            // The user cancelled the App Store sign-in, or it failed.
            restoreMessage = "Couldn't reach the App Store. Please try again."
            return
        }
        await SuperwallManager.shared.restorePurchases()
        await CoinStoreService.shared.refreshOwnership()
        await fetchSubscriptionStatus()
        restoreMessage = "Your purchases have been restored."
    }
    
    // MARK: - Data Fetching
    
    private func fetchCurrentUserId() async {
        do {
            guard let user = try? await SupabaseManager.client.auth.session.user else { return }
            await MainActor.run {
                currentUserId = user.id.uuidString
            }
        } catch {
            print("Error fetching current user ID: \(error)")
        }
    }
    
    private func fetchProfile() async {
        guard let userId = currentUserId else {
            await MainActor.run {
                isLoading = false
            }
            return
        }
        
        do {
            let profile = try await ProfileService.shared.fetchUserProfile(userId: userId)
            await MainActor.run {
                userProfile = profile
                localAvatarUrl = profile.avatarUrl
                localName = profile.fullName
                localUsername = profile.username
                localBio = profile.bio
                isLoading = false
            }
        } catch {
            print("Error fetching profile: \(error)")
            await MainActor.run {
                isLoading = false
            }
        }
    }
    
    // MARK: - Actions
    
    private func handleAvatarChange(_ item: PhotosPickerItem) async {
        guard let userId = currentUserId else { return }
        
        do {
            await MainActor.run {
                isUpdating = true
            }
            
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let imageData = image.jpegData(compressionQuality: 0.8) else {
                await MainActor.run {
                    isUpdating = false
                }
                return
            }
            
            let newAvatarUrl = try await ProfileService.shared.updateAvatar(userId: userId, imageData: imageData)
            
            await MainActor.run {
                localAvatarUrl = newAvatarUrl
                avatarRefreshKey += 1
                isUpdating = false
            }
            
            // Refresh profile
            await fetchProfile()
        } catch {
            print("Error updating avatar: \(error)")
            await MainActor.run {
                isUpdating = false
            }
        }
    }
    
    private func handleUpdateName() async {
        guard let userId = currentUserId else { return }
        guard !newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        
        do {
            await MainActor.run {
                isUpdating = true
            }
            
            try await SupabaseManager.client
                .from("profiles")
                .update(["full_name": newName.trimmingCharacters(in: .whitespacesAndNewlines)])
                .eq("id", value: userId)
                .execute()
            
            await MainActor.run {
                localName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                isUpdating = false
                showEditNameModal = false
            }
            
            await fetchProfile()
        } catch {
            print("Error updating name: \(error)")
            await MainActor.run {
                isUpdating = false
            }
        }
    }
    
    private func handleUpdateUsername() async {
        guard let userId = currentUserId else { return }
        let trimmedUsername = newUsername.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        
        guard !trimmedUsername.isEmpty else { return }
        guard trimmedUsername.count >= 3 else { return }
        
        do {
            await MainActor.run {
                isUpdating = true
            }
            
            try await SupabaseManager.client
                .from("profiles")
                .update(["username": trimmedUsername])
                .eq("id", value: userId)
                .execute()
            
            await MainActor.run {
                localUsername = trimmedUsername
                isUpdating = false
                showEditUsernameModal = false
            }
            
            await fetchProfile()
        } catch {
            print("Error updating username: \(error)")
            await MainActor.run {
                isUpdating = false
            }
        }
    }
    
    private func handleUpdateBio() async {
        guard let userId = currentUserId else { return }
        
        do {
            await MainActor.run {
                isUpdating = true
            }
            
            try await SupabaseManager.client
                .from("profiles")
                .update(["bio": newBio.trimmingCharacters(in: .whitespacesAndNewlines)])
                .eq("id", value: userId)
                .execute()
            
            await MainActor.run {
                localBio = newBio.trimmingCharacters(in: .whitespacesAndNewlines)
                isUpdating = false
                showEditBioModal = false
            }
            
            await fetchProfile()
        } catch {
            print("Error updating bio: \(error)")
            await MainActor.run {
                isUpdating = false
            }
        }
    }
    
    private func handleDeleteAccount() async {
        guard let userId = currentUserId else {
            await MainActor.run {
                deleteAccountErrorMessage = "Unable to identify your account. Please try again."
                showDeleteAccountError = true
            }
            return
        }
        
        do {
            // Get session for authorization
            let session = try await SupabaseManager.client.auth.session
            let accessToken = session.accessToken
            
            // Call delete-user edge function directly on the configured Supabase project.
            let url = SupabaseManager.url
                .appendingPathComponent("functions")
                .appendingPathComponent("v1")
                .appendingPathComponent("delete-user")
            
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            
            let requestBody: [String: String] = ["user_id": userId]
            request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)
            
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                await MainActor.run {
                    deleteAccountErrorMessage = "Invalid response from server. Please try again."
                    showDeleteAccountError = true
                }
                return
            }
            
            if httpResponse.statusCode != 200 {
                let errorMessage: String
                if let errorData = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let error = errorData["error"] as? String {
                    errorMessage = error
                    print("Error deleting account: \(error)")
                } else {
                    errorMessage = "Failed to delete account. Server returned error code \(httpResponse.statusCode)."
                    print("Error deleting account: HTTP \(httpResponse.statusCode)")
                }
                await MainActor.run {
                    deleteAccountErrorMessage = errorMessage
                    showDeleteAccountError = true
                }
                return
            }
            
            // Success - sign out and show success message
            try? await SupabaseManager.client.auth.signOut()
            
            // Logout from OneSignal
            PushNotificationService.shared.logoutUser()
            
            // Reset Superwall to clear cached user ID
            // This is critical - without this, Superwall will still use the old (deleted) user ID
            SuperwallManager.shared.reset()
            print("✅ Superwall reset after account deletion")
            
            await MainActor.run {
                showDeleteAccountSuccess = true
            }
        } catch {
            print("Error deleting account: \(error)")
            let errorMessage = error.localizedDescription.isEmpty 
                ? "An unexpected error occurred. Please try again later." 
                : error.localizedDescription
            await MainActor.run {
                deleteAccountErrorMessage = errorMessage
                showDeleteAccountError = true
            }
        }
    }
    
    private func loadInviteCount(userId: String) {
        isLoadingInviteCount = true
        Task {
            do {
                let count = try await InviteTrackingService.shared.getInviteCount(for: userId)
                await MainActor.run {
                    self.inviteCount = count
                    self.isLoadingInviteCount = false
                }
            } catch {
                print("⚠️ [SettingsMenu] Error loading invite count: \(error)")
                await MainActor.run {
                    self.isLoadingInviteCount = false
                }
            }
        }
    }
    
    private func fetchSubscriptionStatus() async {
        await MainActor.run {
            isLoadingSubscriptionStatus = true
        }
        
        do {
            let accessStatus = try await EntitlementService.shared.getAccessStatus()
            await MainActor.run {
                self.isPro = accessStatus?.isPro ?? false
                self.hasActiveBoost = accessStatus?.hasActiveBoost ?? false
                self.isLoadingSubscriptionStatus = false
            }
        } catch {
            print("⚠️ [SettingsMenu] Error loading subscription status: \(error)")
            await MainActor.run {
                self.isLoadingSubscriptionStatus = false
            }
        }
    }
    
    private func loadTrackingPermissionStatus() {
        if #available(iOS 14, *) {
            trackingPermissionStatus = IDFAService.shared.getTrackingAuthorizationStatus()
        }
    }
    
    private func loadNotificationPermissionStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.notificationPermissionStatus = settings.authorizationStatus
            }
        }
    }
    
    private func handleTrackingPermissionTap() {
        if #available(iOS 14, *) {
            guard let status = trackingPermissionStatus else {
                return
            }
            
            switch status {
            case .notDetermined:
                // Request permission
                Task {
                    let newStatus = await ATTrackingManager.requestTrackingAuthorization()
                    await MainActor.run {
                        self.trackingPermissionStatus = newStatus
                    }
                }
            case .denied, .restricted, .authorized:
                // Open Settings app to change permission
                if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(settingsURL)
                }
            @unknown default:
                break
            }
        }
    }
    
    private func handleNotificationPermissionTap() {
        guard let status = notificationPermissionStatus else {
            return
        }
        
        switch status {
        case .notDetermined:
            // Request permission
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, error in
                DispatchQueue.main.async {
                    if let error = error {
                        print("⚠️ [SettingsMenu] Error requesting notification permission: \(error)")
                    }
                    // Reload status
                    self.loadNotificationPermissionStatus()
                }
            }
        case .denied, .authorized, .provisional, .ephemeral:
            // Open Settings app to change permission
            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(settingsURL)
            }
        @unknown default:
            break
        }
    }
    
    private func loadContactsPermissionStatus() {
        contactsPermissionStatus = CNContactStore.authorizationStatus(for: .contacts)
    }
    
    private func loadPhotoLibraryPermissionStatus() {
        photoLibraryPermissionStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }
    
    private func handleContactsPermissionTap() {
        guard let status = contactsPermissionStatus else {
            return
        }
        
        switch status {
        case .notDetermined:
            // Request permission
            let store = CNContactStore()
            store.requestAccess(for: .contacts) { granted, error in
                DispatchQueue.main.async {
                    if let error = error {
                        print("⚠️ [SettingsMenu] Error requesting contacts permission: \(error)")
                    }
                    // Reload status
                    self.loadContactsPermissionStatus()
                }
            }
        case .denied, .restricted, .authorized:
            // Open Settings app to change permission
            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(settingsURL)
            }
        @unknown default:
            break
        }
    }
    
    private func handlePhotoLibraryPermissionTap() {
        guard let status = photoLibraryPermissionStatus else {
            return
        }
        
        switch status {
        case .notDetermined, .limited:
            // Request permission
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { newStatus in
                DispatchQueue.main.async {
                    self.photoLibraryPermissionStatus = newStatus
                }
            }
        case .denied, .restricted, .authorized:
            // Open Settings app to change permission
            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(settingsURL)
            }
        @unknown default:
            break
        }
    }
    
    @available(iOS 14, *)
    private func getTrackingStatusText() -> String {
        guard let status = trackingPermissionStatus else {
            return "Unknown"
        }
        
        switch status {
        case .authorized:
            return "Allowed"
        case .denied:
            return "Denied"
        case .restricted:
            return "Restricted"
        case .notDetermined:
            return "Not Asked"
        @unknown default:
            return "Unknown"
        }
    }
    
    private func getNotificationStatusText() -> String {
        guard let status = notificationPermissionStatus else {
            return "Unknown"
        }
        
        switch status {
        case .authorized:
            return "Allowed"
        case .denied:
            return "Denied"
        case .notDetermined:
            return "Not Asked"
        case .provisional:
            return "Provisional"
        case .ephemeral:
            return "Ephemeral"
        @unknown default:
            return "Unknown"
        }
    }
    
    private var trackingStatusColor: Color {
        if #available(iOS 14, *) {
            guard let status = trackingPermissionStatus else {
                return Color(red: 160/255, green: 160/255, blue: 160/255)
            }
            
            switch status {
            case .authorized:
                return Color(red: 76/255, green: 217/255, blue: 100/255) // Green
            case .denied:
                return Color(red: 255/255, green: 107/255, blue: 107/255) // Red
            case .restricted:
                return Color(red: 255/255, green: 193/255, blue: 7/255) // Yellow/Orange
            case .notDetermined:
                return Color(red: 160/255, green: 160/255, blue: 160/255) // Gray
            @unknown default:
                return Color(red: 160/255, green: 160/255, blue: 160/255)
            }
        } else {
            return Color(red: 160/255, green: 160/255, blue: 160/255)
        }
    }
    
    private var notificationStatusColor: Color {
        guard let status = notificationPermissionStatus else {
            return Color(red: 160/255, green: 160/255, blue: 160/255)
        }
        
        switch status {
        case .authorized:
            return Color(red: 76/255, green: 217/255, blue: 100/255) // Green
        case .denied:
            return Color(red: 255/255, green: 107/255, blue: 107/255) // Red
        case .notDetermined:
            return Color(red: 160/255, green: 160/255, blue: 160/255) // Gray
        case .provisional:
            return Color(red: 255/255, green: 193/255, blue: 7/255) // Yellow/Orange
        case .ephemeral:
            return Color(red: 255/255, green: 193/255, blue: 7/255) // Yellow/Orange
        @unknown default:
            return Color(red: 160/255, green: 160/255, blue: 160/255)
        }
    }
    
    private func getContactsStatusText() -> String {
        guard let status = contactsPermissionStatus else {
            return "Unknown"
        }
        
        switch status {
        case .authorized:
            return "Allowed"
        case .denied:
            return "Denied"
        case .restricted:
            return "Restricted"
        case .notDetermined:
            return "Not Asked"
        @unknown default:
            return "Unknown"
        }
    }
    
    private func getPhotoLibraryStatusText() -> String {
        guard let status = photoLibraryPermissionStatus else {
            return "Unknown"
        }
        
        switch status {
        case .authorized:
            return "Allowed"
        case .limited:
            return "Limited"
        case .denied:
            return "Denied"
        case .restricted:
            return "Restricted"
        case .notDetermined:
            return "Not Asked"
        @unknown default:
            return "Unknown"
        }
    }
    
    private var contactsStatusColor: Color {
        guard let status = contactsPermissionStatus else {
            return Color(red: 160/255, green: 160/255, blue: 160/255)
        }
        
        switch status {
        case .authorized:
            return Color(red: 76/255, green: 217/255, blue: 100/255) // Green
        case .denied:
            return Color(red: 255/255, green: 107/255, blue: 107/255) // Red
        case .restricted:
            return Color(red: 255/255, green: 193/255, blue: 7/255) // Yellow/Orange
        case .notDetermined:
            return Color(red: 160/255, green: 160/255, blue: 160/255) // Gray
        @unknown default:
            return Color(red: 160/255, green: 160/255, blue: 160/255)
        }
    }
    
    private var photoLibraryStatusColor: Color {
        guard let status = photoLibraryPermissionStatus else {
            return Color(red: 160/255, green: 160/255, blue: 160/255)
        }
        
        switch status {
        case .authorized:
            return Color(red: 76/255, green: 217/255, blue: 100/255) // Green
        case .limited:
            return Color(red: 255/255, green: 193/255, blue: 7/255) // Yellow/Orange
        case .denied:
            return Color(red: 255/255, green: 107/255, blue: 107/255) // Red
        case .restricted:
            return Color(red: 255/255, green: 193/255, blue: 7/255) // Yellow/Orange
        case .notDetermined:
            return Color(red: 160/255, green: 160/255, blue: 160/255) // Gray
        @unknown default:
            return Color(red: 160/255, green: 160/255, blue: 160/255)
        }
    }
}

// MARK: - Supporting Views

struct InviteCountView: View {
    let userId: String
    @State private var inviteCount: Int = 0
    @State private var isLoading = false
    @State private var isLoadingInviteCount = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 20))
                    .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                    .frame(width: 32)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Friends Invited")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                    
                    if isLoading {
                        Text("Loading...")
                            .font(.system(size: 12))
                            .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                    } else {
                        Text("\(inviteCount) friend\(inviteCount == 1 ? "" : "s")")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(red: 127/255, green: 108/255, blue: 255/255))
                    }
                }
                
                Spacer()
            }
            .padding(.vertical, 8)
        }
        .padding(.horizontal, 16)
        .onAppear {
            loadInviteCount()
        }
    }
    
    private func loadInviteCount() {
        guard !userId.isEmpty else { return }
        isLoading = true
        Task {
            do {
                let count = try await InviteTrackingService.shared.getInviteCount(for: userId)
                await MainActor.run {
                    self.inviteCount = count
                    self.isLoading = false
                }
            } catch {
                print("⚠️ [InviteCountView] Error loading invite count: \(error)")
                await MainActor.run {
                    self.isLoading = false
                }
            }
        }
    }
}

struct DefaultAvatarView: View {
    var body: some View {
        ZStack {
            Color(red: 42/255, green: 42/255, blue: 42/255)
            Image(systemName: "person")
                .font(.system(size: 50))
                .foregroundColor(Color(red: 156/255, green: 163/255, blue: 175/255))
        }
    }
}

struct EditInfoDropdownItem: View {
    let icon: String
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(.white)
                    .frame(width: 24)
                
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                
                Spacer()
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
        }
    }
}

struct SettingsSection<Content: View>: View {
    let title: String
    let content: Content
    
    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 14))
                .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                .textCase(.uppercase)
                .tracking(0.5)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            
            VStack(spacing: 8) {
                content
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 24)
    }
}

struct SettingsItem: View {
    let icon: String
    let title: String
    var value: String? = nil
    var valueColor: Color = Color(red: 160/255, green: 160/255, blue: 160/255)
    var isDestructive: Bool = false
    let action: () -> Void
    
    // Check if icon is a custom image asset (ends with -icon) or SF Symbol
    private var isCustomIcon: Bool {
        icon.hasSuffix("-icon")
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if isCustomIcon {
                    // Set icon-specific colors
                    let iconColor: Color = {
                        if icon == "discord-icon" {
                            return Color(red: 88/255, green: 101/255, blue: 242/255) // Discord purple #5865F2
                        } else {
                            return .white // Instagram and other icons stay white
                        }
                    }()
                    
                    Image(icon)
                        .renderingMode(.template)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 20, height: 20)
                        .foregroundColor(iconColor)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundColor(isDestructive ? Color(red: 255/255, green: 107/255, blue: 107/255) : .white)
                        .frame(width: 24)
                }
                
                Text(title)
                    .font(.system(size: 16))
                    .foregroundColor(isDestructive ? Color(red: 255/255, green: 107/255, blue: 107/255) : .white)
                
                Spacer()
                
                if let value = value {
                    Text(value)
                        .font(.system(size: 14))
                        .foregroundColor(valueColor)
                        .padding(.leading, 8)
                }
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 16)
            .themedRowSurface()
        }
    }
}

struct EditTextModal: View {
    let title: String
    @Binding var text: String
    let placeholder: String
    var hint: String? = nil
    let onSave: () -> Void
    let onCancel: () -> Void
    let isUpdating: Bool
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.8)
                .ignoresSafeArea()
                .onTapGesture {
                    onCancel()
                }
            
            VStack(spacing: 20) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.bottom, 20)
                
                TextField(placeholder, text: $text)
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                    .padding()
                    .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color(red: 58/255, green: 58/255, blue: 58/255), lineWidth: 1)
                    )
                
                if let hint = hint {
                    Text(hint)
                        .font(.system(size: 14))
                        .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                        .multilineTextAlignment(.center)
                }
                
                HStack(spacing: 12) {
                    Button(action: onCancel) {
                        Text("Cancel")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(red: 58/255, green: 58/255, blue: 58/255))
                            .cornerRadius(8)
                    }
                    
                    Button(action: onSave) {
                        Text(isUpdating ? "Updating..." : "Save")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                            .cornerRadius(8)
                    }
                    .disabled(isUpdating)
                }
            }
            .padding(24)
            .background(Color(red: 26/255, green: 26/255, blue: 26/255))
            .cornerRadius(16)
            .padding(.horizontal, 20)
        }
    }
}

struct EditBioModal: View {
    @Binding var bio: String
    let onSave: () -> Void
    let onCancel: () -> Void
    let isUpdating: Bool
    
    var body: some View {
        ZStack {
            Color.black.opacity(0.8)
                .ignoresSafeArea()
                .onTapGesture {
                    onCancel()
                }
            
            VStack(spacing: 20) {
                Text("Edit Your Bio")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.bottom, 20)
                
                ZStack(alignment: .topLeading) {
                    if bio.isEmpty {
                        Text("Tell us about yourself...")
                            .font(.system(size: 16))
                            .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                    }
                    
                    TextEditor(text: $bio)
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                        .padding(4)
                        .frame(height: 100)
                        .scrollContentBackground(.hidden)
                }
                .background(Color(red: 42/255, green: 42/255, blue: 42/255))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(red: 58/255, green: 58/255, blue: 58/255), lineWidth: 1)
                )
                
                Text("Share a bit about yourself with other users")
                    .font(.system(size: 14))
                    .foregroundColor(Color(red: 160/255, green: 160/255, blue: 160/255))
                    .multilineTextAlignment(.center)
                
                HStack(spacing: 12) {
                    Button(action: onCancel) {
                        Text("Cancel")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(red: 58/255, green: 58/255, blue: 58/255))
                            .cornerRadius(8)
                    }
                    
                    Button(action: onSave) {
                        Text(isUpdating ? "Updating..." : "Save")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(red: 127/255, green: 108/255, blue: 255/255))
                            .cornerRadius(8)
                    }
                    .disabled(isUpdating)
                }
            }
            .padding(24)
            .background(Color(red: 26/255, green: 26/255, blue: 26/255))
            .cornerRadius(16)
            .padding(.horizontal, 20)
        }
    }
}

// MARK: - Sign In Sheet Wrapper

#Preview {
    SettingsMenu(onClose: {})
        .previewLayout(.sizeThatFits)
}
