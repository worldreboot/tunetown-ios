import SwiftUI
import SuperwallKit
import UIKit

@main
struct TuneTownApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Start crash reporting first so it catches crashes during SDK setup
        CrashReporting.start()

        // Room on disk for album art (the default URLCache is 512 KB memory / 10 MB disk).
        ImagePipeline.configureURLCache()

        // Configure Superwall SDK
        // API key is read from Info.plist (SuperwallAPIKey)
        if let apiKey = Bundle.main.object(forInfoDictionaryKey: "SuperwallAPIKey") as? String, !apiKey.isEmpty {
            Superwall.configure(apiKey: apiKey)
            // Its paywall and purchase moments are also recorded as our own events.
            Superwall.shared.delegate = SuperwallEventBridge.shared
            print("✅ Superwall SDK configured successfully")
        } else {
            print("⚠️ Superwall API Key not found in Info.plist. Please add 'SuperwallAPIKey' key.")
        }
        
        // Initialize AppsFlyer SDK
        AppsFlyerService.shared.initialize()

        // Redeem coin purchases that finish outside the shop (Ask to Buy, interrupted purchases).
        Task { @MainActor in
            CoinStoreService.shared.start()
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark) // Match the dark theme of the RN app
        }
        .onChange(of: scenePhase) { phase in
            // Back from the background: pick up renewals or purchases made elsewhere.
            if phase == .active {
                EventLogger.shared.appBecameActive()
                Task { await FeatureFlagService.shared.refreshIfStale() }
                Task { await SubscriptionSyncService.shared.sync() }
                // Coming back to the app: ask for a rating again if it's been a few days.
                AppReviewPrompt.requestOnReturnIfDue()
            } else if phase == .background {
                EventLogger.shared.appWentToBackground()
            }
        }
    }
}

