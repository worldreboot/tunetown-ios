import SwiftUI

extension Font {
    /// Monument Extended font - matches the React Native "MonumentExtended" font
    static func monumentExtended(size: CGFloat) -> Font {
        // Try different possible font names
        let fontNames = [
            "MonumentExtended-Regular",
            "MonumentExtended",
            "monument-extended",
            "Monument Extended",
            "MonumentExtended-Regular",
            "Monument Extended Regular"
        ]
        
        for fontName in fontNames {
            if let font = UIFont(name: fontName, size: size) {
                return Font(font)
            }
        }
        
        // If not found, try to find any font with "monument" in the name
        for family in UIFont.familyNames {
            if family.lowercased().contains("monument") {
                for name in UIFont.fontNames(forFamilyName: family) {
                    if let font = UIFont(name: name, size: size) {
                        return Font(font)
                    }
                }
            }
        }
        return .system(size: size, weight: .bold)
    }
    
    /// Monument Extended font with custom weight (if available)
    static func monumentExtended(size: CGFloat, weight: Font.Weight) -> Font {
        let fontName: String
        switch weight {
        case .bold, .heavy, .black:
            fontName = "MonumentExtended-Bold"
        case .medium, .semibold:
            fontName = "MonumentExtended-Medium"
        default:
            fontName = "MonumentExtended-Regular"
        }
        
        if let font = UIFont(name: fontName, size: size) {
            return Font(font)
        } else {
            // Fallback to regular if weight variant not found
            return monumentExtended(size: size)
        }
    }

    static func pokemonCardTitle(size: CGFloat) -> Font {
        uiFont(
            named: ["GillSans-SemiBold", "GillSans-Bold", "GillSans"],
            size: size,
            fallbackWeight: .semibold
        )
    }

    static func pokemonCardBody(size: CGFloat) -> Font {
        uiFont(
            named: ["GillSans", "GillSans-Light"],
            size: size,
            fallbackWeight: .regular
        )
    }

    private static func uiFont(named names: [String], size: CGFloat, fallbackWeight: Font.Weight) -> Font {
        for name in names {
            if let font = UIFont(name: name, size: size) {
                return Font(font)
            }
        }

        return .system(size: size, weight: fallbackWeight, design: .serif)
    }
}

extension View {
    func blackTextOutline(width: CGFloat = 1) -> some View {
        self
            .shadow(color: .black, radius: 0, x: -width, y: -width)
            .shadow(color: .black, radius: 0, x: 0, y: -width)
            .shadow(color: .black, radius: 0, x: width, y: -width)
            .shadow(color: .black, radius: 0, x: -width, y: 0)
            .shadow(color: .black, radius: 0, x: width, y: 0)
            .shadow(color: .black, radius: 0, x: -width, y: width)
            .shadow(color: .black, radius: 0, x: 0, y: width)
            .shadow(color: .black, radius: 0, x: width, y: width)
    }
}

extension String {
    var cardFlavorParagraphText: String {
        replacingOccurrences(
            of: #"([.!?])\s*"#,
            with: "$1 ",
            options: .regularExpression
        )
        .replacingOccurrences(
            of: #"\s+"#,
            with: " ",
            options: .regularExpression
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Helper to list available fonts (for debugging)
extension UIFont {
    static func listAvailableFonts() {
        print("=== Available Fonts ===")
        for family in UIFont.familyNames.sorted() {
            print("Family: \(family)")
            for name in UIFont.fontNames(forFamilyName: family) {
                if name.lowercased().contains("monument") {
                    print("  - \(name)")
                }
            }
        }
    }
}
