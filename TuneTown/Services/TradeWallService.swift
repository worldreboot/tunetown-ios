import Foundation
import Supabase
import SwiftUI

// MARK: - Trade Wall Service
class TradeWallService {
    static let shared = TradeWallService()
    
    private init() {}
    
    func fetchTradeWallLayout(userId: String, wallWidth: CGFloat, wallHeight: CGFloat) async throws -> [PlacedItem] {
        let response: TradeWallLayout? = try? await SupabaseManager.client
            .from("trade_wall_layouts")
            .select("layout_data")
            .eq("user_id", value: userId)
            .single()
            .execute()
            .value
        
        guard let layout = response else {
            return []
        }
        
        let layoutData = layout.layoutData
        let itemsArray = layoutData.items
        
        let editorCanvasWidth = layoutData.editorCanvasWidth ?? 375
        let editorCanvasHeight = layoutData.editorCanvasHeight ?? 600
        
        let scaleX = wallWidth / editorCanvasWidth
        let scaleY = wallHeight / editorCanvasHeight
        
        // Fetch card details for card items
        let cardIds = itemsArray
            .filter { $0.type == .card && $0.cardId != nil }
            .compactMap { $0.cardId }
        
        var cardDetailsMap: [String: TradeProfileCard] = [:]
        
        if !cardIds.isEmpty {
            // Convert card IDs to proper format for query
            let cardIdValues = cardIds.map { AnyCodable($0) }
            let cards: [TradeProfileCard] = try await SupabaseManager.client
                .from("user_drops")
                .select()
                .in("id", values: cardIds)
                .eq("user_id", value: userId)
                .execute()
                .value
            
            for card in cards {
                cardDetailsMap[card.id] = card
            }
        }
        
        // Reconstruct placed items
        var placedItems: [PlacedItem] = []
        
        for savedItem in itemsArray {
            let normX = round(savedItem.x * scaleX)
            let normY = round(savedItem.y * scaleY)
            let normW = round(savedItem.width * scaleX)
            let normH = round(savedItem.height * scaleY)
            
            let baseItem = PlacedItem(
                instanceId: savedItem.instanceId,
                type: savedItem.type,
                x: normX,
                y: normY,
                width: normW,
                height: normH,
                scale: 1.0,
                rotation: savedItem.rotation,
                zIndex: savedItem.zIndex,
                card: savedItem.cardId.flatMap { cardDetailsMap[$0] },
                imageUrl: savedItem.imageUrl,
                textValue: savedItem.textValue,
                fontSize: savedItem.fontSize,
                color: savedItem.color,
                fontFamily: savedItem.fontFamily,
                backgroundColor: savedItem.backgroundColor
            )
            
            placedItems.append(baseItem)
        }
        
        return placedItems
    }
}

