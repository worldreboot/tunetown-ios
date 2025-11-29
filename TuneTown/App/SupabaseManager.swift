import Foundation
import Supabase

enum SupabaseManager {
    static let url = URL(string: "https://tpytbblqqibzpxdhkyat.supabase.co")!
    
    // Using credentials from your lib/supabase.ts
    static let client = SupabaseClient(
        supabaseURL: url,
        supabaseKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRweXRiYmxxcWlienB4ZGhreWF0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NDIxNTE2MTQsImV4cCI6MjA1NzcyNzYxNH0.qES2HhYYiRYlGaeSNMXYBFiJI-_Cqz64Ck5m6VbCwa0",
        options: SupabaseClientOptions(
            auth: SupabaseClientOptions.AuthOptions(
                emitLocalSessionAsInitialSession: true
            )
        )
    )
}

