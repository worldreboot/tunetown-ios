import SwiftUI
import SuperwallKit
import UIKit

@main
struct TuneTownApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    init() {
        // Room on disk for album art (the default URLCache is 512 KB memory / 10 MB disk).
        ImagePipeline.configureURLCache()

        // Configure Superwall SDK
        // API key is read from Info.plist (SuperwallAPIKey)
        if let apiKey = Bundle.main.object(forInfoDictionaryKey: "SuperwallAPIKey") as? String, !apiKey.isEmpty {
            Superwall.configure(apiKey: apiKey)
            print("✅ Superwall SDK configured successfully")
        } else {
            print("⚠️ Superwall API Key not found in Info.plist. Please add 'SuperwallAPIKey' key.")
        }
        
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

