import SceneKit
import SwiftUI
import UIKit

/// Prototype: a drop shown as a 3D CD jewel case.
///
/// The geometry follows the Blender model (create_model.py in the "3d modelling" folder, where
/// 1 Blender unit = 1 cm), scaled so 1 SceneKit unit = 10 cm. The album art, edition number and
/// tier materials are applied at runtime, so one model covers every song. Drag to turn the case,
/// double-tap to flip it and see the disc through the back.
struct JewelCaseView: UIViewRepresentable {
    let card: UserCard

    func makeCoordinator() -> Coordinator {
        Coordinator(card: card)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cameraNode

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        view.addGestureRecognizer(pan)
        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        view.addGestureRecognizer(doubleTap)

        context.coordinator.loadAlbumArt()
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    static func dismantleUIView(_ uiView: SCNView, coordinator: Coordinator) {
        coordinator.cancel()
    }

    final class Coordinator: NSObject {
        let scene = SCNScene()
        let cameraNode = SCNNode()
        private let card: UserCard
        private let style: JewelCaseStyle
        /// Rotated by gestures and the idle sway; the case geometry hangs off this node.
        private let caseNode = SCNNode()
        private let insertMaterial = SCNMaterial()
        private var artTask: Task<Void, Never>?
        private var isFlipped = false
        private var dragStartEuler = SCNVector3Zero

        private static let swayKey = "idleSway"
        private static let restEuler = SCNVector3(-0.16, 0.22, 0.03)

        init(card: UserCard) {
            self.card = card
            self.style = JewelCaseStyle(card: card)
            super.init()
            buildScene()
        }

        func cancel() {
            artTask?.cancel()
        }

        // MARK: Album art

        func loadAlbumArt() {
            guard let url = URL(string: card.imageUrl) else { return }
            artTask = Task { [weak self] in
                guard let response = try? await URLSession.shared.data(from: url),
                      !Task.isCancelled,
                      let image = UIImage(data: response.0) else { return }
                await MainActor.run {
                    self?.insertMaterial.diffuse.contents = image
                }
            }
        }

        // MARK: Gestures

        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            switch gesture.state {
            case .began:
                caseNode.removeAction(forKey: Self.swayKey)
                dragStartEuler = caseNode.eulerAngles
            case .changed:
                let translation = gesture.translation(in: gesture.view)
                let yaw = Float(translation.x) * 0.012
                let pitch = Float(translation.y) * 0.008
                caseNode.eulerAngles = SCNVector3(
                    max(-0.9, min(0.9, dragStartEuler.x + pitch)),
                    dragStartEuler.y + yaw,
                    dragStartEuler.z
                )
            case .ended, .cancelled:
                // Settle on whichever face is closer, then resume the idle sway.
                let turns = (caseNode.eulerAngles.y / .pi).rounded()
                isFlipped = Int(turns).isMultiple(of: 2) == false
                let settle = SCNAction.rotateTo(
                    x: CGFloat(Self.restEuler.x),
                    y: CGFloat(turns * .pi + Self.restEuler.y),
                    z: CGFloat(Self.restEuler.z),
                    duration: 0.45,
                    usesShortestUnitArc: false
                )
                settle.timingMode = .easeOut
                caseNode.runAction(settle) { [weak self] in
                    self?.startIdleSway()
                }
            default:
                break
            }
        }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            caseNode.removeAction(forKey: Self.swayKey)
            isFlipped.toggle()
            let flip = SCNAction.rotateTo(
                x: CGFloat(Self.restEuler.x),
                y: CGFloat((isFlipped ? Float.pi : 0) + Self.restEuler.y),
                z: CGFloat(Self.restEuler.z),
                duration: 0.6,
                usesShortestUnitArc: true
            )
            flip.timingMode = .easeInEaseOut
            caseNode.runAction(flip) { [weak self] in
                self?.startIdleSway()
            }
        }

        /// A slow sway like the Blender turntable loops (about ±20° of yaw).
        private func startIdleSway() {
            let baseYaw = CGFloat((isFlipped ? Float.pi : 0) + Self.restEuler.y)
            let swingA = SCNAction.rotateTo(x: -0.12, y: baseYaw + 0.32, z: 0.05, duration: 2.6, usesShortestUnitArc: true)
            let swingB = SCNAction.rotateTo(x: -0.2, y: baseYaw - 0.28, z: 0.01, duration: 2.6, usesShortestUnitArc: true)
            swingA.timingMode = .easeInEaseOut
            swingB.timingMode = .easeInEaseOut
            caseNode.runAction(.repeatForever(.sequence([swingA, swingB])), forKey: Self.swayKey)
        }

        // MARK: Scene

        private func buildScene() {
            scene.background.contents = UIColor.clear
            scene.lightingEnvironment.contents = JewelCaseTextures.studioEnvironment(accent: style.neonColor)
            scene.lightingEnvironment.intensity = 1.6

            let camera = SCNCamera()
            camera.fieldOfView = 30
            camera.zNear = 0.1
            camera.zFar = 50
            camera.wantsHDR = true
            camera.bloomIntensity = 0.9
            camera.bloomThreshold = 0.85
            camera.bloomBlurRadius = 10
            camera.wantsExposureAdaptation = false
            cameraNode.camera = camera
            // Close enough that the case fills most of the view, with room for the sway.
            cameraNode.position = SCNVector3(0, 0, 3.4)
            scene.rootNode.addChildNode(cameraNode)

            addLight(type: .directional, color: UIColor(red: 1, green: 0.86, blue: 0.63, alpha: 1), intensity: 900, position: SCNVector3(-0.6, 0.4, 2), lookAt: true)
            addLight(type: .omni, color: style.neonColor, intensity: 380, position: SCNVector3(-1.4, 1.2, 0.8), lookAt: false)
            addLight(type: .omni, color: UIColor(red: 0.62, green: 1, blue: 0.86, alpha: 1), intensity: 260, position: SCNVector3(1.4, -1.1, 1.0), lookAt: false)
            addLight(type: .ambient, color: UIColor(white: 0.55, alpha: 1), intensity: 120, position: SCNVector3Zero, lookAt: false)

            caseNode.eulerAngles = Self.restEuler
            scene.rootNode.addChildNode(caseNode)
            buildCase()
            startIdleSway()
        }

        private func addLight(type: SCNLight.LightType, color: UIColor, intensity: CGFloat, position: SCNVector3, lookAt: Bool) {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.color = color
            node.light?.intensity = intensity
            node.position = position
            if lookAt {
                node.look(at: SCNVector3Zero)
            }
            scene.rootNode.addChildNode(node)
        }

        // Dimensions in cm from the Blender model; `cm` converts to scene units.
        private func cm(_ value: CGFloat) -> CGFloat { value / 10 }
        private func cmVector(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> SCNVector3 {
            SCNVector3(Float(cm(x)), Float(cm(y)), Float(cm(z)))
        }

        private func buildCase() {
            let shell = JewelCaseMaterials.acrylic(tint: style.shellTint, opacity: 0.32)
            let wall = JewelCaseMaterials.acrylic(tint: style.shellTint, opacity: 0.45)
            let tray = JewelCaseMaterials.smokedTray()
            let edge = style.edgeMaterial()
            let lid = JewelCaseMaterials.acrylic(tint: .white, opacity: 0.1)

            // Back of the case and the tray holding the disc.
            addBox("Rear shell", size: (14.2, 12.5, 0.16), at: (0, 0, -0.36), chamfer: 0.09, material: shell)
            addBox("Recessed tray", size: (13.65, 12.05, 0.12), at: (0, 0, -0.22), chamfer: 0.12, material: tray)

            // Walls with the tier-coloured edge foil along the top of each.
            for x: CGFloat in [-7.0, 7.0] {
                addBox("Sidewall", size: (0.18, 12.5, 0.72), at: (x, 0, 0), chamfer: 0.045, material: wall)
                addBox("Edge foil", size: (0.055, 12.5, 0.065), at: (x, 0, 0.34), chamfer: 0.02, material: edge)
            }
            for y: CGFloat in [-6.17, 6.17] {
                addBox("Endwall", size: (14.1, 0.17, 0.72), at: (0, y, 0), chamfer: 0.04, material: wall)
                addBox("Polished lip", size: (14.15, 0.055, 0.06), at: (0, y, 0.35), chamfer: 0.018, material: edge)
            }
            addBox("Hinge spine", size: (0.62, 12.15, 0.42), at: (-6.55, 0, -0.04), chamfer: 0.06, material: wall)
            for y: CGFloat in [-5.78, 5.78] {
                addBox("Hinge barrel", size: (0.36, 0.65, 0.62), at: (-6.84, y, 0.12), chamfer: 0.11, material: wall)
                addBox("Hinge insert", size: (0.14, 0.38, 0.28), at: (-6.84, y, 0.14), chamfer: 0.04, material: edge)
            }

            // The disc sits in the tray behind the insert; it shows through the back when flipped.
            addDisc()

            // Full square album cover on the front insert, the way a real jewel case shows it.
            insertMaterial.lightingModel = .physicallyBased
            insertMaterial.diffuse.contents = style.placeholderColor
            insertMaterial.roughness.contents = 0.55
            insertMaterial.metalness.contents = 0.0
            let insert = SCNPlane(width: cm(12.0), height: cm(12.0))
            insert.materials = [insertMaterial]
            let insertNode = SCNNode(geometry: insert)
            insertNode.name = "Front insert"
            insertNode.position = cmVector(0.35, 0, 0.39)
            caseNode.addChildNode(insertNode)

            addBox("Transparent front lid", size: (13.9, 12.25, 0.065), at: (0, 0, 0.44), chamfer: 0.065, material: lid)

            // Edition label with the craft number, kept to one bold element.
            let label = SCNPlane(width: cm(2.65), height: cm(2.2))
            label.cornerRadius = cm(0.12)
            label.materials = [JewelCaseMaterials.printed(JewelCaseTextures.editionLabel(number: card.craftNumber, tierName: style.tierName, accent: style.neonColor))]
            let labelNode = SCNNode(geometry: label)
            labelNode.name = "Edition label"
            labelNode.position = cmVector(5.27, -4.84, 0.48)
            caseNode.addChildNode(labelNode)

            if style.showsSeal {
                let seal = SCNCylinder(radius: cm(0.78), height: cm(0.018))
                seal.materials = [JewelCaseMaterials.holographic()]
                let sealNode = SCNNode(geometry: seal)
                sealNode.name = "Holographic seal"
                sealNode.eulerAngles.x = .pi / 2
                sealNode.position = cmVector(-4.7, -4.65, 0.485)
                caseNode.addChildNode(sealNode)
            }

            // Neon strip along the top edge, in the tier colour.
            let neon = JewelCaseMaterials.neon(style.neonColor)
            addBox("Neon top strip", size: (2.65, 0.13, 0.13), at: (0.9, 6.19, 0.39), chamfer: 0.06, material: neon)
            addBox("Neon left diode", size: (0.42, 0.21, 0.18), at: (-0.65, 6.19, 0.39), chamfer: 0.075, material: neon)
            addBox("Neon right diode", size: (0.35, 0.15, 0.13), at: (2.44, 6.19, 0.39), chamfer: 0.05, material: neon)
        }

        private func addDisc() {
            let center = CGPoint(x: 0.32, y: -0.08)
            let path = UIBezierPath(arcCenter: .zero, radius: cm(5.87), startAngle: 0, endAngle: .pi * 2, clockwise: true)
            path.append(UIBezierPath(arcCenter: .zero, radius: cm(0.78), startAngle: 0, endAngle: .pi * 2, clockwise: false))
            path.usesEvenOddFillRule = true
            path.flatness = 0.002
            let disc = SCNShape(path: path, extrusionDepth: cm(0.12))
            disc.chamferRadius = cm(0.012)
            disc.materials = [style.discMaterial()]
            let discNode = SCNNode(geometry: disc)
            discNode.name = "Optical disc"
            discNode.position = cmVector(center.x, center.y, 0.035)
            caseNode.addChildNode(discNode)

            let hub = SCNTube(innerRadius: cm(0.73), outerRadius: cm(1.51), height: cm(0.13))
            hub.materials = [JewelCaseMaterials.acrylic(tint: .white, opacity: 0.5)]
            let hubNode = SCNNode(geometry: hub)
            hubNode.name = "Inner transparent hub"
            hubNode.eulerAngles.x = .pi / 2
            hubNode.position = cmVector(center.x, center.y, 0.055)
            caseNode.addChildNode(hubNode)
        }

        @discardableResult
        private func addBox(
            _ name: String,
            size: (CGFloat, CGFloat, CGFloat),
            at position: (CGFloat, CGFloat, CGFloat),
            chamfer: CGFloat,
            material: SCNMaterial
        ) -> SCNNode {
            let box = SCNBox(width: cm(size.0), height: cm(size.1), length: cm(size.2), chamferRadius: cm(chamfer))
            box.materials = [material]
            let node = SCNNode(geometry: box)
            node.name = name
            node.position = cmVector(position.0, position.1, position.2)
            caseNode.addChildNode(node)
            return node
        }
    }
}

/// How each rarity tier looks. Tiers differ by the material of the whole case, not just a sticker,
/// so they're easy to tell apart at a glance.
private struct JewelCaseStyle {
    enum Finish {
        case albumPalette
        case silver
        case gold
        case holographic
    }

    let finish: Finish
    let tierName: String
    let neonColor: UIColor
    let shellTint: UIColor
    let placeholderColor: UIColor
    let showsSeal: Bool
    private let paletteColor: UIColor

    init(card: UserCard) {
        let palette = card.albumArtPalettes?.borderColor.flatMap { Color(hex: $0) }.map { UIColor($0) }
            ?? UIColor(red: 0.45, green: 0.55, blue: 1, alpha: 1)
        paletteColor = palette
        placeholderColor = card.albumArtPalettes?.backgroundColor.flatMap { Color(hex: $0) }.map { UIColor($0) }
            ?? UIColor(white: 0.12, alpha: 1)

        switch normalizeRarity(card.rarityTier) {
        case "epic":
            finish = .holographic
            tierName = "EPIC"
            neonColor = UIColor(red: 1, green: 0.1, blue: 0.62, alpha: 1)
            shellTint = UIColor(red: 0.95, green: 0.82, blue: 1, alpha: 1)
            showsSeal = true
        case "rare":
            finish = .gold
            tierName = "RARE"
            neonColor = UIColor(red: 1, green: 0.72, blue: 0.3, alpha: 1)
            shellTint = UIColor(red: 1, green: 0.9, blue: 0.7, alpha: 1)
            showsSeal = true
        case "uncommon":
            finish = .silver
            tierName = "UNCOMMON"
            neonColor = UIColor(red: 0.75, green: 0.85, blue: 1, alpha: 1)
            shellTint = UIColor(red: 0.88, green: 0.92, blue: 1, alpha: 1)
            showsSeal = true
        default:
            finish = .albumPalette
            tierName = "PRESSING"
            neonColor = palette
            shellTint = palette.withAlphaComponent(1).blended(with: .white, amount: 0.75)
            showsSeal = false
        }
    }

    func edgeMaterial() -> SCNMaterial {
        switch finish {
        case .albumPalette: return JewelCaseMaterials.metal(paletteColor, roughness: 0.3)
        case .silver: return JewelCaseMaterials.metal(UIColor(red: 0.82, green: 0.84, blue: 0.88, alpha: 1), roughness: 0.18)
        case .gold: return JewelCaseMaterials.metal(UIColor(red: 1, green: 0.78, blue: 0.38, alpha: 1), roughness: 0.16, glow: 0.25)
        case .holographic: return JewelCaseMaterials.holographic()
        }
    }

    func discMaterial() -> SCNMaterial {
        switch finish {
        case .albumPalette, .silver: return JewelCaseMaterials.metal(UIColor(red: 0.78, green: 0.79, blue: 0.82, alpha: 1), roughness: 0.22)
        case .gold: return JewelCaseMaterials.metal(UIColor(red: 0.93, green: 0.78, blue: 0.45, alpha: 1), roughness: 0.25)
        case .holographic: return JewelCaseMaterials.holographic()
        }
    }
}

private enum JewelCaseMaterials {
    static func acrylic(tint: UIColor, opacity: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = tint
        material.metalness.contents = 0.0
        material.roughness.contents = 0.06
        material.transparency = opacity
        material.transparencyMode = .dualLayer
        material.fresnelExponent = 1.6
        material.writesToDepthBuffer = false
        return material
    }

    static func smokedTray() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(red: 0.06, green: 0.05, blue: 0.04, alpha: 1)
        material.metalness.contents = 0.35
        material.roughness.contents = 0.28
        material.transparency = 0.55
        material.transparencyMode = .dualLayer
        return material
    }

    static func metal(_ color: UIColor, roughness: CGFloat, glow: CGFloat = 0) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.metalness.contents = 1.0
        material.roughness.contents = roughness
        if glow > 0 {
            material.emission.contents = color
            material.emission.intensity = glow
        }
        return material
    }

    static func holographic() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = JewelCaseTextures.holographicFoil
        material.metalness.contents = 0.85
        material.roughness.contents = 0.2
        material.emission.contents = JewelCaseTextures.holographicFoil
        material.emission.intensity = 0.12
        return material
    }

    static func neon(_ color: UIColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = color
        material.emission.contents = color
        material.emission.intensity = 2.5
        return material
    }

    static func printed(_ image: UIImage) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = image
        material.metalness.contents = 0.0
        material.roughness.contents = 0.45
        material.isDoubleSided = false
        return material
    }
}

private enum JewelCaseTextures {
    /// Rainbow foil used for holographic edges, discs and seals.
    static let holographicFoil: UIImage = {
        let size = CGSize(width: 512, height: 64)
        return UIGraphicsImageRenderer(size: size).image { context in
            let colors = [
                UIColor(red: 0.45, green: 0.02, blue: 0.9, alpha: 1),
                UIColor(red: 0.05, green: 0.9, blue: 0.4, alpha: 1),
                UIColor(red: 0.8, green: 0.9, blue: 0.1, alpha: 1),
                UIColor(red: 0.05, green: 0.8, blue: 0.85, alpha: 1),
                UIColor(red: 0.9, green: 0.12, blue: 0.6, alpha: 1),
                UIColor(red: 0.45, green: 0.02, blue: 0.9, alpha: 1)
            ].map(\.cgColor) as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) else { return }
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: 0), options: [])
        }
    }()

    /// A dark studio with soft coloured light panels, used for reflections on the acrylic and metal.
    static func studioEnvironment(accent: UIColor) -> UIImage {
        let size = CGSize(width: 512, height: 256)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor(red: 0.04, green: 0.03, blue: 0.06, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let panels: [(CGRect, UIColor)] = [
                (CGRect(x: 40, y: 30, width: 120, height: 70), UIColor(red: 1, green: 0.86, blue: 0.63, alpha: 1)),
                (CGRect(x: 230, y: 20, width: 40, height: 200), UIColor(red: 0.75, green: 0.86, blue: 1, alpha: 1)),
                (CGRect(x: 330, y: 60, width: 110, height: 60), accent),
                (CGRect(x: 120, y: 160, width: 160, height: 40), UIColor(red: 0.62, green: 1, blue: 0.86, alpha: 0.7))
            ]
            for (rect, color) in panels {
                color.setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: 12).fill()
            }
        }
    }

    /// The numbered edition label: one large number instead of lots of tiny print.
    static func editionLabel(number: Int?, tierName: String, accent: UIColor) -> UIImage {
        let size = CGSize(width: 530, height: 440)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor(red: 0.08, green: 0.075, blue: 0.09, alpha: 0.92).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            accent.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width, height: 10))

            let small: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 40, weight: .heavy),
                .foregroundColor: UIColor(white: 0.92, alpha: 1),
                .kern: 6
            ]
            ("NO." as NSString).draw(at: CGPoint(x: 36, y: 44), withAttributes: small)

            let numberText = number.map { String(format: "%03d", $0) } ?? "—"
            let big: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 210, weight: .black),
                .foregroundColor: accent
            ]
            (numberText as NSString).draw(at: CGPoint(x: 28, y: 92), withAttributes: big)

            let footer: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 30, weight: .bold),
                .foregroundColor: UIColor(white: 0.75, alpha: 1),
                .kern: 4
            ]
            ("LIMITED \(tierName)" as NSString).draw(at: CGPoint(x: 36, y: 370), withAttributes: footer)
        }
    }
}

private extension UIColor {
    func blended(with other: UIColor, amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(
            red: r1 + (r2 - r1) * amount,
            green: g1 + (g2 - g1) * amount,
            blue: b1 + (b2 - b1) * amount,
            alpha: a1 + (a2 - a1) * amount
        )
    }
}
