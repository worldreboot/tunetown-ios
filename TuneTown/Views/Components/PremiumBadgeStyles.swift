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
    
    // Epic-specific premium badge style (White/Silver theme)
    static let epic = PremiumBadgeVisual(
        backgroundColor: "#FFFFFF",
        borderColor: "#E0E0E0",
        gradient: ["#FFFFFF", "#F5F5F5"],
        glowColor: "rgba(255, 255, 255, 0.85)",
        textColor: "#000000"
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
    static let epic = "#FFFFFF" // White for Epic
    
    static func color(for rarity: String) -> String {
        let normalized = normalizeRarity(rarity)
        switch normalized {
        case "epic": return epic
        case "rare": return gold  // Rare should be gold
        case "uncommon": return silver  // Uncommon should be silver
        case "common": return bronze  // Common should be bronze
        case "bronze": return bronze
        case "silver": return silver
        default: return bronze  // Default to bronze instead of gold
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

// Rarity-based text colors for title and artist
struct RarityTextColors {
    static let gold = "#FFD700"      // Gold
    static let silver = "#C0C0C0"    // Silver
    static let bronze = "#CD7F32"    // Bronze
    static let epic = "#FFFFFF"      // White for epic
    
    static func titleColor(for rarity: String) -> String {
        let normalized = normalizeRarity(rarity)
        switch normalized {
        case "epic": return epic
        case "rare": return gold
        case "uncommon": return silver
        case "common": return bronze
        default: return bronze
        }
    }
    
    static func artistColor(for rarity: String) -> String {
        let normalized = normalizeRarity(rarity)
        switch normalized {
        case "epic": return "#FFFFFF"  // White for artist
        case "rare": return "#FFED4E"  // Lighter gold
        case "uncommon": return "#E0E0E0"  // Lighter silver
        case "common": return "#E6A066"  // Lighter bronze
        default: return "#E6A066"
        }
    }
}

