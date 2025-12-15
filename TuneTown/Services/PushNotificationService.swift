import Foundation
import OneSignalFramework
import UserNotifications

/// Service for managing push notifications via OneSignal
class PushNotificationService: NSObject, OSNotificationLifecycleListener, OSNotificationClickListener {
    static let shared = PushNotificationService()
    
    private var isInitialized = false
    
    /// Pending user ID to login after initialization (if loginUser called before init)
    private var pendingUserId: String?
    
    private override init() {
        super.init()
    }
    
    /// Initialize OneSignal with launch options
    /// Call this from AppDelegate.didFinishLaunchingWithOptions
    func initialize(launchOptions: [UIApplication.LaunchOptionsKey: Any]?) {
        guard !isInitialized else {
            print("🔔 [PushNotificationService] Already initialized")
            return
        }
        
        // Get OneSignal App ID from Info.plist
        guard let appId = Bundle.main.object(forInfoDictionaryKey: "OneSignalAppID") as? String, !appId.isEmpty else {
            print("⚠️ [PushNotificationService] OneSignalAppID not found in Info.plist")
            return
        }
        
        #if DEBUG
        // Enable verbose logging for debugging (remove in production)
        OneSignal.Debug.setLogLevel(.LL_VERBOSE)
        #endif
        
        // Initialize OneSignal with your App ID
        OneSignal.initialize(appId, withLaunchOptions: launchOptions)
        isInitialized = true
        print("✅ [PushNotificationService] OneSignal initialized with App ID: \(appId)")
        
        // NOTE: We recommend using In-App Messages to prompt for notification permission
        // instead of calling requestPermission immediately. See OneSignal docs for best practices.
        // For now, we'll defer permission request until after user authentication.
        
        // Set up foreground notification handler
        // This allows us to prevent notifications from showing while the user is actively playing
        // Using the official OneSignal iOS SDK API for foreground notifications
        OneSignal.Notifications.addForegroundLifecycleListener(self)
        
        // Set up notification click handler for deep linking
        OneSignal.Notifications.addClickListener(self)
        
        // Process any pending login that was called before initialization
        if let userId = pendingUserId {
            print("🔔 [PushNotificationService] Processing pending login for user: \(userId)")
            pendingUserId = nil
            performLogin(userId: userId)
        }
    }
    
    /// Link the device to a Supabase user ID
    /// Call this AFTER successful Supabase authentication
    /// This sets the External ID to identify users consistently across devices
    func loginUser(userId: String) {
        guard isInitialized else {
            // OneSignal not ready yet - queue the login for later
            print("🔔 [PushNotificationService] OneSignal not initialized yet - queuing login for user: \(userId)")
            pendingUserId = userId
            return
        }
        
        performLogin(userId: userId)
    }
    
    /// Actually perform the login
    /// Notification permission will be requested after ATT completes
    private func performLogin(userId: String) {
        // Link the device to the Supabase UUID
        // OneSignal will use this external_id to target notifications
        OneSignal.login(userId)
        print("🔔 [PushNotificationService] Linked device to User ID: \(userId)")
        
        // Note: Notification permission will be requested after ATT completes
        // This is handled in AppDelegate.requestATTPermissionAfterSignIn()
    }
    
    /// Request notification permission if not already determined
    /// Should be called after ATT permission is complete
    func requestNotificationPermissionIfNeeded() {
        guard isInitialized else {
            print("🔔 [PushNotificationService] Cannot request permission - OneSignal not initialized")
            return
        }
        
        // Note: We don't check OneSignal.User.onesignalId because it's assigned asynchronously
        // by OneSignal's servers and may not be available immediately after login.
        // Notification permission can be requested without being logged in.
        
        // Check current notification permission status
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                if settings.authorizationStatus == .notDetermined {
                    print("🔔 [PushNotificationService] Requesting notification permission...")
                    OneSignal.Notifications.requestPermission({ accepted in
                        print("🔔 [PushNotificationService] User accepted notifications: \(accepted)")
                    }, fallbackToSettings: false)
                } else {
                    print("🔔 [PushNotificationService] Notification permission already determined: \(settings.authorizationStatus.rawValue)")
                }
            }
        }
    }
    
    /// Unlink the device from the current user
    /// Call this on logout
    func logoutUser() {
        guard isInitialized else {
            return
        }
        
        OneSignal.logout()
        print("🔔 [PushNotificationService] Logged out user")
    }
    
    /// Get the current OneSignal user ID (for debugging)
    func getOneSignalUserId() -> String? {
        return OneSignal.User.onesignalId
    }
    
    // MARK: - OSNotificationLifecycleListener
    
    /// Called when a notification is about to be displayed while app is in foreground
    func onWillDisplay(event: OSNotificationWillDisplayEvent) {
        // Check if user is actively playing a game
        if GameState.shared.isPlaying {
            // Prevent notification from showing while playing
            event.preventDefault()
            print("🔔 [PushNotificationService] Suppressed notification while game is active")
        } else {
            // Allow notification to display normally
            // Don't call preventDefault() - notification will display automatically
            print("🔔 [PushNotificationService] Allowing notification to display")
        }
    }
    
    // MARK: - OSNotificationClickListener
    
    /// Called when a notification is clicked/tapped
    func onClick(event: OSNotificationClickEvent) {
        let notification = event.notification
        
        // Handle deep linking based on notification data
        if let additionalData = notification.additionalData {
            print("🔔 [PushNotificationService] Notification clicked with data: \(additionalData)")
            
            // Handle drop_id for opening specific drops
            if let dropId = additionalData["drop_id"] as? Int {
                // Post notification to open drop
                NotificationCenter.default.post(
                    name: NSNotification.Name("OpenDrop"),
                    object: nil,
                    userInfo: ["drop_id": dropId]
                )
            }
        }
    }
}
