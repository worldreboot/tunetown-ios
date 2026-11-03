import SceneKit
import SwiftUI
import UIKit

/// Prototype: a drop shown as a 3D CD jewel case.
///
/// Uses the original Blender designs exported to TuneTown/JewelCases (one per rarity tier, see
/// scripts/jewel-cases/export_jewel_cases.py). At runtime the drop's album art goes on the disc
/// print, the design's text (artist, song, album, edition number, seal print) is rebuilt with the
/// drop's details in the same place and font, and the effects USD can't carry (clear acrylic,
/// holographic foil, metallic coatings) are recreated in SceneKit. If a design isn't bundled, a
/// simplified case is built in code instead (1 SceneKit unit = 10 cm in both).
/// Drag to turn the case, double-tap to flip it and see the disc through the back.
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
        context.coordinator.playEntranceHaptic()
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
        /// Materials that show the album cover: the design's disc print, or the fallback insert.
        private var albumArtMaterials: [SCNMaterial] = []
        private var artTask: Task<Void, Never>?
        private var isFlipped = false
        private var dragStartEuler = SCNVector3Zero
        /// With Reduce Motion on: no idle sway, no light sweep, and the foil only shifts as the
        /// user turns the case.
        private let reduceMotion = UIAccessibility.isReduceMotionEnabled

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
                    self?.albumArtMaterials.forEach { $0.diffuse.contents = image }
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

        /// A slow sway like the Blender turntable loops (about ±20° of yaw). Off with Reduce Motion;
        /// the case still turns when dragged.
        private func startIdleSway() {
            guard !reduceMotion else { return }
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
            // Epic blooms harder so its glow spills well past the case.
            camera.bloomIntensity = isEpic ? 1.6 : 0.9
            camera.bloomThreshold = isEpic ? 0.7 : 0.85
            camera.bloomBlurRadius = isEpic ? 16 : 10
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
            if !loadOriginalDesign() {
                buildCase()
            }
            addLightSweep()
            if isEpic {
                addEpicAura()
                addEpicSparkles()
            }
            startIdleSway()
        }

        private var isEpic: Bool { style.finish == .holographic }

        /// Rare and epic: a bright band glides across the front every few seconds, the familiar
        /// "shiny card" cue. Drawn additively over the front of the case; off with Reduce Motion.
        /// Epic's is brighter and comes round more often.
        private func addLightSweep() {
            guard let sweepColor = style.lightSweepColor, !reduceMotion else { return }
            let material = JewelCaseMaterials.lightSweep(color: sweepColor, strength: isEpic ? 0.6 : 0.45)
            let plane = SCNPlane(width: cm(13.9), height: cm(12.25))
            plane.materials = [material]
            let sweepNode = SCNNode(geometry: plane)
            sweepNode.name = "Light sweep"
            // Just in front of the lid (the case is about 1 cm deep, centred on z = 0).
            sweepNode.position = cmVector(0, 0, 0.56)
            sweepNode.renderingOrder = 10
            caseNode.addChildNode(sweepNode)

            let duration: TimeInterval = 1.3
            let pass = SCNAction.customAction(duration: duration) { _, elapsed in
                // Slide the band texture from off one side to off the other.
                let progress = Float(elapsed) / Float(duration)
                material.diffuse.contentsTransform = SCNMatrix4MakeTranslation(1.1 - progress * 2.2, 0, 0)
            }
            sweepNode.runAction(.repeatForever(.sequence([pass, .wait(duration: isEpic ? 1.6 : 3.4)])))
        }

        /// Epic: a soft white glow around the case that breathes in and out, matching the white
        /// aura behind epic cards in CardView (scale 1.0–1.15, opacity 0.5–0.8, 2.6 s each way).
        /// It moves with the case. Held steady with Reduce Motion.
        private func addEpicAura() {
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = JewelCaseTextures.epicAura
            material.blendMode = .add
            material.writesToDepthBuffer = false
            material.isDoubleSided = true
            let plane = SCNPlane(width: cm(24), height: cm(24))
            plane.materials = [material]
            let auraNode = SCNNode(geometry: plane)
            auraNode.name = "Epic aura"
            auraNode.position = cmVector(0, 0, -1.5)
            auraNode.renderingOrder = -10
            caseNode.addChildNode(auraNode)

            guard !reduceMotion else {
                auraNode.opacity = 0.65
                return
            }
            auraNode.opacity = 0.5
            let grow = SCNAction.group([.scale(to: 1.15, duration: 2.6), .fadeOpacity(to: 0.8, duration: 2.6)])
            grow.timingMode = .easeInEaseOut
            let settle = SCNAction.group([.scale(to: 1.0, duration: 2.6), .fadeOpacity(to: 0.5, duration: 2.6)])
            settle.timingMode = .easeInEaseOut
            auraNode.runAction(.repeatForever(.sequence([grow, settle])))
        }

        /// Epic: white sparkles that pop off the edges of the case and drift away.
        /// Off with Reduce Motion.
        private func addEpicSparkles() {
            guard !reduceMotion else { return }
            let sparkles = SCNParticleSystem()
            sparkles.particleImage = JewelCaseTextures.sparkle
            sparkles.birthRate = 36
            sparkles.particleLifeSpan = 1.6
            sparkles.particleLifeSpanVariation = 0.6
            sparkles.emitterShape = SCNBox(width: cm(15), height: cm(13.2), length: cm(1.2), chamferRadius: 0)
            sparkles.birthLocation = .surface
            sparkles.particleSize = cm(0.32)
            sparkles.particleSizeVariation = cm(0.22)
            sparkles.particleVelocity = cm(1.4)
            sparkles.particleVelocityVariation = cm(0.8)
            sparkles.spreadingAngle = 180
            sparkles.particleAngularVelocity = 120
            sparkles.particleAngularVelocityVariation = 90
            sparkles.particleColor = .white
            // A little brightness variation so they twinkle rather than look uniform.
            sparkles.particleColorVariation = SCNVector4(0, 0, 0.3, 0)
            sparkles.blendMode = .additive
            sparkles.isLightingEnabled = false
            let fade = CAKeyframeAnimation()
            fade.values = [0, 1, 1, 0]
            fade.keyTimes = [0, 0.15, 0.7, 1]
            sparkles.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
            caseNode.addParticleSystem(sparkles)
        }

        /// Epic: a short, heavy-then-bright haptic when the case appears.
        func playEntranceHaptic() {
            guard isEpic else { return }
            let heavy = UIImpactFeedbackGenerator(style: .heavy)
            heavy.prepare()
            heavy.impactOccurred()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                heavy.impactOccurred(intensity: 0.7)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }

        // MARK: Original design

        /// Loads this tier's exported Blender design. Returns false if it isn't bundled or can't be read.
        private func loadOriginalDesign() -> Bool {
            let name = "JewelCase-\(style.tierKey)"
            guard let modelURL = Bundle.main.url(forResource: name, withExtension: "usdz"),
                  let metadataURL = Bundle.main.url(forResource: name, withExtension: "json"),
                  let metadataData = try? Data(contentsOf: metadataURL),
                  let design = try? JSONDecoder().decode(JewelCaseDesign.self, from: metadataData),
                  let modelScene = try? SCNScene(url: modelURL, options: nil) else {
                return false
            }

            let content = SCNNode()
            for child in modelScene.rootNode.childNodes {
                content.addChildNode(child)
            }

            // The design faces +Z (Blender's front). If the importer converted it to Y-up, the
            // case's thin axis is Y; turn it back so the front faces the camera.
            let (rawMin, rawMax) = content.boundingBox
            let rawExtents = SCNVector3(rawMax.x - rawMin.x, rawMax.y - rawMin.y, rawMax.z - rawMin.z)
            if rawExtents.y < rawExtents.x && rawExtents.y < rawExtents.z {
                content.eulerAngles.x = .pi / 2
            }

            // Centre it and scale it to the same size as the fallback case (14.2 cm wide).
            let oriented = SCNNode()
            oriented.addChildNode(content)
            let (boundsMin, boundsMax) = oriented.boundingBox
            let width = max(boundsMax.x - boundsMin.x, boundsMax.y - boundsMin.y)
            guard width > 0 else { return false }
            oriented.pivot = SCNMatrix4MakeTranslation(
                (boundsMin.x + boundsMax.x) / 2,
                (boundsMin.y + boundsMax.y) / 2,
                (boundsMin.z + boundsMax.z) / 2
            )
            let scale = Float(cm(14.2)) / width
            oriented.scale = SCNVector3(scale, scale, scale)
            caseNode.addChildNode(oriented)

            applyMaterialRoles(in: content, design: design)
            addTexts(in: content, design: design)
            return true
        }

        private func applyMaterialRoles(in root: SCNNode, design: JewelCaseDesign) {
            root.enumerateHierarchy { node, _ in
                guard let geometry = node.geometry else { return }
                geometry.materials = geometry.materials.map { material in
                    guard let info = design.material(named: material.name) else { return material }
                    return self.material(replacing: material, info: info)
                }
            }
        }

        /// Recreates the effects USD can't carry; everything else keeps its exported material.
        private func material(replacing material: SCNMaterial, info: JewelCaseDesign.MaterialInfo) -> SCNMaterial {
            let roles = Set(info.roles)
            let tint = info.values.baseColor ?? .white
            let original = info.original.lowercased()

            if roles.contains("albumArt") {
                material.lightingModel = .physicallyBased
                material.diffuse.contents = style.placeholderColor
                material.roughness.contents = 0.4
                albumArtMaterials.append(material)
                return material
            }
            if roles.contains("holographic") {
                // The Tune64 icon decal carries its own texture; keep it.
                if original.contains("decal") {
                    material.lightingModel = .physicallyBased
                    return material
                }
                return iridescentIfEpic(JewelCaseMaterials.holographic())
            }
            if roles.contains("acrylic") {
                let isLid = original.contains("front cover")
                let acrylic = JewelCaseMaterials.acrylic(tint: tint, opacity: isLid ? 0.08 : 0.3)
                // The case body shifts colour on epic; the lid and clear labels stay clear so
                // the art and edition number read.
                let isClearPrint = original.contains("polyester") || original.contains("vellum")
                return isLid || isClearPrint ? acrylic : iridescentIfEpic(acrylic)
            }
            if roles.contains("tray") {
                return JewelCaseMaterials.smokedTray()
            }
            if roles.contains("discCoating") {
                return JewelCaseMaterials.metal(tint, roughness: 0.27)
            }
            if roles.contains("gold") {
                return JewelCaseMaterials.metal(tint, roughness: CGFloat(info.values.roughness ?? 0.2), glow: 0.15)
            }
            if roles.contains("neon") {
                return JewelCaseMaterials.neon(info.values.emissionColor ?? tint)
            }
            material.lightingModel = .physicallyBased
            return material
        }

        /// Epic gets a finish whose colour shifts with the viewing angle, so it's a different
        /// material family from rare's gold rather than "more gold".
        private func iridescentIfEpic(_ material: SCNMaterial) -> SCNMaterial {
            guard style.finish == .holographic else { return material }
            material.shaderModifiers = [.surface: JewelCaseMaterials.iridescentShader(animated: !reduceMotion)]
            return material
        }

        /// Rebuilds the design's text with this drop's details, in the same place and font.
        private func addTexts(in root: SCNNode, design: JewelCaseDesign) {
            let number = card.craftNumber.map { String(format: "%02d", $0) } ?? "01"
            let initials = card.artistName
                .split(separator: " ")
                .prefix(2)
                .compactMap(\.first)
                .map { String($0).uppercased() }
                .joined()
            let replacements = [
                "{ARTIST}": card.artistName.uppercased(),
                "{TRACK}": card.trackName.uppercased(),
                "{track}": card.trackName,
                "{album}": card.albumName ?? card.trackName,
                "{INITIALS}": initials.isEmpty ? "T" : initials,
                "{NUM}": number
            ]
            for spec in design.texts {
                guard let anchor = root.childNode(withName: spec.anchor, recursively: true) else { continue }
                var string = spec.template
                for (token, value) in replacements {
                    string = string.replacingOccurrences(of: token, with: value)
                }
                // The epic design started as a gold edition; say what it is.
                if isEpic {
                    string = string.replacingOccurrences(of: "GOLD", with: "EPIC")
                }
                anchor.addChildNode(textNode(string, spec: spec))
            }
        }

        private func textNode(_ string: String, spec: JewelCaseDesign.TextSpec) -> SCNNode {
            // SCNText tessellates poorly at tiny point sizes, so build it at 10 and scale down.
            let buildSize: CGFloat = 10
            let depth = max(CGFloat(spec.extrude) * 2, 0.002) / CGFloat(spec.size) * buildSize
            let geometry = SCNText(string: string, extrusionDepth: depth)
            geometry.font = JewelCaseFonts.monument(size: buildSize)
            geometry.flatness = 0.05
            geometry.materials = [textMaterial(spec)]

            let node = SCNNode(geometry: geometry)
            let (textMin, textMax) = geometry.boundingBox
            var scale = Float(spec.size) / Float(buildSize)
            let width = (textMax.x - textMin.x) * scale
            if width > Float(spec.fitWidth), width > 0 {
                scale *= Float(spec.fitWidth) / width
            }
            node.scale = SCNVector3(scale, scale, scale)

            // Match the original text's bounds: left, centre or right edge, and its bottom.
            let x: Float
            switch spec.align {
            case "CENTER":
                x = Float(spec.boundsMin[0] + spec.boundsMax[0]) / 2 - (textMin.x + textMax.x) / 2 * scale
            case "RIGHT":
                x = Float(spec.boundsMax[0]) - textMax.x * scale
            default:
                x = Float(spec.boundsMin[0]) - textMin.x * scale
            }
            node.position = SCNVector3(
                x,
                Float(spec.boundsMin[1]) - textMin.y * scale,
                -(textMax.z - textMin.z) * scale / 2
            )
            return node
        }

        private func textMaterial(_ spec: JewelCaseDesign.TextSpec) -> SCNMaterial {
            let color = spec.material.baseColor ?? UIColor(red: 0.94, green: 0.95, blue: 0.77, alpha: 1)
            // Text that must stay readable at every angle uses an unlit glowing material, since lit
            // metal lettering goes dark when the case is turned:
            // - rare: all of the case text glows gold (in the design's gold);
            // - epic: the artist and song title glow white, like the white title glow on epic cards.
            let isHeadline = spec.template.contains("{ARTIST}") || spec.template.contains("{track}")
            if style.finish == .gold || (isEpic && isHeadline) {
                let glowColor = isEpic ? UIColor.white : color
                let material = SCNMaterial()
                material.lightingModel = .constant
                material.diffuse.contents = glowColor
                material.emission.contents = glowColor
                material.emission.intensity = isEpic ? 0.6 : (isHeadline ? 0.5 : 0.35)
                return material
            }
            if spec.materialRoles.contains("gold") {
                return JewelCaseMaterials.metal(color, roughness: CGFloat(spec.material.roughness ?? 0.2), glow: 0.2)
            }
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            material.diffuse.contents = color
            material.metalness.contents = spec.material.metallic ?? 0
            material.roughness.contents = spec.material.roughness ?? 0.4
            material.emission.contents = color
            material.emission.intensity = 0.15
            return material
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
            let shell = iridescentIfEpic(JewelCaseMaterials.acrylic(tint: style.shellTint, opacity: 0.32))
            let wall = iridescentIfEpic(JewelCaseMaterials.acrylic(tint: style.shellTint, opacity: 0.45))
            let tray = JewelCaseMaterials.smokedTray()
            let edge = iridescentIfEpic(style.edgeMaterial())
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
            albumArtMaterials.append(insertMaterial)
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
    /// Picks the bundled design: JewelCase-<tierKey>.usdz/.json.
    let tierKey: String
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

        tierKey = normalizeRarity(card.rarityTier)
        switch tierKey {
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

    /// Colour of the light sweep; nil for tiers without one.
    var lightSweepColor: UIColor? {
        switch finish {
        case .gold: return UIColor(red: 1, green: 0.84, blue: 0.55, alpha: 1)
        case .holographic: return UIColor(white: 1, alpha: 1)
        case .albumPalette, .silver: return nil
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

    /// Surface shader modifier: blends in a rainbow whose hue depends on how directly the surface
    /// faces the camera, like iridescent foil, with a glow that's strongest at grazing angles.
    /// When animated, the hue drifts over time and the glow pulses.
    static func iridescentShader(animated: Bool) -> String {
        let drift = animated ? "scn_frame.time * 0.08" : "0.0"
        let pulse = animated ? "(1.0 + 0.4 * sin(scn_frame.time * 3.0))" : "1.0"
        return """
        float3 iridNormal = normalize(_surface.normal);
        float3 iridView = normalize(_surface.view);
        float iridFacing = 1.0 - saturate(abs(dot(iridNormal, iridView)));
        float iridHue = fract(iridFacing * 1.8 + \(drift));
        float3 iridColor = saturate(abs(fmod(iridHue * 6.0 + float3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0);
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, iridColor, 0.75);
        _surface.emission.rgb += iridColor * (0.25 + iridFacing * 0.8) * \(pulse);
        """
    }

    /// Additive band for the light sweep; its texture is slid across by an action.
    /// `strength` is the band's peak brightness (0–1).
    static func lightSweep(color: UIColor, strength: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = JewelCaseTextures.sweepBand(color: color, strength: strength)
        // Clamped so the black edges show when the band is slid off the plane.
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp
        material.blendMode = .add
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = false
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
    /// Epic's halo: a soft white glow around the case outline, like the white aura behind epic
    /// cards. Dark in the middle so it doesn't shine through the clear case.
    static let epicAura: UIImage = {
        let side: CGFloat = 512
        // The plane is 24 cm square and the case is 14.2 × 12.5 cm.
        let caseSize = CGSize(width: side * 14.2 / 24, height: side * 12.5 / 24)
        let caseRect = CGRect(
            x: (side - caseSize.width) / 2,
            y: (side - caseSize.height) / 2,
            width: caseSize.width,
            height: caseSize.height
        )
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            // Stacked translucent outlines add up to a falloff that's brightest at the case edge;
            // the largest one stays inside the plane so the glow never ends in a hard edge.
            cg.setBlendMode(.plusLighter)
            // 30 steps of 1.6 px: a halo about 2 cm wide around the case, similar in proportion to
            // the 35 pt blur around epic cards.
            UIColor(white: 1, alpha: 0.035).setFill()
            for step in 0..<30 {
                let spread = CGFloat(step) * 1.6
                UIBezierPath(roundedRect: caseRect.insetBy(dx: -spread, dy: -spread), cornerRadius: 12 + spread).fill()
            }
            cg.setBlendMode(.normal)
            UIColor.black.setFill()
            UIBezierPath(roundedRect: caseRect.insetBy(dx: 6, dy: 6), cornerRadius: 10).fill()
        }
    }()

    /// A four-point star with a soft core, for epic's sparkles.
    static let sparkle: UIImage = {
        let size = CGSize(width: 64, height: 64)
        return UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            let center = CGPoint(x: 32, y: 32)
            let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: 12, options: [])
            }
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: 30, y: 2, width: 4, height: 60)).fill()
            UIBezierPath(ovalIn: CGRect(x: 2, y: 30, width: 60, height: 4)).fill()
        }
    }()

    /// A soft diagonal stripe on black (black adds nothing under additive blending).
    static func sweepBand(color: UIColor, strength: CGFloat) -> UIImage {
        let size = CGSize(width: 512, height: 512)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let colors = [
                UIColor.black.cgColor,
                color.withAlphaComponent(1).blended(with: .black, amount: 1 - strength).cgColor,
                UIColor.black.cgColor
            ] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.4, 0.5, 0.6]) else { return }
            context.cgContext.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: size.height),
                end: CGPoint(x: size.width, y: 0),
                options: []
            )
        }
    }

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

/// Sidecar written next to each exported design by export_jewel_cases.py.
private struct JewelCaseDesign: Decodable {
    /// Principled BSDF values from Blender. Colours are linear in the file; these are sRGB.
    struct MaterialValues: Decodable {
        let baseColor: UIColor?
        let metallic: CGFloat?
        let roughness: CGFloat?
        let emissionColor: UIColor?

        private enum CodingKeys: String, CodingKey {
            case baseColor, metallic, roughness, emissionColor
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            baseColor = try container.decodeIfPresent([Double].self, forKey: .baseColor).flatMap(Self.color)
            metallic = try container.decodeIfPresent(Double.self, forKey: .metallic).map { CGFloat($0) }
            roughness = try container.decodeIfPresent(Double.self, forKey: .roughness).map { CGFloat($0) }
            emissionColor = try container.decodeIfPresent([Double].self, forKey: .emissionColor).flatMap(Self.color)
        }

        private static func color(_ linear: [Double]) -> UIColor? {
            guard linear.count >= 3 else { return nil }
            let srgb = linear.prefix(3).map { CGFloat(pow(max(0, $0), 1 / 2.2)) }
            return UIColor(red: srgb[0], green: srgb[1], blue: srgb[2], alpha: 1)
        }
    }

    struct MaterialInfo: Decodable {
        let original: String
        let roles: [String]
        let values: MaterialValues

        private enum CodingKeys: String, CodingKey {
            case original, roles
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            original = try container.decode(String.self, forKey: .original)
            roles = try container.decode([String].self, forKey: .roles)
            values = try MaterialValues(from: decoder)
        }
    }

    struct TextSpec: Decodable {
        let anchor: String
        let template: String
        let size: Double
        let extrude: Double
        let align: String
        let boundsMin: [Double]
        let boundsMax: [Double]
        let fitWidth: Double
        let materialRoles: [String]
        let material: MaterialValues
    }

    let texts: [TextSpec]
    let materials: [String: MaterialInfo]

    /// Exported material names are plain ASCII; importers may add suffixes, so allow a prefix match.
    func material(named name: String?) -> MaterialInfo? {
        guard let name, !name.isEmpty else { return nil }
        if let exact = materials[name] {
            return exact
        }
        return materials.first { name.hasPrefix($0.key) }?.value
    }
}

private enum JewelCaseFonts {
    /// The designs use Monument Extended, which the app already bundles.
    static func monument(size: CGFloat) -> UIFont {
        let names = ["MonumentExtended-Regular", "MonumentExtended", "monument-extended", "Monument Extended", "Monument Extended Regular"]
        for name in names {
            if let font = UIFont(name: name, size: size) {
                return font
            }
        }
        return UIFont.systemFont(ofSize: size, weight: .black)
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
