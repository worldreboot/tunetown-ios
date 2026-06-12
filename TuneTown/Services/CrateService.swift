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
            .select("""
                id, crate_id, quantity, remaining_quantity, price_paid, purchased_at,
                artist_image_url, drop_pool_generated_at, predetermined_drop_data,
                drop_pool_data, is_opened, opened_at,
                artist_crates (
                    artist_name, artist_spotify_id
                )
            """)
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
            let artistSpotifyId = purchaseResponse.artistCrates?.artistSpotifyId
            
            // For purchases with quantity = 1
            if purchaseResponse.quantity == 1 {
                let crate = PurchasedCrate(
                    id: "\(purchaseResponse.id)",
                    originalPurchaseId: purchaseResponse.id,
                    crateId: purchaseResponse.crateId,
                    artistName: artistName,
                    artistSpotifyId: artistSpotifyId,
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
                        artistSpotifyId: artistSpotifyId,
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
        var params: [String: AnyCodable] = [
            "p_artist_spotify_id": AnyCodable(artistSpotifyId),
            "p_artist_name": AnyCodable(artistName),
            "p_price": AnyCodable(price),
            "p_drop_count": AnyCodable(dropCount)
        ]
        if let imageUrl = artistImageUrl {
            params["p_artist_image_url"] = AnyCodable(imageUrl)
        }
        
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
        var params: [String: AnyCodable] = [
            "p_crate_id": AnyCodable(crateId),
            "p_quantity": AnyCodable(quantity)
        ]
        if let imageUrl = artistImageUrl {
            params["p_artist_image_url"] = AnyCodable(imageUrl)
        }
        
        let response: PurchaseCrateResponse = try await SupabaseManager.client
            .rpc("purchase_artist_crate", params: params)
            .execute()
            .value
        
        return response
    }

    func purchaseCrate(crate: ArtistCrate, quantity: Int) async throws -> CratePurchaseFacadeResponse {
        let request = CratePurchaseFacadeRequest(
            provider: crate.provider ?? "deezer",
            providerArtistId: crate.providerArtistId ?? crate.artistSpotifyId,
            artistName: crate.artistName,
            imageUrl: crate.imageUrl,
            quantity: quantity,
            price: crate.price,
            dropCount: crate.dropCount
        )

        let response: CratePurchaseFacadeResponse = try await EdgeFunctionClient.call(
            "crate-purchase",
            body: request
        )

        guard response.status == "purchased" else {
            throw NSError(
                domain: "CrateService",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: response.message ?? response.code ?? "Purchase failed"]
            )
        }

        return response
    }
    
    func prepareCrateDrop(purchaseId: Int, crateId: Int) async throws -> PrepareCrateDropResponse {
        let params: [String: AnyCodable] = [
            "p_purchase_id": AnyCodable(purchaseId),
            "p_crate_id": AnyCodable(crateId)
        ]
        
        let response: PrepareCrateDropResponse = try await SupabaseManager.client
            .rpc("prepare_crate_drop", params: params)
            .execute()
            .value
        
        return response
    }
    
    func finalizeCrateUnbox(purchaseId: Int, crateId: Int) async throws -> FinalizeCrateUnboxResponse {
        // Note: finalize_crate_unbox only takes p_purchase_id, not p_crate_id
        let params: [String: AnyCodable] = [
            "p_purchase_id": AnyCodable(purchaseId)
        ]
        
        let response: FinalizeCrateUnboxResponse = try await SupabaseManager.client
            .rpc("finalize_crate_unbox", params: params)
            .execute()
            .value
        
        return response
    }
    
    func syncDiscography(
        artistName: String,
        artistSpotifyId: String?,
        artistDeezerId: String?,
        forceRefresh: Bool = false
    ) async throws {
        var requestBody: [String: AnyCodable] = [
            "artistName": AnyCodable(artistName),
            "cacheKey": AnyCodable(artistSpotifyId ?? artistName),
            "identifier": AnyCodable(artistSpotifyId ?? artistName),
            "forceRefresh": AnyCodable(forceRefresh)
        ]
        
        if let deezerId = artistDeezerId {
             // Convert to Int if possible, as backend might expect number
            if let intId = Int(deezerId) {
                requestBody["artistId"] = AnyCodable(intId)
            } else {
                requestBody["artistId"] = AnyCodable(deezerId)
            }
        }
        
        // COMMENTED OUT: discography-cache Edge Function call
        // print("🔄 Invoking discography-cache Edge Function for artist: \(artistName), Deezer ID: \(artistDeezerId ?? "nil"), Spotify ID: \(artistSpotifyId ?? "nil")")
        // print("📦 Request body: \(requestBody)")
        //
        // // Supabase Functions invoke wrapper
        // // Note: functions.invoke returns Void, not a response object
        // do {
        //     try await SupabaseManager.client.functions.invoke(
        //         "discography-cache",
        //         options: FunctionInvokeOptions(
        //             body: requestBody
        //         )
        //     )
        //     print("✅ discography-cache Edge Function completed successfully")
        // } catch {
        //     print("❌ discography-cache Edge Function failed: \(error)")
        //     throw error
        // }
    }

    func isCrateReady(crateId: Int) async throws -> Bool {
        let params: [String: AnyCodable] = [
            "p_crate_id": AnyCodable(crateId)
        ]
        
        let response: Bool = try await SupabaseManager.client
            .rpc("is_crate_ready", params: params)
            .execute()
            .value
        
        return response
    }
    
    func openLootbox(
        userId: String,
        artistId: String,
        packSize: Int,
        purchaseId: Int,
        crateId: Int
    ) async throws -> OpenLootboxResponse {
        // Note: open_lootbox_v3 only accepts 3 parameters:
        // - p_purchase_id: The purchase ID
        // - p_crate_id: The crate ID
        // - p_artist_id: The artist ID (Deezer ID)
        // The function gets user_id from auth.uid() internally
        // and derives pack_size from the crate's drop_count
        
        let params: [String: AnyCodable] = [
            "p_purchase_id": AnyCodable(purchaseId),
            "p_crate_id": AnyCodable(crateId),
            "p_artist_id": AnyCodable(artistId)
        ]
        
        print("🔍 Calling open_lootbox_v3 with params: purchaseId=\(purchaseId), crateId=\(crateId), artistId=\(artistId)")
        
        // open_lootbox_v3 returns a table, so we get an array and take the first element
        let response: [OpenLootboxResponse] = try await SupabaseManager.client
            .rpc("open_lootbox_v3", params: params)
            .execute()
            .value
        
        guard let firstResult = response.first else {
            throw NSError(domain: "CrateService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No result returned from open_lootbox_v3"])
        }
        
        // Log decoded response for debugging
        print("🔍 Decoded response - cards count: \(firstResult.cards?.count ?? 0)")
        if let cards = firstResult.cards {
            print("🔍 cards_payload decoded successfully with \(cards.count) items")
        } else {
            print("⚠️ cards_payload is nil in decoded response")
        }
        
        return firstResult
    }

    func openCrate(purchaseId: Int) async throws -> CrateOpenResponse {
        try await EdgeFunctionClient.call(
            "crate-open",
            body: CrateOpenRequest(purchaseId: purchaseId)
        )
    }

    func crateOpenStatus(purchaseId: Int) async throws -> CrateOpenResponse {
        try await EdgeFunctionClient.call(
            "crate-open-status",
            body: CrateOpenRequest(purchaseId: purchaseId)
        )
    }
}
