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
            let predeterminedUserDropId: Int?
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
                case predeterminedUserDropId = "predetermined_user_drop_id"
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
                predetermined_user_drop_id,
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
                    predeterminedUserDropId: purchaseResponse.predeterminedUserDropId,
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
                        predeterminedUserDropId: purchaseResponse.predeterminedUserDropId,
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

    func syncDiscography(
        artistName: String,
        artistSpotifyId: String?,
        artistDeezerId: String?,
        forceRefresh: Bool = false
    ) async throws {
        let rawDeezerId = artistDeezerId?.replacingOccurrences(of: "deezer_", with: "")
        let artistId = artistSpotifyId
            ?? rawDeezerId.map { "deezer_\($0)" }
            ?? artistName

        let requestBody: [String: AnyCodable] = [
            "artistId": AnyCodable(artistId),
            "artistName": AnyCodable(artistName),
            "force": AnyCodable(forceRefresh)
        ]
        
        print("🔄 Invoking new-discography-cache Edge Function for artist: \(artistName), artist ID: \(artistId)")
        
        do {
            try await EdgeFunctionClient.callVoid(
                "new-discography-cache",
                body: requestBody
            )
            print("✅ new-discography-cache Edge Function completed successfully")
        } catch {
            print("❌ new-discography-cache Edge Function failed: \(error)")
            throw error
        }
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

    /// Deals the face-down cards for one crate in this purchase. Which cards they are stays on the
    /// server until `pickCard`. Status is "dealt", "processing" (artist still syncing) or "failed".
    func dealCrate(purchaseId: Int) async throws -> CrateOpenResponse {
        try await EdgeFunctionClient.call(
            "crate-deal",
            body: CrateOpenRequest(purchaseId: purchaseId)
        )
    }

    /// Keeps the face-down card at `index` and opens the crate. Status "opened" returns every card
    /// face up in dealt order, the kept one marked `isDrop`. With `guess` (the drop guess is on) the
    /// server may instead answer "guessing": the player names the song to set the card's rarity.
    func pickCard(dealId: Int, index: Int, guess: Bool) async throws -> CratePickResponse {
        try await EdgeFunctionClient.call(
            "crate-pick",
            body: CratePickRequest(dealId: dealId, index: index, guess: guess ? true : nil)
        )
    }

    /// Uncovers one fact ("year", "album" or "bpm") about a face-down card of a dealt crate. The
    /// server decides what it costs and never says which song the card is.
    func peekCard(dealId: Int, index: Int, attribute: String) async throws -> CratePeekResponse {
        try await EdgeFunctionClient.call(
            "crate-peek",
            body: CratePeekRequest(dealId: dealId, index: index, attribute: attribute)
        )
    }

    func crateOpenStatus(purchaseId: Int) async throws -> CrateOpenResponse {
        try await EdgeFunctionClient.call(
            "crate-open-status",
            body: CrateOpenRequest(purchaseId: purchaseId)
        )
    }

    /// The chance of each rarity per drop for an artist's crate, from the same drop table the server
    /// rolls on. Rows come back with chances that add up to 1, and none while the artist's
    /// discography is still being prepared.
    ///
    /// Asks by artist, not crate row: crates on the purchase screen come from the artist search,
    /// which has no crate row yet (its `id` is the Deezer artist ID).
    /// `artistId` is `ArtistCrate.artistSpotifyId`: a Spotify ID, a Deezer ID or "deezer_<id>".
    func fetchArtistOdds(artistId: String) async throws -> [CrateRarityOdds] {
        let rows: [CrateRarityOdds] = try await SupabaseManager.client
            .rpc("get_artist_odds", params: ["p_artist_id": AnyCodable(artistId)])
            .execute()
            .value
        // Drop tables use their own rarity names (e.g. "legendary"). Fold them into the four tiers
        // the cards show, so the odds read "Epic" like the card does, summing any that share a tier.
        let order = ["common", "uncommon", "rare", "epic"]
        var chanceByTier: [String: Double] = [:]
        for row in rows {
            chanceByTier[normalizeRarity(row.rarity), default: 0] += row.chance
        }
        return chanceByTier
            .map { CrateRarityOdds(rarity: $0.key, chance: $0.value) }
            .sorted { (order.firstIndex(of: $0.rarity) ?? 99) < (order.firstIndex(of: $1.rarity) ?? 99) }
    }
}

struct CrateRarityOdds: Decodable, Identifiable {
    let rarity: String
    let chance: Double

    var id: String { rarity }
}
