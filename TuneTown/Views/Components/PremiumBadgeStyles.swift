import SwiftUI
import Foundation

// Premium craft badge visual configuration
struct PremiumBadgeVisual {
    let backgroundColor: String
    let borderColor: String
    let gradient: [String]
    let glowColor: String
    let textColor: String
}

struct PremiumBadgeStyles {
    static let craft1 = PremiumBadgeVisual(
        backgroundColor: "#F8E38A",
        borderColor: "#B68B00",
        gradient: ["#FFF3B0", "#E9C46A"],
        glowColor: "rgba(255, 223, 87, 0.85)",
        textColor: "#1F1B00"
    )
    
    static let craft2 = PremiumBadgeVisual(
        backgroundColor: "#E3E3E8",
        borderColor: "#8F8F93",
        gradient: ["#F2F2F5", "#C5C6CC"],
        glowColor: "rgba(220, 220, 230, 0.85)",
        textColor: "#1F1F1F"
    )
    
    static let craft3 = PremiumBadgeVisual(
        backgroundColor: "#D9A171",
        borderColor: "#8C501F",
        gradient: ["#F6C28B", "#D9985F"],
        glowColor: "rgba(217, 161, 113, 0.7)",
        textColor: "#1F0E00"
    )
    
    static func style(for craftNumber: Int) -> PremiumBadgeVisual? {
        switch craftNumber {
        case 1: return craft1
        case 2: return craft2
        case 3: return craft3
        default: return nil
        }
    }
}

// Fallback border colors for rarity tiers
struct RarityBorderColors {
    static let gold = "#FFD700"
    static let silver = "#C0C0C0"
    static let bronze = "#CD7F32"
    static let epic = "#9400D3"
    
    static func color(for rarity: String) -> String {
        let normalized = normalizeRarity(rarity)
        switch normalized {
        case "epic": return epic
        case "rare", "silver": return silver
        case "bronze": return bronze
        default: return gold
        }
    }
}

// Rarity-based background colors
struct RarityBackgroundColors {
    static let epic = "#000000"      // Pure black
    static let gold = "#1A1508"      // Deep gold-tinted black
    static let silver = "#0A0A0F"    // Cool silver-tinted black
    static let bronze = "#1A0F08"    // Warm bronze-tinted black
    
    static func color(for rarity: String) -> String {
        let normalized = normalizeRarity(rarity)
        switch normalized {
        case "epic": return epic
        case "rare", "silver": return silver
        case "bronze": return bronze
        default: return gold
        }
    }
}

// Helper function to normalize rarity (using existing function from UserCard.swift)
private func normalizeRarity(_ rarity: String?) -> String {
    guard let rarity = rarity else { return "common" }
    let lowerRarity = rarity.lowercased().trimmingCharacters(in: .whitespaces)
    
    switch lowerRarity {
    case "epic", "shiny_epic", "holo", "secret", "legendary", "gold":
        return "epic"
    case "rare", "silver":
        return "rare"
    case "uncommon":
        return "uncommon"
    case "common", "bronze":
        return "common"
    default:
        return "common"
    }
}

