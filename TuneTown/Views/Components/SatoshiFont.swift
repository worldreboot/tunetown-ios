import CoreText
import SwiftUI

extension Font {
    /// Loaded once from the bundled file. It is made from the file itself and not looked up by
    /// name, because this copy's name fields are not usable. nil means the file is missing.
    private static let satoshiBoldGraphicsFont: CGFont? = {
        guard let url = Bundle.main.url(forResource: "Satoshi-Bold", withExtension: "ttf"),
              let provider = CGDataProvider(url: url as CFURL) else { return nil }
        return CGFont(provider)
    }()

    private static var satoshiBoldCache: [CGFloat: Font] = [:]
    private static let satoshiBoldCacheLock = NSLock()

    /// Satoshi Bold, or the system bold font when the file is not in the app.
    static func satoshiBold(size: CGFloat) -> Font {
        satoshiBoldCacheLock.lock()
        defer { satoshiBoldCacheLock.unlock() }

        if let cached = satoshiBoldCache[size] { return cached }

        let font: Font
        if let graphicsFont = satoshiBoldGraphicsFont {
            font = Font(CTFontCreateWithGraphicsFont(graphicsFont, size, nil, nil))
        } else {
            font = .system(size: size, weight: .bold)
        }
        satoshiBoldCache[size] = font
        return font
    }
}
