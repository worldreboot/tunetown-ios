import UIKit

/// Procedural textures for the 3D record crate: wood boards, the pasted artist label on the
/// front, record sleeves, a vinyl disc and the back of a face-down card.
///
/// Everything is drawn with Core Graphics so the crate needs no image assets. The shared textures
/// (wood, sleeves, disc, card back) are drawn once and reused by every crate on screen, because
/// the Home list and the store can show many crates at once. Only the front label depends on the
/// artist, and those are cached by artist photo and name.
enum CrateTextures {

    // MARK: - Wood

    struct WoodTone {
        let light: UIColor
        let dark: UIColor
        let grain: UIColor
    }

    /// Warm honey pine, the main colour of the crate (matches the Crate Digging tiles).
    static let honey = WoodTone(
        light: UIColor(red: 0.80, green: 0.56, blue: 0.32, alpha: 1),
        dark: UIColor(red: 0.66, green: 0.43, blue: 0.23, alpha: 1),
        grain: UIColor(red: 0.36, green: 0.20, blue: 0.09, alpha: 1)
    )

    /// A slightly darker, redder board so the slats don't all look cut from the same plank.
    static let amber = WoodTone(
        light: UIColor(red: 0.70, green: 0.45, blue: 0.25, alpha: 1),
        dark: UIColor(red: 0.55, green: 0.34, blue: 0.18, alpha: 1),
        grain: UIColor(red: 0.30, green: 0.16, blue: 0.07, alpha: 1)
    )

    /// Dark walnut for the corner posts and the inside of the crate.
    static let walnut = WoodTone(
        light: UIColor(red: 0.45, green: 0.28, blue: 0.16, alpha: 1),
        dark: UIColor(red: 0.32, green: 0.19, blue: 0.10, alpha: 1),
        grain: UIColor(red: 0.16, green: 0.09, blue: 0.04, alpha: 1)
    )

    static let honeyBoards: [UIImage] = (0..<3).map { index in
        woodTexture(size: CGSize(width: 512, height: 128), tone: index == 1 ? amber : honey, seed: 11 + UInt64(index) * 7, planks: 1)
    }

    static let walnutBoard = woodTexture(size: CGSize(width: 256, height: 256), tone: walnut, seed: 91, planks: 1)

    /// End grain and the narrow edges of boards: short, dense rings.
    static let endGrain = woodTexture(size: CGSize(width: 128, height: 64), tone: amber, seed: 53, planks: 1, wear: 0.7)

    static func woodTexture(size: CGSize, tone: WoodTone, seed: UInt64, planks: Int, wear: CGFloat = 1) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            drawWood(in: CGRect(origin: .zero, size: size), context: context.cgContext, tone: tone, seed: seed, planks: planks, wear: wear)
        }
    }

    /// Draws planks of wood running left to right, with grain, a knot or two, and darker worn
    /// edges so each board reads as a separate, handled piece of wood.
    static func drawWood(in rect: CGRect, context cg: CGContext, tone: WoodTone, seed: UInt64, planks: Int, wear: CGFloat = 1) {
        var random = SeededRandom(seed: seed)
        let plankCount = max(1, planks)
        let plankHeight = rect.height / CGFloat(plankCount)

        for plank in 0..<plankCount {
            let plankRect = CGRect(x: rect.minX, y: rect.minY + CGFloat(plank) * plankHeight, width: rect.width, height: plankHeight)
            cg.saveGState()
            cg.clip(to: plankRect)

            // Base: a gentle top-to-bottom gradient, slightly different per plank.
            let shift = random.unit(in: -0.05...0.05)
            let light = tone.light.adjusted(brightness: shift)
            let dark = tone.dark.adjusted(brightness: shift)
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [light.cgColor, dark.cgColor, light.cgColor] as CFArray, locations: [0, 0.55, 1]) {
                cg.drawLinearGradient(gradient, start: CGPoint(x: plankRect.minX, y: plankRect.minY), end: CGPoint(x: plankRect.minX + plankRect.width * 0.15, y: plankRect.maxY), options: [])
            }

            // Grain: long wavy lines with varying weight.
            let lineCount = Int(plankRect.height / 2.6) + 6
            for _ in 0..<lineCount {
                let y0 = plankRect.minY + random.unit(in: -0.1...1.1) * plankRect.height
                let amplitude = random.unit(in: 0.5...plankRect.height * 0.05 + 1)
                let frequency = random.unit(in: 0.004...0.016)
                let phase = random.unit(in: 0...6.28)
                let path = UIBezierPath()
                var x = plankRect.minX
                path.move(to: CGPoint(x: x, y: y0 + sin(phase) * amplitude))
                while x < plankRect.maxX {
                    x += 8
                    let y = y0 + sin(x * frequency + phase) * amplitude + sin(x * frequency * 3.1 + phase * 2) * amplitude * 0.25
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                cg.setStrokeColor(tone.grain.withAlphaComponent(random.unit(in: 0.05...0.24)).cgColor)
                cg.setLineWidth(random.unit(in: 0.5...2.4))
                cg.addPath(path.cgPath)
                cg.strokePath()
            }

            // A knot now and then.
            if random.unit(in: 0...1) < 0.55 {
                let center = CGPoint(x: plankRect.minX + random.unit(in: 0.15...0.85) * plankRect.width, y: plankRect.midY + random.unit(in: -0.2...0.2) * plankRect.height)
                let radius = min(plankRect.height * 0.22, 18) * random.unit(in: 0.6...1.0)
                for ring in 0..<5 {
                    let r = radius * (1 - CGFloat(ring) * 0.17)
                    cg.setStrokeColor(tone.grain.withAlphaComponent(0.18 + CGFloat(ring) * 0.06).cgColor)
                    cg.setLineWidth(1.2)
                    cg.strokeEllipse(in: CGRect(x: center.x - r * 1.7, y: center.y - r, width: r * 3.4, height: r * 2))
                }
                cg.setFillColor(tone.grain.withAlphaComponent(0.45).cgColor)
                cg.fillEllipse(in: CGRect(x: center.x - radius * 0.4, y: center.y - radius * 0.25, width: radius * 0.8, height: radius * 0.5))
            }

            // Fine speckle so the surface isn't perfectly smooth.
            let speckles = Int(plankRect.width * plankRect.height / 90)
            for _ in 0..<speckles {
                let p = CGPoint(x: plankRect.minX + random.unit(in: 0...1) * plankRect.width, y: plankRect.minY + random.unit(in: 0...1) * plankRect.height)
                let isDark = random.unit(in: 0...1) < 0.6
                cg.setFillColor((isDark ? UIColor.black : UIColor.white).withAlphaComponent(random.unit(in: 0.02...0.07)).cgColor)
                cg.fill(CGRect(x: p.x, y: p.y, width: random.unit(in: 1...3), height: 1))
            }

            // Worn edges: darker where hands and other crates rub, plus a few pale scuffs.
            drawEdgeBurn(in: plankRect, context: cg, strength: 0.5 * wear)
            let scuffs = Int(random.unit(in: 2...7) * wear)
            for _ in 0..<scuffs {
                let alongTop = random.unit(in: 0...1) < 0.5
                let x = plankRect.minX + random.unit(in: 0...1) * plankRect.width
                let y = alongTop ? plankRect.minY + random.unit(in: 1...5) : plankRect.maxY - random.unit(in: 1...5)
                cg.setStrokeColor(UIColor(red: 1, green: 0.9, blue: 0.75, alpha: random.unit(in: 0.1...0.24)).cgColor)
                cg.setLineWidth(random.unit(in: 1...2))
                cg.move(to: CGPoint(x: x, y: y))
                cg.addLine(to: CGPoint(x: x + random.unit(in: 6...26), y: y + random.unit(in: -1.5...1.5)))
                cg.strokePath()
            }

            cg.restoreGState()

            // Seam between planks: a dark groove with a light lip.
            if plank > 0 {
                cg.setFillColor(UIColor(red: 0.12, green: 0.06, blue: 0.02, alpha: 0.75).cgColor)
                cg.fill(CGRect(x: plankRect.minX, y: plankRect.minY - 2, width: plankRect.width, height: 4))
                cg.setFillColor(UIColor(red: 1, green: 0.88, blue: 0.7, alpha: 0.18).cgColor)
                cg.fill(CGRect(x: plankRect.minX, y: plankRect.minY + 2, width: plankRect.width, height: 1.5))
            }
        }
    }

    /// Darkens the four edges of `rect` with soft gradients.
    static func drawEdgeBurn(in rect: CGRect, context cg: CGContext, strength: CGFloat) {
        let burn = UIColor(red: 0.16, green: 0.08, blue: 0.03, alpha: strength).cgColor
        let clear = UIColor(red: 0.16, green: 0.08, blue: 0.03, alpha: 0).cgColor
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [burn, clear] as CFArray, locations: [0, 1]) else { return }
        let depthY = min(rect.height * 0.18, 26)
        let depthX = min(rect.width * 0.06, 30)
        cg.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.minY + depthY), options: [])
        cg.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.maxY - depthY), options: [])
        cg.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.midY), end: CGPoint(x: rect.minX + depthX, y: rect.midY), options: [])
        cg.drawLinearGradient(gradient, start: CGPoint(x: rect.maxX, y: rect.midY), end: CGPoint(x: rect.maxX - depthX, y: rect.midY), options: [])
    }

    // MARK: - Front panel

    static let frontSize = CGSize(width: 1024, height: 688)

    /// The front panel before the artist's label is known: planks, the stencil and a blank label
    /// with a record drawn on it. Shared by every crate until its own label is ready.
    static let blankFront: UIImage = frontPanel(artistName: nil, photo: nil)

    private static let frontCache = NSCache<NSString, UIImage>()

    static func cachedFront(key: String) -> UIImage? {
        frontCache.object(forKey: key as NSString)
    }

    static func storeFront(_ image: UIImage, key: String) {
        frontCache.setObject(image, forKey: key as NSString)
    }

    // MARK: - Label sticker

    /// The label on its own, on a transparent background, for the locked crate: it's pasted onto
    /// the crate's front planks, under the chains. The margin leaves room for the tape and shadow.
    static let labelSize = CGSize(width: 680, height: 520)
    static let labelMargin: CGFloat = 40

    /// The label before the artist is known, shared by every crate until its own is drawn.
    static let blankLabel: UIImage = label(artistName: nil, photo: nil)

    static func label(artistName: String?, photo: UIImage?) -> UIImage {
        let size = labelSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: labelMargin, dy: labelMargin)
            drawLabel(in: rect, context: context.cgContext, artistName: artistName, photo: photo)
        }
    }

    /// The front of the crate: three planks with a "TUNE64" stencil sprayed across the top one and
    /// a paper label pasted over the lower two, carrying the artist's photo and name.
    static func frontPanel(artistName: String?, photo: UIImage?) -> UIImage {
        let size = frontSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let rect = CGRect(origin: .zero, size: size)
            drawWood(in: rect, context: cg, tone: honey, seed: 7, planks: 3)

            // Stencil across the top plank.
            let plankHeight = size.height / 3
            let stencil = stencilImage(text: "TUNE64", height: plankHeight * 0.56, maxWidth: size.width * 0.62)
            stencil.draw(
                at: CGPoint(x: (size.width - stencil.size.width) / 2, y: (plankHeight - stencil.size.height) / 2 + 4),
                blendMode: .multiply,
                alpha: 0.92
            )

            // The pasted label over the lower planks.
            let labelRect = CGRect(x: size.width * 0.21, y: plankHeight * 0.86, width: size.width * 0.58, height: size.height - plankHeight * 0.86 - 22)
            drawLabel(in: labelRect, context: cg, artistName: artistName, photo: photo)

            // Corner nail heads.
            for point in [CGPoint(x: 30, y: 30), CGPoint(x: size.width - 30, y: 30), CGPoint(x: 30, y: size.height - 30), CGPoint(x: size.width - 30, y: size.height - 30)] {
                drawNail(at: point, context: cg)
            }
            for plank in 1..<3 {
                let y = CGFloat(plank) * plankHeight + plankHeight / 2
                drawNail(at: CGPoint(x: 30, y: y), context: cg)
                drawNail(at: CGPoint(x: size.width - 30, y: y), context: cg)
            }
        }
    }

    private static func drawNail(at point: CGPoint, context cg: CGContext) {
        cg.setFillColor(UIColor(white: 0.1, alpha: 0.55).cgColor)
        cg.fillEllipse(in: CGRect(x: point.x - 8, y: point.y - 7, width: 17, height: 17))
        cg.setFillColor(UIColor(red: 0.42, green: 0.40, blue: 0.38, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14))
        cg.setFillColor(UIColor(white: 0.85, alpha: 0.5).cgColor)
        cg.fillEllipse(in: CGRect(x: point.x - 4, y: point.y - 5, width: 5, height: 4))
    }

    /// Sprayed stencil lettering: bold letters with stencil bridges and patchy paint.
    private static func stencilImage(text: String, height: CGFloat, maxWidth: CGFloat) -> UIImage {
        var fontSize = height
        var font = stencilFont(size: fontSize)
        let kern: (CGFloat) -> CGFloat = { $0 * 0.16 }
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .kern: kern(fontSize), .foregroundColor: UIColor(red: 0.13, green: 0.07, blue: 0.03, alpha: 1)]
        var textSize = (text as NSString).size(withAttributes: attributes)
        if textSize.width > maxWidth {
            fontSize *= maxWidth / textSize.width
            font = stencilFont(size: fontSize)
            attributes[.font] = font
            attributes[.kern] = kern(fontSize)
            textSize = (text as NSString).size(withAttributes: attributes)
        }
        let size = CGSize(width: ceil(textSize.width) + 8, height: ceil(textSize.height) + 4)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            // White background so the image can be multiplied onto the wood.
            cg.setFillColor(UIColor.white.cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            (text as NSString).draw(at: CGPoint(x: 4, y: 2), withAttributes: attributes)

            // Stencil bridges: thin vertical breaks through every letter.
            var random = SeededRandom(seed: 404)
            cg.setFillColor(UIColor.white.cgColor)
            let letterWidth = textSize.width / CGFloat(max(text.count, 1))
            for index in 0..<text.count {
                let x = 4 + letterWidth * (CGFloat(index) + 0.5) - 2
                cg.fill(CGRect(x: x, y: size.height * random.unit(in: 0.2...0.45), width: max(3, fontSize * 0.05), height: size.height * 0.12))
            }
            // Patchy spray: specks of paint missing.
            for _ in 0..<Int(size.width * size.height / 60) {
                let p = CGPoint(x: random.unit(in: 0...1) * size.width, y: random.unit(in: 0...1) * size.height)
                cg.setFillColor(UIColor.white.withAlphaComponent(random.unit(in: 0.3...0.9)).cgColor)
                let r = random.unit(in: 0.8...2.6)
                cg.fillEllipse(in: CGRect(x: p.x, y: p.y, width: r, height: r))
            }
        }
    }

    private static func stencilFont(size: CGFloat) -> UIFont {
        for name in ["MonumentExtended-Bold", "MonumentExtended-Regular", "MonumentExtended", "Monument Extended"] {
            if let font = UIFont(name: name, size: size) { return font }
        }
        for family in UIFont.familyNames where family.lowercased().contains("monument") {
            if let name = UIFont.fontNames(forFamilyName: family).first, let font = UIFont(name: name, size: size) {
                return font
            }
        }
        return UIFont.systemFont(ofSize: size, weight: .black)
    }

    /// An aged paper label, slightly crooked, held on with two strips of tape.
    private static func drawLabel(in rect: CGRect, context cg: CGContext, artistName: String?, photo: UIImage?) {
        cg.saveGState()
        cg.translateBy(x: rect.midX, y: rect.midY)
        cg.rotate(by: -0.018)
        let local = CGRect(x: -rect.width / 2, y: -rect.height / 2, width: rect.width, height: rect.height)

        // Shadow so the label sits on the wood.
        cg.setShadow(offset: CGSize(width: 0, height: 6), blur: 14, color: UIColor(white: 0, alpha: 0.45).cgColor)
        cg.setFillColor(UIColor(red: 0.94, green: 0.89, blue: 0.78, alpha: 1).cgColor)
        cg.fill(local)
        cg.setShadow(offset: .zero, blur: 0, color: nil)

        // Aged paper: darker towards the edges, a few stains.
        let paperBurn = UIColor(red: 0.55, green: 0.40, blue: 0.20, alpha: 0.35).cgColor
        let paperClear = UIColor(red: 0.55, green: 0.40, blue: 0.20, alpha: 0).cgColor
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [paperClear, paperBurn] as CFArray, locations: [0.55, 1]) {
            cg.saveGState()
            cg.clip(to: local)
            cg.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: max(local.width, local.height) * 0.72, options: [])
            cg.restoreGState()
        }

        // Photo window.
        let margin = local.width * 0.05
        let nameHeight = local.height * 0.2
        let photoRect = CGRect(x: local.minX + margin, y: local.minY + margin, width: local.width - margin * 2, height: local.height - margin * 2 - nameHeight)
        cg.saveGState()
        cg.clip(to: photoRect)
        if let photo {
            drawAspectFill(photo, in: photoRect)
            // A warm, slightly faded print.
            cg.setFillColor(UIColor(red: 1, green: 0.85, blue: 0.62, alpha: 0.14).cgColor)
            cg.setBlendMode(.multiply)
            cg.fill(photoRect)
            cg.setBlendMode(.normal)
        } else {
            drawRecordPlaceholder(in: photoRect, context: cg)
        }
        cg.restoreGState()
        cg.setStrokeColor(UIColor(white: 0.1, alpha: 0.55).cgColor)
        cg.setLineWidth(3)
        cg.stroke(photoRect)

        // Artist name in printed ink.
        let nameRect = CGRect(x: photoRect.minX, y: photoRect.maxY + 6, width: photoRect.width, height: nameHeight - 6)
        // Left blank on the shared placeholder label, which is shown while the real one is drawn.
        if let name = artistName?.uppercased(), !name.isEmpty {
            drawFittedText(name, in: nameRect, font: stencilFont(size: nameRect.height * 0.62), color: UIColor(red: 0.12, green: 0.08, blue: 0.06, alpha: 0.92))
        }

        // Tape over the top corners.
        for (x, angle) in [(local.minX + 18, CGFloat(-0.6)), (local.maxX - 18, CGFloat(0.6))] {
            cg.saveGState()
            cg.translateBy(x: x, y: local.minY + 6)
            cg.rotate(by: angle)
            cg.setFillColor(UIColor(red: 0.98, green: 0.95, blue: 0.85, alpha: 0.55).cgColor)
            cg.fill(CGRect(x: -48, y: -16, width: 96, height: 32))
            cg.restoreGState()
        }

        // A dog-eared bottom corner.
        cg.setFillColor(UIColor(red: 0.62, green: 0.48, blue: 0.30, alpha: 0.5).cgColor)
        cg.move(to: CGPoint(x: local.maxX, y: local.maxY - 34))
        cg.addLine(to: CGPoint(x: local.maxX, y: local.maxY))
        cg.addLine(to: CGPoint(x: local.maxX - 34, y: local.maxY))
        cg.closePath()
        cg.fillPath()

        cg.restoreGState()
    }

    /// Stands in for the artist photo until it loads (or when there is none): a record.
    private static func drawRecordPlaceholder(in rect: CGRect, context cg: CGContext) {
        cg.setFillColor(UIColor(red: 0.10, green: 0.09, blue: 0.13, alpha: 1).cgColor)
        cg.fill(rect)
        let radius = min(rect.width, rect.height) * 0.44
        let center = CGPoint(x: rect.midX, y: rect.midY)
        cg.setFillColor(UIColor(white: 0.04, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        for ring in stride(from: radius * 0.42, to: radius * 0.97, by: 5) {
            cg.setStrokeColor(UIColor(white: 1, alpha: 0.05).cgColor)
            cg.setLineWidth(1)
            cg.strokeEllipse(in: CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2))
        }
        let labelRadius = radius * 0.34
        cg.setFillColor(UIColor(red: 127 / 255, green: 108 / 255, blue: 1, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(x: center.x - labelRadius, y: center.y - labelRadius, width: labelRadius * 2, height: labelRadius * 2))
        cg.setFillColor(UIColor(white: 0.04, alpha: 1).cgColor)
        cg.fillEllipse(in: CGRect(x: center.x - 5, y: center.y - 5, width: 10, height: 10))
    }

    private static func drawFittedText(_ text: String, in rect: CGRect, font: UIFont, color: UIColor) {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .kern: font.pointSize * 0.06]
        var size = (text as NSString).size(withAttributes: attributes)
        if size.width > rect.width {
            let scaled = font.withSize(max(10, font.pointSize * rect.width / size.width))
            attributes[.font] = scaled
            attributes[.kern] = scaled.pointSize * 0.06
            size = (text as NSString).size(withAttributes: attributes)
        }
        (text as NSString).draw(at: CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2), withAttributes: attributes)
    }

    static func drawAspectFill(_ image: UIImage, in rect: CGRect) {
        guard image.size.width > 0, image.size.height > 0 else { return }
        let scale = max(rect.width / image.size.width, rect.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        // Bias upwards: artist photos usually have the face in the top half.
        image.draw(in: CGRect(x: rect.midX - size.width / 2, y: rect.minY - (size.height - rect.height) * 0.3, width: size.width, height: size.height))
    }

    // MARK: - Sleeves

    /// Plain dark record sleeves with a little print and ring wear, used when no cover art is given.
    static let plainSleeves: [UIImage] = {
        let colors: [UIColor] = [
            UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1),
            UIColor(red: 0.09, green: 0.11, blue: 0.20, alpha: 1),
            UIColor(red: 0.25, green: 0.08, blue: 0.09, alpha: 1),
            UIColor(red: 0.08, green: 0.15, blue: 0.12, alpha: 1),
            UIColor(red: 0.19, green: 0.13, blue: 0.36, alpha: 1),
            UIColor(red: 0.16, green: 0.14, blue: 0.12, alpha: 1)
        ]
        return colors.enumerated().map { index, color in
            sleeveTexture(cover: nil, base: color, seed: 300 + UInt64(index))
        }
    }()

    static func sleeveTexture(cover: UIImage?, base: UIColor, seed: UInt64) -> UIImage {
        let size = CGSize(width: 256, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let rect = CGRect(origin: .zero, size: size)
            var random = SeededRandom(seed: seed)
            if let cover {
                drawAspectFill(cover, in: rect)
            } else {
                cg.setFillColor(base.cgColor)
                cg.fill(rect)
                // A simple printed design: a band or a block of type lines.
                let accent = UIColor(white: 1, alpha: random.unit(in: 0.08...0.18))
                cg.setFillColor(accent.cgColor)
                if random.unit(in: 0...1) < 0.5 {
                    cg.fill(CGRect(x: 0, y: size.height * random.unit(in: 0.12...0.3), width: size.width, height: random.unit(in: 6...18)))
                } else {
                    for line in 0..<3 {
                        cg.fill(CGRect(x: 22, y: 26 + CGFloat(line) * 14, width: random.unit(in: 60...140), height: 7))
                    }
                }
            }
            // Ring wear from the record inside, and scuffed edges.
            cg.setStrokeColor(UIColor(white: 1, alpha: cover == nil ? 0.09 : 0.12).cgColor)
            cg.setLineWidth(5)
            cg.strokeEllipse(in: rect.insetBy(dx: 22, dy: 22))
            cg.setStrokeColor(UIColor(white: 1, alpha: 0.16).cgColor)
            cg.setLineWidth(3)
            cg.stroke(rect.insetBy(dx: 1.5, dy: 1.5))
            let shade = UIColor(white: 0, alpha: 0.35).cgColor
            let clear = UIColor(white: 0, alpha: 0).cgColor
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [clear, shade] as CFArray, locations: [0.6, 1]) {
                cg.drawRadialGradient(gradient, startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0, endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: size.width * 0.75, options: [])
            }
        }
    }

    /// The paper edge of a sleeve.
    static let sleeveEdgeColor = UIColor(red: 0.62, green: 0.58, blue: 0.52, alpha: 1)

    // MARK: - Vinyl

    static let vinylDisc: UIImage = {
        let size = CGSize(width: 256, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = size.width / 2
            cg.setFillColor(UIColor(white: 0.03, alpha: 1).cgColor)
            cg.fillEllipse(in: CGRect(origin: .zero, size: size))
            // Grooves.
            for ring in stride(from: radius * 0.36, to: radius * 0.97, by: 2.2) {
                cg.setStrokeColor(UIColor(white: 1, alpha: ring.truncatingRemainder(dividingBy: 9) < 2.2 ? 0.07 : 0.03).cgColor)
                cg.setLineWidth(0.8)
                cg.strokeEllipse(in: CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2))
            }
            // Centre label in the app's purple-pink.
            let labelRadius = radius * 0.33
            let labelRect = CGRect(x: center.x - labelRadius, y: center.y - labelRadius, width: labelRadius * 2, height: labelRadius * 2)
            cg.saveGState()
            cg.addEllipse(in: labelRect)
            cg.clip()
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(red: 127 / 255, green: 108 / 255, blue: 1, alpha: 1).cgColor, UIColor(red: 1, green: 0.43, blue: 0.78, alpha: 1).cgColor] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: labelRect.origin, end: CGPoint(x: labelRect.maxX, y: labelRect.maxY), options: [])
            }
            cg.restoreGState()
            cg.setFillColor(UIColor(white: 0.02, alpha: 1).cgColor)
            cg.fillEllipse(in: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8))
        }
    }()

    // MARK: - Card back

    /// The back of a face-down card, matching CardRingPickerView's CardBackView.
    static let cardBack: UIImage = {
        let size = CGSize(width: 240, height: 360)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 22)
            cg.saveGState()
            cg.addPath(path.cgPath)
            cg.clip()
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(red: 0.17, green: 0.12, blue: 0.38, alpha: 1).cgColor, UIColor(red: 0.05, green: 0.05, blue: 0.12, alpha: 1).cgColor] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: rect.origin, end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
            }
            cg.restoreGState()

            // Gradient border.
            cg.saveGState()
            cg.addPath(path.cgPath)
            cg.setLineWidth(6)
            cg.replacePathWithStrokedPath()
            cg.clip()
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(red: 127 / 255, green: 108 / 255, blue: 1, alpha: 1).cgColor, UIColor(red: 1, green: 0.43, blue: 0.78, alpha: 1).cgColor] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: rect.origin, end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
            }
            cg.restoreGState()

            let configuration = UIImage.SymbolConfiguration(pointSize: 46, weight: .bold)
            if let note = UIImage(systemName: "music.note", withConfiguration: configuration)?.withTintColor(UIColor(white: 1, alpha: 0.85), renderingMode: .alwaysOriginal) {
                note.draw(at: CGPoint(x: size.width / 2 - note.size.width / 2, y: size.height / 2 - note.size.height - 6))
            }
            let attributes: [NSAttributedString.Key: Any] = [.font: stencilFont(size: 26), .foregroundColor: UIColor(white: 1, alpha: 0.85)]
            let text = "tune64" as NSString
            let textSize = text.size(withAttributes: attributes)
            text.draw(at: CGPoint(x: size.width / 2 - textSize.width / 2, y: size.height / 2 + 8), withAttributes: attributes)
        }
    }()

    // MARK: - Glow and shadow

    /// A soft round blob, white in the middle. Tinted by the material for the shadow and the glow.
    static let softSpot: UIImage = {
        let size = CGSize(width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.45).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 0.4, 1]) {
                context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: size.width / 2, options: [])
            }
        }
    }()
}

/// Small deterministic random generator, so every crate's wood looks the same each launch.
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &* 0x9E3779B97F4A7C15 | 1
    }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    mutating func unit(in range: ClosedRange<CGFloat>) -> CGFloat {
        let value = CGFloat(next() % 1_000_000) / 1_000_000
        return range.lowerBound + (range.upperBound - range.lowerBound) * value
    }
}

private extension UIColor {
    func adjusted(brightness delta: CGFloat) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return UIColor(red: max(0, min(1, red + delta)), green: max(0, min(1, green + delta)), blue: max(0, min(1, blue + delta)), alpha: alpha)
    }
}
