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
    }
    
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        AppDelegate.orientationLock
    }

    static func setOrientationLock(_ mask: UIInterfaceOrientationMask) {
        orientationLock = mask
        refreshSupportedInterfaceOrientations()
        requestSceneGeometry(mask)
    }

    private static func refreshSupportedInterfaceOrientations() {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .compactMap(\.rootViewController)
            .forEach { controller in
                controller.setNeedsUpdateOfSupportedInterfaceOrientations()
                controller.presentedViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
    }

    private static func requestSceneGeometry(_ mask: UIInterfaceOrientationMask) {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
            .forEach { scene in
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
                    print("⚠️ [AppDelegate] Orientation update failed: \(error.localizedDescription)")
                }
            }
    }

    /// Initialize OneSignal after ATT request is complete
    /// This ensures permission dialogs don't conflict
    func initializeOneSignalIfNeeded() {
        guard !AppDelegate.hasInitializedOneSignal else {
            return
        }
        
        AppDelegate.hasInitializedOneSignal = true
        
        print("🔔 [AppDelegate] Initializing OneSignal after ATT...")
        PushNotificationService.shared.initialize(launchOptions: storedLaunchOptions)
    }
    
    // Handle deep linking for AppsFlyer
    func application(_ application: UIApplication, open url: URL, sourceApplication: String?, annotation: Any) -> Bool {
        AppsFlyerLib.shared().handleOpen(url, sourceApplication: sourceApplication, withAnnotation: annotation)
        return true
    }
    
    // Handle universal links for AppsFlyer
    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        AppsFlyerLib.shared().continue(userActivity, restorationHandler: nil)
        return true
    }
}
