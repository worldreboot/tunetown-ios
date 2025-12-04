import Foundation
import Supabase

enum SupabaseManager {
    // Load from secure configuration (xcconfig) instead of hardcoded values
    static let url = Config.supabaseURL
    
    static let client = SupabaseClient(
        supabaseURL: url,
        supabaseKey: Config.supabaseAnonKey,
        options: SupabaseClientOptions(
            auth: SupabaseClientOptions.AuthOptions(
                emitLocalSessionAsInitialSession: true
            )
        )
    )
}

