import SwiftUI
import SuperwallKit
import UIKit

@main
struct TuneTownApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    init() {
        // Configure Superwall SDK
        // API key is read from secure configuration (xcconfig)
        Superwall.configure(apiKey: Config.superwallAPIKey)
        print("✅ Superwall SDK configured successfully")
        
        // Initialize AppsFlyer SDK
        AppsFlyerService.shared.initialize()
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark) // Match the dark theme of the RN app
        }
    }
}

