import UIKit
import AppsFlyerLib

/// AppDelegate for handling app lifecycle events required by AppsFlyer and OneSignal
class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        // AppsFlyer initialization is handled in AppsFlyerService
        
        // Initialize OneSignal for push notifications
        PushNotificationService.shared.initialize(launchOptions: launchOptions)
        
        return true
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

