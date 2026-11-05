import SwiftUI
import UIKit

/// Pre-rendered soft shapes (drop shadows, glows) for views that are drawn many times, such as
/// cards in a grid.
///
/// `.blur(radius:)` on a shape is a live Core Animation filter: it is re-rendered every frame the
/// view moves or animates, which is costly when a grid of cards scrolls. These images are drawn
/// once per size/color/radius with Core Graphics, cached, and then only composited.
enum SoftGlowImage {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 64
        return cache
    }()

    /// How far the blur reaches past the shape. Matches the visible extent of a Gaussian blur
    /// with SwiftUI's `.blur(radius:)` (about 3 x radius).
    static func padding(forBlurRadius radius: CGFloat) -> CGFloat {
        ceil(radius * 3)
    }

    /// A rounded rectangle of `size` filled with `color` and blurred like `.blur(radius:)`.
    /// The returned image is `size` + 2 x padding(forBlurRadius:) in each dimension; show it at
    /// that size, centered on the shape.
    static func roundedRect(size: CGSize, cornerRadius: CGFloat, blurRadius: CGFloat, color: UIColor) -> UIImage {
        let width = max(1, size.width.rounded())
        let height = max(1, size.height.rounded())
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let key = String(format: "%.0fx%.0f-c%.1f-b%.1f-%.3f,%.3f,%.3f,%.3f", width, height, cornerRadius, blurRadius, red, green, blue, alpha) as NSString
        if let cached = cache.object(forKey: key) { return cached }

        let pad = padding(forBlurRadius: blurRadius)
        let canvas = CGSize(width: width + pad * 2, height: height + pad * 2)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        // A soft blur doesn't need full resolution; half scale keeps the images small.
        format.scale = max(1, UIScreen.main.scale / 2)
        let image = UIGraphicsImageRenderer(size: canvas, format: format).image { context in
            let cg = context.cgContext
            // Draw the shape far off the canvas and let only its shadow land on the canvas:
            // Core Graphics' shadow is a Gaussian blur of the shape. Its blur value is roughly
            // twice SwiftUI's blur radius.
            let offscreen = canvas.width + 1000
            let rect = CGRect(x: pad - offscreen, y: pad, width: width, height: height)
            cg.setShadow(offset: CGSize(width: offscreen, height: 0), blur: blurRadius * 2, color: color.cgColor)
            cg.setFillColor(UIColor.black.cgColor)
            cg.addPath(UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).cgPath)
            cg.fillPath()
        }
        cache.setObject(image, forKey: key)
        return image
    }
}

/// SwiftUI view for SoftGlowImage.roundedRect, laid out at the shape's size (the blur extends
/// past it, like `.blur(radius:)` does).
struct SoftGlowShape: View {
    let size: CGSize
    var cornerRadius: CGFloat = 0
    let blurRadius: CGFloat
    let color: UIColor

    var body: some View {
        let pad = SoftGlowImage.padding(forBlurRadius: blurRadius)
        Image(uiImage: SoftGlowImage.roundedRect(size: size, cornerRadius: cornerRadius, blurRadius: blurRadius, color: color))
            .resizable()
            .frame(width: size.width + pad * 2, height: size.height + pad * 2)
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
    }
}
