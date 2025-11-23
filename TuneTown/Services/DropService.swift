import Foundation
import Supabase

// MARK: - Drop Service
class DropService {
    static let shared = DropService()
    
    private init() {}
    
    func fetchUnopenedDrops(userId: String, page: Int = 1, limit: Int = 20) async throws -> [UnopenedDrop] {
        let from = (page - 1) * limit
        let to = from + limit - 1
        
        let response: [UnopenedDrop] = try await SupabaseManager.client
            .from("user_drops")
            .select()
            .eq("user_id", value: userId)
            .eq("is_opened", value: false)
            .order("dropped_at", ascending: false)
            .range(from: from, to: to)
            .execute()
            .value
        
        return response
    }
    
    func fetchOpenedDrops(userId: String, page: Int = 1, limit: Int = 20) async throws -> [OpenedDrop] {
        let from = (page - 1) * limit
        let to = from + limit - 1
        
        let response: [OpenedDrop] = try await SupabaseManager.client
            .from("user_drops")
            .select()
            .eq("user_id", value: userId)
            .eq("is_opened", value: true)
            .order("opened_at", ascending: false)
            .range(from: from, to: to)
            .execute()
            .value
        
        return response
    }
    
    func openDrop(dropId: Int, userId: String) async throws -> Drop {
        // First, update the drop to mark it as opened
        let updateData: [String: AnyCodable] = [
            "is_opened": AnyCodable(true),
            "opened_at": AnyCodable(ISO8601DateFormatter().string(from: Date()))
        ]
        
        let updatedDrop: Drop = try await SupabaseManager.client
            .from("user_drops")
            .update(updateData)
            .eq("id", value: dropId)
            .eq("user_id", value: userId)
            .select()
            .single()
            .execute()
            .value
        
        // Trigger rhythm chart generation (fire and forget)
        Task.detached {
            do {
                _ = try await SupabaseManager.client.rpc(
                    "ensure_rhythm_chart_exists",
                    params: ["p_drop_id": dropId]
                )
            } catch {
                print("Failed to generate rhythm chart: \(error)")
            }
        }
        
        return updatedDrop
    }
}

