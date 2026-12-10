import SwiftUI

/// How the app's chrome (tab bar, settings panel) is drawn.
///
/// `classic` is the flat dark look every build has had. `liquidGlass` uses Apple's Liquid Glass
/// material, which only exists on iOS 26 and later, so the choice is only offered there and an
/// older phone always resolves to `classic` whatever is stored.
enum AppTheme: String {
    case classic
    case liquidGlass

    /// UserDefaults key the player's choice is stored under (read with `@AppStorage`).
    static let storageKey = "app.theme"

    /// Whether this phone can draw Liquid Glass at all.
    static var isLiquidGlassSupported: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }

    /// The theme to draw for a stored value: Liquid Glass falls back to classic where unsupported.
    static func resolve(_ rawValue: String) -> AppTheme {
        guard isLiquidGlassSupported, let theme = AppTheme(rawValue: rawValue) else { return .classic }
        return theme
    }
}

// MARK: - Themed surfaces

/// Background for a floating bar or panel: Liquid Glass in the glass theme, a flat colour otherwise.
/// The background ignores the safe area so a panel pinned to a screen edge reaches that edge.
private struct ThemedChromeBackground<S: Shape>: ViewModifier {
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue
    let shape: S
    let classicColor: Color
    let interactive: Bool
    let ignoresSafeArea: Bool

    func body(content: Content) -> some View {
        content.background {
            if ignoresSafeArea {
                surface.ignoresSafeArea()
            } else {
                surface
            }
        }
    }

    @ViewBuilder
    private var surface: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), AppTheme.resolve(themeRaw) == .liquidGlass {
            Color.clear.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            shape.fill(classicColor)
        }
        #else
        shape.fill(classicColor)
        #endif
    }
}

/// Fill for a row that sits on a themed panel. On glass it is a faint tint rather than a second
/// layer of glass, which Apple advises against stacking.
private struct ThemedRowSurface: ViewModifier {
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue
    let cornerRadius: CGFloat
    let classicColor: Color

    func body(content: Content) -> some View {
        content
            .background(AppTheme.resolve(themeRaw) == .liquidGlass ? Color.white.opacity(0.1) : classicColor)
            .cornerRadius(cornerRadius)
    }
}

extension View {
    /// Draws the themed bar/panel background behind this view.
    func themedChromeBackground<S: Shape>(
        in shape: S,
        classicColor: Color,
        interactive: Bool = false,
        ignoresSafeArea: Bool = false
    ) -> some View {
        modifier(ThemedChromeBackground(
            shape: shape,
            classicColor: classicColor,
            interactive: interactive,
            ignoresSafeArea: ignoresSafeArea
        ))
    }

    /// Draws the themed fill for a settings-style row.
    func themedRowSurface(
        cornerRadius: CGFloat = 12,
        classicColor: Color = Color(red: 26/255, green: 26/255, blue: 26/255)
    ) -> some View {
        modifier(ThemedRowSurface(cornerRadius: cornerRadius, classicColor: classicColor))
    }
}
