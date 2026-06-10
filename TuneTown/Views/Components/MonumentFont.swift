import SwiftUI

extension Font {
    /// Resolved once on first use. `monumentExtended(size:)` is called from view
    /// bodies that can re-evaluate every frame, so probing UIFont names per call
    /// is wasted work. nil means no Monument font is installed.
    private static let monumentExtendedFontName: String? = {
        let fontNames = [
            "MonumentExtended-Regular",
            "MonumentExtended",
            "monument-extended",
            "Monument Extended",
            "Monument Extended Regular"
        ]
        
        for fontName in fontNames {
            if UIFont(name: fontName, size: 12) != nil {
                return fontName
            }
        }
        
        // If not found, try to find any font with "monument" in the name
        for family in UIFont.familyNames {
            if family.lowercased().contains("monument") {
                for name in UIFont.fontNames(forFamilyName: family) {
                    if UIFont(name: name, size: 12) != nil {
                        return name
                    }
                }
            }
        }
        return nil
    }()
    
    private static var monumentFontCache: [CGFloat: Font] = [:]
    private static let monumentFontCacheLock = NSLock()
    
    /// Monument Extended font - matches the React Native "MonumentExtended" font
    static func monumentExtended(size: CGFloat) -> Font {
        monumentFontCacheLock.lock()
        defer { monumentFontCacheLock.unlock() }
        
        if let cached = monumentFontCache[size] {
            return cached
        }
        
        let font: Font
        if let name = monumentExtendedFontName, let uiFont = UIFont(name: name, size: size) {
            font = Font(uiFont)
        } else {
            font = .system(size: size, weight: .bold)
        }
        monumentFontCache[size] = font
        return font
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
