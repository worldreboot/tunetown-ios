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
        case "rare": return gold
        case "uncommon": return silver
        default: return bronze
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
        case "rare": return "#EBD08A"  // Muted pale gold, between the title gradient's two stops
        case "uncommon": return "#E0E0E0"  // Lighter silver
        case "common": return "#E6A066"  // Lighter bronze
        default: return "#E6A066"
        }
    }
}

// MARK: - Shared rarity palette helpers

extension RarityColors {
    /// The tier's color for SwiftUI views (dots, labels, glows).
    static func swiftUIColor(for rarity: String?) -> Color {
        Color(hex: color(for: rarity ?? "common")) ?? .white
    }

    /// The tier's color for UIKit and SceneKit drawing.
    static func uiColor(for rarity: String?) -> UIColor {
        let hex = color(for: rarity ?? "common").trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard hex.count == 6, let value = UInt64(hex, radix: 16) else { return .white }
        return UIColor(
            red: CGFloat((value & 0xFF0000) >> 16) / 255,
            green: CGFloat((value & 0x00FF00) >> 8) / 255,
            blue: CGFloat(value & 0x0000FF) / 255,
            alpha: 1
        )
    }

    /// "Common", "Uncommon", "Rare" or "Epic" (legendary and the other aliases show as Epic).
    static func displayName(for rarity: String?) -> String {
        normalizeRarity(rarity).capitalized
    }

    /// How big the reveal should feel: 0 common, 1 uncommon, 2 rare, 3 epic.
    static func revealLevel(for rarity: String?) -> Int {
        switch normalizeRarity(rarity) {
        case "epic": return 3
        case "rare": return 2
        case "uncommon": return 1
        default: return 0
        }
    }
}
