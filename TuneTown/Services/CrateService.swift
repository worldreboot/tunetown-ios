import Foundation
import Supabase

// MARK: - Crate Service
class CrateService {
    static let shared = CrateService()
    
    private init() {}
    
    func fetchPurchasedCrates(userId: String) async throws -> [PurchasedCrate] {
        // Note: Supabase Swift SDK may need different syntax for nested selects
        // This is a simplified version - may need adjustment based on actual SDK capabilities
        struct CratePurchaseResponse: Codable {
            let id: Int
            let crateId: Int
            let quantity: Int
            let remainingQuantity: Int?
            let pricePaid: Int
            let purchasedAt: String
            let artistImageUrl: String?
            let dropPoolGeneratedAt: String?
            let predeterminedDropData: PredeterminedDropData?
            let dropPoolData: [CrateDrop]?
            let isOpened: Bool
            let openedAt: String?
            let artistCrates: ArtistCrateInfo?
            
            enum CodingKeys: String, CodingKey {
                case id
                case crateId = "crate_id"
                case quantity
                case remainingQuantity = "remaining_quantity"
                case pricePaid = "price_paid"
                case purchasedAt = "purchased_at"
                case artistImageUrl = "artist_image_url"
                case dropPoolGeneratedAt = "drop_pool_generated_at"
                case predeterminedDropData = "predetermined_drop_data"
                case dropPoolData = "drop_pool_data"
                case isOpened = "is_opened"
                case openedAt = "opened_at"
                case artistCrates = "artist_crates"
            }
        }
        
        let response: [CratePurchaseResponse] = try await SupabaseManager.client
            .from("crate_purchases")
            .select()
            .eq("user_id", value: userId)
            .order("purchased_at", ascending: false)
            .execute()
            .value
        
        // Transform to UI model
        var purchasedCrates: [PurchasedCrate] = []
        
        for purchaseResponse in response {
            let remaining = max(
                purchaseResponse.remainingQuantity ?? purchaseResponse.quantity,
                0
            )
            
            if remaining <= 0 {
                continue
            }
            
            let dropPool = purchaseResponse.dropPoolData ?? []
            let predetermined = purchaseResponse.predeterminedDropData
            
            let artistName = purchaseResponse.artistCrates?.artistName ?? "Unknown Artist"
            
            // For purchases with quantity = 1
            if purchaseResponse.quantity == 1 {
                let crate = PurchasedCrate(
                    id: "\(purchaseResponse.id)",
                    originalPurchaseId: purchaseResponse.id,
                    crateId: purchaseResponse.crateId,
                    artistName: artistName,
                    artistImage: purchaseResponse.artistImageUrl,
                    pricePaid: purchaseResponse.pricePaid,
                    quantity: 1,
                    purchasedAt: purchaseResponse.purchasedAt,
                    unboxedQuantity: 0,
                    dropPoolGeneratedAt: purchaseResponse.dropPoolGeneratedAt,
                    isOpened: purchaseResponse.isOpened,
                    openedAt: purchaseResponse.openedAt,
                    predeterminedDrop: predetermined,
                    dropPool: dropPool
                )
                purchasedCrates.append(crate)
            } else {
                // For purchases with quantity > 1, create individual crates
                for i in 0..<remaining {
                    let crateId = "\(purchaseResponse.id)_\(i)"
                    let crate = PurchasedCrate(
                        id: crateId,
                        originalPurchaseId: purchaseResponse.id,
                        crateId: purchaseResponse.crateId,
                        artistName: artistName,
                        artistImage: purchaseResponse.artistImageUrl,
                        pricePaid: purchaseResponse.pricePaid,
                        quantity: 1,
                        purchasedAt: purchaseResponse.purchasedAt,
                        unboxedQuantity: 0,
                        dropPoolGeneratedAt: purchaseResponse.dropPoolGeneratedAt,
                        isOpened: purchaseResponse.isOpened,
                        openedAt: purchaseResponse.openedAt,
                        predeterminedDrop: predetermined,
                        dropPool: dropPool
                    )
                    purchasedCrates.append(crate)
                }
            }
        }
        
        return purchasedCrates
    }
    
    func getOrCreateArtistCrate(
        artistSpotifyId: String,
        artistName: String,
        price: Int,
        dropCount: Int,
        artistImageUrl: String?
    ) async throws -> GetOrCreateCrateResponse {
        let params: [String: Any] = [
            "p_artist_spotify_id": artistSpotifyId,
            "p_artist_name": artistName,
            "p_price": price,
            "p_drop_count": dropCount,
            "p_artist_image_url": artistImageUrl as Any
        ]
        
        let response: GetOrCreateCrateResponse = try await SupabaseManager.client
            .rpc("get_or_create_artist_crate", params: params)
            .execute()
            .value
        
        return response
    }
    
    func purchaseArtistCrate(
        crateId: Int,
        quantity: Int,
        artistImageUrl: String?
    ) async throws -> PurchaseCrateResponse {
        let params: [String: Any] = [
            "p_crate_id": crateId,
            "p_quantity": quantity,
            "p_artist_image_url": artistImageUrl as Any
        ]
        
        let response: PurchaseCrateResponse = try await SupabaseManager.client
            .rpc("purchase_artist_crate", params: params)
            .execute()
            .value
        
        return response
    }
    
    func prepareCrateDrop(purchaseId: Int, crateId: Int) async throws -> PrepareCrateDropResponse {
        let params: [String: Any] = [
            "p_purchase_id": purchaseId,
            "p_crate_id": crateId
        ]
        
        let response: PrepareCrateDropResponse = try await SupabaseManager.client
            .rpc("prepare_crate_drop", params: params)
            .execute()
            .value
        
        return response
    }
    
    func finalizeCrateUnbox(purchaseId: Int, crateId: Int) async throws -> FinalizeCrateUnboxResponse {
        let params: [String: Any] = [
            "p_purchase_id": purchaseId,
            "p_crate_id": crateId
        ]
        
        let response: FinalizeCrateUnboxResponse = try await SupabaseManager.client
            .rpc("finalize_crate_unbox", params: params)
            .execute()
            .value
        
        return response
    }
}

