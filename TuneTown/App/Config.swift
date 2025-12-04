import Foundation

/// Secure configuration manager that reads values from build settings (xcconfig)
/// All sensitive keys should be loaded from xcconfig files, not hardcoded
enum Config {
    /// Reads a value from build settings, environment variables, or Info.plist
    /// Priority: Environment variable > Build setting > Info.plist > Default
    private static func getValue(for key: String, infoPlistKey: String? = nil, defaultValue: String? = nil) -> String {
        // First try environment variable (set at build time)
        if let envValue = ProcessInfo.processInfo.environment[key], !envValue.isEmpty {
            return envValue
        }
        
        // Then try Info.plist (can be set via xcconfig or directly)
        let plistKey = infoPlistKey ?? key
        if let plistValue = Bundle.main.object(forInfoDictionaryKey: plistKey) as? String, !plistValue.isEmpty {
            return plistValue
        }
        
        // Use default if provided
        if let defaultValue = defaultValue {
            #if DEBUG
            print("⚠️ [Config] Missing key '\(key)', using default value")
            #endif
            return defaultValue
        }
        
        fatalError("❌ [Config] Missing required configuration key: \(key). Set it via environment variable or xcconfig.")
    }
    
    // MARK: - Supabase Configuration
    
    static var supabaseURL: URL {
        // Use hardcoded URL (not sensitive, just infrastructure)
        return URL(string: "https://tpytbblqqibzpxdhkyat.supabase.co")!
    }
    
    static var supabaseAnonKey: String {
        return getValue(for: "SUPABASE_ANON_KEY", infoPlistKey: "SUPABASE_ANON_KEY")
    }
    
    // MARK: - Third-party API Keys
    
    static var superwallAPIKey: String {
        return getValue(for: "SUPERWALL_API_KEY", infoPlistKey: "SuperwallAPIKey")
    }
    
    static var appsFlyerDevKey: String {
        return getValue(for: "APPSFLYER_DEV_KEY", infoPlistKey: "APPSFLYER_DEV_KEY")
    }
    
    static var appsFlyerAppID: String {
        // Non-sensitive, can be in Info.plist
        return Bundle.main.object(forInfoDictionaryKey: "APPSFLYER_APP_ID") as? String ?? "6745362633"
    }
    
    static var appsFlyerOneLinkID: String? {
        let value = Bundle.main.object(forInfoDictionaryKey: "APPSFLYER_ONELINK_ID") as? String
        return value?.isEmpty == false ? value : nil
    }
    
    static var facebookAppID: String {
        // Non-sensitive, can be in Info.plist
        return Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String ?? "1485301689206633"
    }
    
    // MARK: - Build Configuration
    
    static var isDebug: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
    
    static var isRelease: Bool {
        return !isDebug
    }
}

