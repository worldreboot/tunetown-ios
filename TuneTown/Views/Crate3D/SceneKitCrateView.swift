import SwiftUI
import SceneKit
import UIKit

/// What a crate shows: the artist's photo and name on the front label, and optional cover art for
/// the record sleeves sticking out of the top (plain dark sleeves when there is none).
struct Crate3DConfiguration: Equatable {
    let imageUrl: String?
    let artistName: String
    var cardPreviews: [Crate3DCardPreview] = []
}

struct Crate3DCardPreview: Equatable {
    let id: String
    let imageUrl: String?
}

/// How the crate is framed and how much rendering it may cost.
enum CrateSceneStyle: Equatable {
    /// Small crates in lists (Home, the store): 30 fps and lighter antialiasing.
    case thumbnail
    /// One larger crate on screen, like the buy popup.
    case showcase
    /// The opening screen: room above the crate for the cards to rise into.
    case stage
}

/// The opening, as the 3D scene plays it.
enum CrateScenePhase: Equatable {
    /// Gently swaying, waiting to be opened.
    case idle
    /// The crate hops, the sleeves part and warm light spills out.
    case opening
    /// Opened, but the cards aren't dealt yet: the crate rattles until they are.
    case waiting
    /// The face-down cards rise out of the crate and fan out.
    case rising
}

/// A wooden vinyl record crate in SceneKit: the modelled crate (`RecordCrateModel`) with the
/// artist's photo pasted on the front as a label under a "TUNE64" stencil, and record sleeves
/// standing up out of the open top. It replaces the old foil pack everywhere a crate is shown.
struct SceneKitCrateView: UIViewRepresentable {
    let configuration: Crate3DConfiguration
    var style: CrateSceneStyle = .thumbnail
    var phase: CrateScenePhase = .idle
    /// -1...1 on each axis, from the player dragging the crate.
    var tilt: CGPoint = .zero
    /// 0...1 while the player is swiping up to open: the lid lifts a little with the finger.
    var lift: CGFloat = 0

    func makeCoordinator() -> Coordinator {
        Coordinator(style: style)
    }

    func makeUIView(context: Context) -> CrateSCNView {
        let view = CrateSCNView()
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.rendersContinuously = false
        switch style {
        case .thumbnail:
            // Lists can hold many crates: render less often, with cheaper antialiasing, and at no
            // more than 2x so a row of crates doesn't cost a full-resolution 3D view each.
            view.preferredFramesPerSecond = 30
            view.antialiasingMode = .multisampling2X
            view.contentScaleFactor = min(UIScreen.main.scale, 2)
        case .showcase, .stage:
            view.preferredFramesPerSecond = 60
            view.antialiasingMode = .multisampling4X
        }
        view.scene = context.coordinator.scene
        context.coordinator.apply(configuration: configuration)
        context.coordinator.apply(phase: phase, tilt: tilt, lift: lift)
        return view
    }

    func updateUIView(_ view: CrateSCNView, context: Context) {
        context.coordinator.apply(configuration: configuration)
        context.coordinator.apply(phase: phase, tilt: tilt, lift: lift)
    }

    static func dismantleUIView(_ view: CrateSCNView, coordinator: Coordinator) {
        view.scene?.isPaused = true
    }

    @MainActor
    final class Coordinator {
        let scene = SCNScene()
        private let style: CrateSceneStyle

        private let cameraNode = SCNNode()
        private let swayNode = SCNNode()
        private let tiltNode = SCNNode()
        private let crateNode = SCNNode()
        private let sleevesNode = SCNNode()
        private let cardsNode = SCNNode()
        private let glowNode = SCNNode()
        private let shadowNode = SCNNode()
        private let interiorLight = SCNNode()
        private let discNode = SCNNode()
        /// The modelled crate's lid, popped off when it opens. Nil for the crate drawn from boxes,
        /// which is open at the top.
        private var lidNode: SCNNode?
        private var lidRest = SCNVector3Zero
        /// While the lid is on, the sleeves are squashed down so they fit inside the closed crate.
        private let closedSleeveScale = SCNVector3(1, 0.38, 1)

        private let frontMaterial = SCNMaterial()
        private var sleeveNodes: [SCNNode] = []
        private var sleeveRest: [(position: SCNVector3, angles: SCNVector3)] = []
        private var sleeveOpen: [(position: SCNVector3, angles: SCNVector3)] = []
        private var discRest = SCNVector3Zero
        private var cardNodes: [SCNNode] = []

        private var currentFrontKey: String?
        private var currentSleeveKey = ""
        private var currentPhase: CrateScenePhase?

        // Crate size in scene units. The crate's origin is the middle of its floor.
        private let width: CGFloat = 1.46
        private let height: CGFloat = 0.98
        private let depth: CGFloat = 1.12
        private let board: CGFloat = 0.055
        private let sleeveSize: CGFloat = 1.24
        private let sleeveWidth: CGFloat = 1.18
        private let sleeveThickness: CGFloat = 0.022
        private let sleeveCount = 10
        private let cardCount = 10
        private let restYaw: Float = 0.38
        private let openYaw: Float = 0.12

        init(style: CrateSceneStyle) {
            self.style = style
            buildScene()
        }

        // MARK: Building

        private func buildScene() {
            scene.background.contents = UIColor.clear

            let camera = SCNCamera()
            camera.fieldOfView = 30
            camera.zNear = 0.1
            camera.zFar = 40
            cameraNode.camera = camera
            scene.rootNode.addChildNode(cameraNode)
            placeCamera(open: false, animated: false)

            addLights()

            shadowNode.geometry = SCNPlane(width: 2.7, height: 2.1)
            shadowNode.geometry?.firstMaterial = spotMaterial(color: .black, additive: false)
            shadowNode.eulerAngles.x = -.pi / 2
            shadowNode.position = SCNVector3(0, 0.002, 0.05)
            shadowNode.opacity = 0.75
            shadowNode.renderingOrder = -10
            scene.rootNode.addChildNode(shadowNode)

            scene.rootNode.addChildNode(swayNode)
            swayNode.addChildNode(tiltNode)
            tiltNode.addChildNode(crateNode)
            crateNode.eulerAngles.y = restYaw

            buildCrate()
            buildSleeves()

            interiorLight.light = SCNLight()
            interiorLight.light?.type = .omni
            interiorLight.light?.color = UIColor(red: 1, green: 0.72, blue: 0.38, alpha: 1)
            interiorLight.light?.intensity = 0
            interiorLight.light?.attenuationStartDistance = 0.2
            interiorLight.light?.attenuationEndDistance = 2.6
            interiorLight.position = SCNVector3(0, Float(height) * 0.8, 0)
            crateNode.addChildNode(interiorLight)

            if style == .stage {
                glowNode.geometry = SCNPlane(width: 2.8, height: 2.4)
                glowNode.geometry?.firstMaterial = spotMaterial(color: UIColor(red: 1, green: 0.78, blue: 0.45, alpha: 1), additive: true)
                glowNode.position = SCNVector3(0, Float(height) + 0.35, 0)
                glowNode.constraints = [SCNBillboardConstraint()]
                glowNode.opacity = 0
                glowNode.renderingOrder = 20
                scene.rootNode.addChildNode(glowNode)

                scene.rootNode.addChildNode(cardsNode)
                buildCards()
            }

            applyIdle(animated: false)
        }

        private func addLights() {
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.color = UIColor(red: 1, green: 0.9, blue: 0.8, alpha: 1)
            ambient.light?.intensity = 360
            scene.rootNode.addChildNode(ambient)

            // Warm key light from the upper left, in front.
            let key = SCNNode()
            key.light = SCNLight()
            key.light?.type = .directional
            key.light?.color = UIColor(red: 1, green: 0.94, blue: 0.84, alpha: 1)
            key.light?.intensity = 1050
            key.eulerAngles = SCNVector3(-0.8, -0.6, 0)
            scene.rootNode.addChildNode(key)

            // A cool violet rim from behind picks out the edges against the dark app.
            let rim = SCNNode()
            rim.light = SCNLight()
            rim.light?.type = .omni
            rim.light?.color = UIColor(red: 0.72, green: 0.64, blue: 1, alpha: 1)
            rim.light?.intensity = 750
            rim.position = SCNVector3(2.4, 2.6, -2.6)
            scene.rootNode.addChildNode(rim)

            let fill = SCNNode()
            fill.light = SCNLight()
            fill.light?.type = .omni
            fill.light?.color = UIColor(red: 1, green: 0.85, blue: 0.7, alpha: 1)
            fill.light?.intensity = 260
            fill.position = SCNVector3(2.6, 0.3, 3.2)
            scene.rootNode.addChildNode(fill)
        }

        private func buildCrate() {
            configureWood(frontMaterial)
            guard let model = RecordCrateModel.makeInstance() else {
                buildBoxCrate()
                return
            }
            crateNode.addChildNode(model.node)
            if let lid = model.lid {
                lidNode = lid
                lidRest = lid.position
            }
            // The artist's label goes where the model's flat front face was.
            let face = SCNPlane(width: model.frontSize.width, height: model.frontSize.height)
            frontMaterial.diffuse.contents = CrateTextures.blankFront
            face.firstMaterial = frontMaterial
            let faceNode = SCNNode(geometry: face)
            faceNode.position = model.frontCenter
            crateNode.addChildNode(faceNode)
        }

        /// The crate drawn from plain boxes: only used if the model can't be loaded.
        private func buildBoxCrate() {
            let boards = CrateTextures.honeyBoards
            let outer = { (index: Int) in self.woodMaterial(boards[index % boards.count]) }
            let inner = { (index: Int) in self.woodMaterial(boards[index % boards.count], shade: 0.62) }
            let edge = woodMaterial(CrateTextures.endGrain)
            let post = woodMaterial(CrateTextures.walnutBoard, shade: 0.8)

            // Floor.
            let floor = SCNBox(width: width - board * 2, height: board, length: depth - board * 2, chamferRadius: 0)
            floor.firstMaterial = woodMaterial(CrateTextures.walnutBoard, shade: 0.55)
            let floorNode = SCNNode(geometry: floor)
            floorNode.position = SCNVector3(0, Float(board / 2), 0)
            crateNode.addChildNode(floorNode)

            // Front panel: one solid board carrying the label and stencil.
            let front = SCNBox(width: width, height: height, length: board, chamferRadius: 0.012)
            frontMaterial.diffuse.contents = CrateTextures.blankFront
            configureWood(frontMaterial)
            front.materials = [frontMaterial, edge, inner(0), edge, edge, edge]
            let frontNode = SCNNode(geometry: front)
            frontNode.position = SCNVector3(0, Float(height / 2), Float(depth / 2 - board / 2))
            crateNode.addChildNode(frontNode)

            // Back and sides: three slats each, with gaps you can see the sleeves through. The
            // gap under the top slat on each side is wider: it's the handhold.
            let gap: CGFloat = 0.05
            let slatHeight = (height - gap * 2 - 0.02) / 3
            for row in 0..<3 {
                let extra: CGFloat = row == 2 ? 0.02 : 0
                let y = Float(slatHeight / 2 + CGFloat(row) * (slatHeight + gap) + extra)

                let back = SCNBox(width: width, height: slatHeight, length: board, chamferRadius: 0.01)
                back.materials = [inner(row + 1), edge, outer(row + 1), edge, edge, edge]
                let backNode = SCNNode(geometry: back)
                backNode.position = SCNVector3(0, y, Float(-depth / 2 + board / 2))
                crateNode.addChildNode(backNode)

                for side in [-1, 1] {
                    let slat = SCNBox(width: board, height: slatHeight, length: depth - board * 2, chamferRadius: 0.01)
                    let outside = outer(row + side + 3)
                    let inside = inner(row + side + 3)
                    slat.materials = side > 0
                        ? [edge, outside, edge, inside, edge, edge]
                        : [edge, inside, edge, outside, edge, edge]
                    let slatNode = SCNNode(geometry: slat)
                    slatNode.position = SCNVector3(Float(CGFloat(side) * (width / 2 - board / 2)), y, 0)
                    crateNode.addChildNode(slatNode)
                }
            }

            // Corner posts inside, holding the slats together.
            let postSize: CGFloat = 0.075
            for x in [-1, 1] {
                for z in [-1, 1] {
                    let box = SCNBox(width: postSize, height: height - 0.01, length: postSize, chamferRadius: 0.006)
                    box.firstMaterial = post
                    let node = SCNNode(geometry: box)
                    node.position = SCNVector3(
                        Float(CGFloat(x) * (width / 2 - board - postSize / 2)),
                        Float(height / 2),
                        Float(CGFloat(z) * (depth / 2 - board - postSize / 2))
                    )
                    crateNode.addChildNode(node)
                }
            }

            // Steel corner brackets on the front, slightly proud of the wood.
            let bracketMaterial = SCNMaterial()
            bracketMaterial.lightingModel = .blinn
            bracketMaterial.diffuse.contents = UIColor(red: 0.24, green: 0.23, blue: 0.24, alpha: 1)
            bracketMaterial.specular.contents = UIColor(white: 0.85, alpha: 1)
            bracketMaterial.shininess = 0.55
            let bracketSize: CGFloat = 0.15
            for x in [-1, 1] {
                for y in [0, 1] {
                    let box = SCNBox(width: bracketSize, height: bracketSize, length: 0.012, chamferRadius: 0.004)
                    box.firstMaterial = bracketMaterial
                    let node = SCNNode(geometry: box)
                    node.position = SCNVector3(
                        Float(CGFloat(x) * (width / 2 - bracketSize / 2 + 0.004)),
                        Float(y == 0 ? bracketSize / 2 - 0.004 : height - bracketSize / 2 + 0.004),
                        Float(depth / 2 + 0.004)
                    )
                    crateNode.addChildNode(node)
                }
            }
        }

        private func buildSleeves() {
            crateNode.addChildNode(sleevesNode)
            var random = SeededRandom(seed: 2024)
            let plain = CrateTextures.plainSleeves
            let edgeMaterial = SCNMaterial()
            edgeMaterial.lightingModel = .blinn
            edgeMaterial.diffuse.contents = CrateTextures.sleeveEdgeColor
            edgeMaterial.specular.contents = UIColor(white: 0.1, alpha: 1)

            // Sleeves stand on the floor and lean back against each other, like a crate someone
            // has been flipping through. Bottoms run from the back to just behind the front panel.
            let restBack: CGFloat = -0.34
            let restFront: CGFloat = 0.43
            let restSpacing = (restFront - restBack) / CGFloat(sleeveCount - 1)
            let half = sleeveCount / 2

            for index in 0..<sleeveCount {
                let box = SCNBox(width: sleeveWidth, height: sleeveSize, length: sleeveThickness, chamferRadius: 0.004)
                let face = SCNMaterial()
                face.lightingModel = .blinn
                face.diffuse.contents = plain[(index * 5 + 1) % plain.count]
                face.specular.contents = UIColor(white: 0.22, alpha: 1)
                face.shininess = 0.3
                let back = SCNMaterial()
                back.lightingModel = .blinn
                back.diffuse.contents = plain[(index * 3 + 2) % plain.count]
                box.materials = [face, edgeMaterial, back, edgeMaterial, edgeMaterial, edgeMaterial]

                let node = SCNNode(geometry: box)
                // Rotate about the bottom edge, so leaning keeps the sleeve standing on the floor.
                node.pivot = SCNMatrix4MakeTranslation(0, Float(-sleeveSize / 2), 0)

                // A couple of records are pulled up a little.
                let raised: CGFloat = index % 4 == 1 ? random.unit(in: 0.05...0.1) : 0
                let x = Float(random.unit(in: -0.01...0.01))
                let rest = (
                    position: SCNVector3(x, Float(board + raised), Float(restBack + CGFloat(index) * restSpacing)),
                    angles: SCNVector3(Float(-0.1 + random.unit(in: -0.025...0.025)), 0, Float(random.unit(in: -0.015...0.015)))
                )
                node.position = rest.position
                node.eulerAngles = rest.angles
                sleevesNode.addChildNode(node)
                sleeveNodes.append(node)
                sleeveRest.append(rest)

                // When opened, the sleeves part in the middle: the front half tips forward against
                // the front panel and the back half leans back, opening a V for the cards to rise
                // through.
                let isFront = index >= half
                let z = isFront ? 0.25 + CGFloat(index - half) * 0.03 : -0.37 + CGFloat(index) * 0.03
                sleeveOpen.append((
                    SCNVector3(x, Float(board), Float(z)),
                    SCNVector3(Float(isFront ? 0.12 : -0.12), 0, rest.angles.z)
                ))
            }

            // A record pulled halfway out, standing in front of one of the sleeves near the back.
            let disc = SCNCylinder(radius: sleeveWidth * 0.46, height: 0.006)
            let vinyl = SCNMaterial()
            vinyl.lightingModel = .blinn
            vinyl.diffuse.contents = CrateTextures.vinylDisc
            vinyl.specular.contents = UIColor(white: 0.9, alpha: 1)
            vinyl.shininess = 0.75
            let rim = SCNMaterial()
            rim.diffuse.contents = UIColor(white: 0.05, alpha: 1)
            disc.materials = [rim, vinyl, vinyl]
            discNode.geometry = disc
            // In the host sleeve's own space, where the sleeve's centre is the origin.
            discRest = SCNVector3(0.08, 0.3, Float(sleeveThickness / 2 + 0.006))
            discNode.position = discRest
            discNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            sleeveNodes[3].addChildNode(discNode)
        }

        private func buildCards() {
            let material = SCNMaterial()
            material.lightingModel = .blinn
            material.diffuse.contents = CrateTextures.cardBack
            material.emission.contents = CrateTextures.cardBack
            material.emission.intensity = 0.4
            material.specular.contents = UIColor(white: 0.35, alpha: 1)
            material.isDoubleSided = true
            for _ in 0..<cardCount {
                let plane = SCNPlane(width: 0.56, height: 0.84)
                plane.cornerRadius = 0.045
                plane.firstMaterial = material
                let node = SCNNode(geometry: plane)
                node.isHidden = true
                cardsNode.addChildNode(node)
                cardNodes.append(node)
            }
        }

        // MARK: Materials

        nonisolated fileprivate static func configureWood(_ material: SCNMaterial) {
            material.lightingModel = .blinn
            material.specular.contents = UIColor(red: 1, green: 0.9, blue: 0.75, alpha: 0.16)
            material.shininess = 0.18
            material.diffuse.mipFilter = .linear
        }

        private func woodMaterial(_ image: UIImage, shade: CGFloat = 1) -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = image
            configureWood(material)
            if shade < 1 {
                // Cheap ambient occlusion: the inside of the crate is darker.
                material.multiply.contents = UIColor(white: shade, alpha: 1)
            }
            return material
        }

        private func configureWood(_ material: SCNMaterial) {
            Self.configureWood(material)
        }

        /// A soft round spot: the shadow under the crate, or the glow that spills out of it.
        private func spotMaterial(color: UIColor, additive: Bool) -> SCNMaterial {
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = color
            material.transparent.contents = CrateTextures.softSpot
            material.transparencyMode = .aOne
            material.writesToDepthBuffer = false
            material.isDoubleSided = true
            if additive {
                material.blendMode = .add
            }
            return material
        }

        // MARK: Configuration

        func apply(configuration: Crate3DConfiguration) {
            let frontKey = "\(configuration.imageUrl ?? "")|\(configuration.artistName)"
            if frontKey != currentFrontKey {
                currentFrontKey = frontKey
                loadFront(key: frontKey, imageUrl: configuration.imageUrl, artistName: configuration.artistName)
            }

            let sleeveKey = configuration.cardPreviews.map { "\($0.id):\($0.imageUrl ?? "")" }.joined(separator: ",")
            if sleeveKey != currentSleeveKey {
                currentSleeveKey = sleeveKey
                loadSleeveCovers(configuration.cardPreviews, key: sleeveKey)
            }
        }

        private func loadFront(key: String, imageUrl: String?, artistName: String) {
            if let cached = CrateTextures.cachedFront(key: key) {
                frontMaterial.diffuse.contents = cached
                return
            }
            frontMaterial.diffuse.contents = CrateTextures.blankFront
            Task { [weak self] in
                var photo: UIImage?
                if let imageUrl, !imageUrl.isEmpty {
                    photo = await ImageService.shared.loadImage(from: imageUrl)
                }
                let loadedPhoto = photo
                // Drawing the label takes a few milliseconds: keep it off the main thread so a
                // list of crates scrolls smoothly.
                let image = await Task.detached(priority: .utility) {
                    CrateTextures.frontPanel(artistName: artistName, photo: loadedPhoto)
                }.value
                CrateTextures.storeFront(image, key: key)
                guard let self, self.currentFrontKey == key else { return }
                self.frontMaterial.diffuse.contents = image
            }
        }

        /// Puts cover art on the sleeves, front-most first. Sleeves without a cover stay plain.
        private func loadSleeveCovers(_ previews: [Crate3DCardPreview], key: String) {
            let plain = CrateTextures.plainSleeves
            for (index, node) in sleeveNodes.enumerated() {
                node.geometry?.materials.first?.diffuse.contents = plain[(index * 5 + 1) % plain.count]
            }
            let urls = previews.compactMap { $0.imageUrl }.filter { !$0.isEmpty }
            guard !urls.isEmpty else { return }

            let wanted = Array(urls.prefix(sleeveCount))
            Task { [weak self] in
                var textures: [UIImage] = []
                for (offset, url) in wanted.enumerated() {
                    guard let cover = await ImageService.shared.loadImage(from: url) else { continue }
                    let texture = await Task.detached(priority: .utility) {
                        CrateTextures.sleeveTexture(cover: cover, base: .black, seed: 700 + UInt64(offset))
                    }.value
                    textures.append(texture)
                }
                guard let self, self.currentSleeveKey == key else { return }
                for (offset, texture) in textures.enumerated() {
                    let node = self.sleeveNodes[self.sleeveNodes.count - 1 - offset]
                    node.geometry?.materials.first?.diffuse.contents = texture
                }
            }
        }

        // MARK: Phases

        func apply(phase: CrateScenePhase, tilt: CGPoint, lift: CGFloat) {
            if phase != currentPhase {
                let previous = currentPhase
                currentPhase = phase
                switch phase {
                case .idle:
                    if previous != nil { applyIdle(animated: true) }
                case .opening:
                    applyOpening()
                case .waiting:
                    if previous != .opening { applyOpening() }
                    applyWaiting()
                case .rising:
                    if previous == nil || previous == .idle { applyOpening() }
                    applyRising()
                }
            }

            guard phase == .idle else { return }
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.12
            tiltNode.eulerAngles = SCNVector3(
                Float(-tilt.y * 0.22 - lift * 0.1),
                Float(tilt.x * 0.42),
                Float(-tilt.x * 0.05)
            )
            if let lidNode {
                // The lid creaks up and tips back a little with the finger.
                lidNode.position = SCNVector3(lidRest.x, lidRest.y + Float(lift * 0.07), lidRest.z - Float(lift * 0.02))
                lidNode.eulerAngles = SCNVector3(Float(-lift * 0.12), 0, 0)
            } else {
                sleevesNode.position = SCNVector3(0, Float(lift * 0.16), 0)
            }
            if style == .stage {
                glowNode.opacity = lift * 0.45
                interiorLight.light?.intensity = lift * 420
            }
            SCNTransaction.commit()
        }

        private func placeCamera(open: Bool, animated: Bool) {
            let target: Float
            let distance: Float
            let pitch: Float
            switch (style, open) {
            case (.stage, true):
                target = 1.32
                distance = 8.4
                pitch = 0.2
            case (.stage, false):
                target = 0.78
                distance = 5.9
                pitch = 0.24
            case (.thumbnail, _), (.showcase, _):
                target = 0.7
                distance = 5.3
                pitch = 0.23
            }
            if animated {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = 0.9
                SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            }
            cameraNode.position = SCNVector3(0, target + distance * sin(pitch), distance * cos(pitch))
            cameraNode.eulerAngles = SCNVector3(-pitch, 0, 0)
            if animated {
                SCNTransaction.commit()
            }
        }

        private func applyIdle(animated: Bool) {
            swayNode.removeAllActions()
            crateNode.removeAllActions()
            crateNode.removeAllAnimations()
            discNode.removeAllActions()
            for node in sleeveNodes { node.removeAllActions() }
            for node in cardNodes {
                node.removeAllActions()
                node.isHidden = true
            }
            glowNode.removeAllActions()
            sleevesNode.removeAllActions()
            // With the lid on, the sleeves are squashed down inside and hidden.
            sleevesNode.scale = lidNode == nil ? SCNVector3(1, 1, 1) : closedSleeveScale
            sleevesNode.isHidden = lidNode != nil
            if let lidNode {
                lidNode.removeAllActions()
                lidNode.isHidden = false
                lidNode.opacity = 1
            }

            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 0.35 : 0
            if let lidNode {
                lidNode.position = lidRest
                lidNode.eulerAngles = SCNVector3Zero
            }
            swayNode.position = SCNVector3Zero
            swayNode.eulerAngles = SCNVector3Zero
            crateNode.position = SCNVector3Zero
            crateNode.eulerAngles = SCNVector3(0, restYaw, 0)
            crateNode.scale = SCNVector3(1, 1, 1)
            for (index, node) in sleeveNodes.enumerated() {
                node.position = sleeveRest[index].position
                node.eulerAngles = sleeveRest[index].angles
            }
            discNode.position = discRest
            glowNode.opacity = 0
            interiorLight.light?.intensity = 0
            SCNTransaction.commit()
            placeCamera(open: false, animated: animated)

            // Gentle float and sway. Crates in a list start at different points so they don't
            // move in lockstep.
            let up = SCNAction.moveBy(x: 0, y: 0.03, z: 0, duration: 1.3)
            up.timingMode = .easeInEaseOut
            let down = SCNAction.moveBy(x: 0, y: -0.03, z: 0, duration: 1.3)
            down.timingMode = .easeInEaseOut
            let swayRight = SCNAction.rotateBy(x: 0, y: 0.13, z: -0.02, duration: 1.4)
            swayRight.timingMode = .easeInEaseOut
            let swayLeft = SCNAction.rotateBy(x: 0, y: -0.26, z: 0.04, duration: 2.8)
            swayLeft.timingMode = .easeInEaseOut
            let swayBack = SCNAction.rotateBy(x: 0, y: 0.13, z: -0.02, duration: 1.4)
            swayBack.timingMode = .easeInEaseOut
            let delay = style == .thumbnail ? Double.random(in: 0...1.4) : 0
            swayNode.runAction(.sequence([.wait(duration: delay), .repeatForever(.sequence([up, down]))]), forKey: "float")
            swayNode.runAction(.sequence([.wait(duration: delay), .repeatForever(.sequence([swayRight, swayLeft, swayBack]))]), forKey: "sway")
        }

        private func applyOpening() {
            swayNode.removeAllActions()

            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.3
            swayNode.position = SCNVector3Zero
            swayNode.eulerAngles = SCNVector3Zero
            tiltNode.eulerAngles = SCNVector3Zero
            sleevesNode.position = SCNVector3Zero
            SCNTransaction.commit()

            // Turn to face the player while it hops.
            let turn = SCNAction.rotateTo(x: 0, y: CGFloat(openYaw), z: 0, duration: 0.55, usesShortestUnitArc: true)
            turn.timingMode = .easeInEaseOut
            let hopUp = SCNAction.moveBy(x: 0, y: 0.16, z: 0, duration: 0.16)
            hopUp.timingMode = .easeOut
            let hopDown = SCNAction.moveBy(x: 0, y: -0.16, z: 0, duration: 0.2)
            hopDown.timingMode = .easeIn
            crateNode.runAction(.group([turn, .sequence([.wait(duration: 0.06), hopUp, hopDown])]), forKey: "open")

            let squash = CAKeyframeAnimation(keyPath: "scale")
            squash.values = [
                NSValue(scnVector3: SCNVector3(1, 1, 1)),
                NSValue(scnVector3: SCNVector3(1.05, 0.92, 1.05)),
                NSValue(scnVector3: SCNVector3(0.97, 1.06, 0.97)),
                NSValue(scnVector3: SCNVector3(1.02, 0.97, 1.02)),
                NSValue(scnVector3: SCNVector3(1, 1, 1))
            ]
            squash.keyTimes = [0, 0.15, 0.45, 0.75, 1]
            squash.duration = 0.5
            crateNode.addAnimation(squash, forKey: "squash")

            // The lid pops off, flips and flies away behind the crate; the records spring up.
            if let lidNode {
                let pop = SCNAction.group([
                    .move(by: SCNVector3(0, 0.45, -0.12), duration: 0.2),
                    .rotateBy(x: -0.7, y: 0.25, z: 0.12, duration: 0.2)
                ])
                pop.timingMode = .easeOut
                let fly = SCNAction.group([
                    .move(by: SCNVector3(0.25, 0.55, -1.7), duration: 0.45),
                    .rotateBy(x: -1.8, y: 0.4, z: 0.35, duration: 0.45),
                    .fadeOut(duration: 0.4)
                ])
                fly.timingMode = .easeIn
                lidNode.runAction(.sequence([.wait(duration: 0.04), pop, fly, .hide()]), forKey: "pop")

                let closedY = closedSleeveScale.y
                let growTime = 0.34
                let grow = SCNAction.customAction(duration: growTime) { node, elapsed in
                    // Ease out with a little overshoot, like the records springing up.
                    let t = Float(min(1, elapsed / CGFloat(growTime))) - 1
                    let eased = 1 + 2.70158 * t * t * t + 1.70158 * t * t
                    node.scale = SCNVector3(1, closedY + (1 - closedY) * eased, 1)
                }
                sleevesNode.isHidden = false
                sleevesNode.runAction(.sequence([.wait(duration: 0.1), grow]), forKey: "grow")
            }

            // The sleeves jump and part; the record slides back into its sleeve.
            for (index, node) in sleeveNodes.enumerated() {
                let open = sleeveOpen[index]
                let jump = SCNAction.move(to: SCNVector3(open.position.x, open.position.y + 0.1, open.position.z), duration: 0.18)
                jump.timingMode = .easeOut
                let settle = SCNAction.move(to: open.position, duration: 0.28)
                settle.timingMode = .easeInEaseOut
                let lean = SCNAction.rotateTo(x: CGFloat(open.angles.x), y: 0, z: CGFloat(open.angles.z), duration: 0.42)
                lean.timingMode = .easeOut
                node.runAction(.sequence([.wait(duration: 0.08 + Double(index % 4) * 0.015), .group([.sequence([jump, settle]), lean])]), forKey: "open")
            }
            let sink = SCNAction.move(to: SCNVector3(discRest.x, discRest.y - 0.32, discRest.z), duration: 0.3)
            sink.timingMode = .easeIn
            discNode.runAction(sink, forKey: "open")

            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.6
            interiorLight.light?.intensity = 950
            glowNode.opacity = 0.85
            SCNTransaction.commit()

            placeCamera(open: true, animated: true)
        }

        private func applyWaiting() {
            // The crate rattles in short bursts, as if something inside is still being packed.
            let left = SCNAction.rotateBy(x: 0, y: 0, z: 0.035, duration: 0.05)
            let right = SCNAction.rotateBy(x: 0, y: 0, z: -0.07, duration: 0.08)
            let center = SCNAction.rotateBy(x: 0, y: 0, z: 0.035, duration: 0.05)
            let bump = SCNAction.sequence([.moveBy(x: 0, y: 0.03, z: 0, duration: 0.06), .moveBy(x: 0, y: -0.03, z: 0, duration: 0.08)])
            let burst = SCNAction.group([.sequence([left, right, center, left, right, center]), .sequence([bump, bump])])
            crateNode.runAction(.sequence([.wait(duration: 0.55), .repeatForever(.sequence([burst, .wait(duration: 0.6)]))]), forKey: "rattle")

            for (index, node) in sleeveNodes.enumerated() {
                let height = 0.015 + Double(index % 3) * 0.008
                let jiggle = SCNAction.sequence([
                    .moveBy(x: 0, y: CGFloat(height), z: 0, duration: 0.06),
                    .moveBy(x: 0, y: CGFloat(-height), z: 0, duration: 0.07)
                ])
                node.runAction(.sequence([.wait(duration: 0.55 + Double(index) * 0.01), .repeatForever(.sequence([jiggle, jiggle, .wait(duration: 0.7)]))]), forKey: "jiggle")
            }

            let dim = SCNAction.fadeOpacity(to: 0.55, duration: 0.7)
            let bright = SCNAction.fadeOpacity(to: 0.9, duration: 0.7)
            glowNode.runAction(.repeatForever(.sequence([dim, bright])), forKey: "pulse")
        }

        private func stopWaiting() {
            crateNode.removeAction(forKey: "rattle")
            glowNode.removeAction(forKey: "pulse")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.12
            crateNode.position = SCNVector3Zero
            crateNode.eulerAngles = SCNVector3(0, openYaw, 0)
            for (index, node) in sleeveNodes.enumerated() {
                node.removeAction(forKey: "jiggle")
                node.position = sleeveOpen[index].position
            }
            SCNTransaction.commit()
        }

        private func applyRising() {
            stopWaiting()

            // A flare of light as the cards come out.
            glowNode.removeAllActions()
            glowNode.runAction(.sequence([.fadeOpacity(to: 1, duration: 0.15), .wait(duration: 0.9), .fadeOpacity(to: 0.35, duration: 0.8)]), forKey: "flare")
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.25
            interiorLight.light?.intensity = 1400
            SCNTransaction.commit()

            let middle = CGFloat(cardCount - 1) / 2
            for (index, node) in cardNodes.enumerated() {
                node.removeAllActions()
                node.position = SCNVector3(0, Float(height * 0.45), 0)
                node.eulerAngles = SCNVector3(0, openYaw, 0)
                node.opacity = 1

                // Out of the gap in the sleeves, then into a fanned arc over the crate.
                let u = (CGFloat(index) - middle) / middle
                let rise = SCNAction.move(to: SCNVector3(Float(u * 0.06), Float(height + 0.75), 0.05), duration: 0.32)
                rise.timingMode = .easeOut
                let fanTarget = SCNVector3(
                    Float(u * 1.3),
                    Float(height + 1.2 - abs(u) * abs(u) * 0.38),
                    Float(0.45 - abs(u) * 0.3)
                )
                let fan = SCNAction.move(to: fanTarget, duration: 0.5)
                fan.timingMode = .easeInEaseOut
                let turn = SCNAction.rotateTo(x: 0, y: -u * 0.38, z: -u * 0.26, duration: 0.5, usesShortestUnitArc: true)
                turn.timingMode = .easeInEaseOut
                node.runAction(.sequence([
                    .wait(duration: 0.12 + Double(index) * 0.08),
                    .unhide(),
                    rise,
                    .group([fan, turn])
                ]), forKey: "rise")
            }
        }
    }
}

/// The modelled crate, `Resources/Crate/RecordCrate.usdz`, built in Blender by
/// `assets/crate/build_record_crate.py`:
/// a chunky supply crate with a nailed-down lid, a raised plank frame and diagonal braces on its
/// faces, steel caps on every corner and a carry handle on each side. The wood's painted colour,
/// worn edges and shading are baked into its textures.
///
/// It's loaded once and cloned for every crate on screen, so a list of crates shares one copy of
/// the geometry and textures. The model's recessed front panel is taken off and replaced, per
/// crate, with a plane carrying that crate's artist label. The lid is gathered under one node so
/// the scene can pop it off.
enum RecordCrateModel {
    struct Instance {
        let node: SCNNode
        /// The front face's centre and size in the crate's own space (origin = middle of the floor).
        let frontCenter: SCNVector3
        let frontSize: CGSize
        /// The lid, pivoting about its own centre. Nil if the model has none.
        let lid: SCNNode?
    }

    private static let lidName = "CrateLidPivot"

    private struct Prototype {
        let node: SCNNode
        let frontCenter: SCNVector3
        let frontSize: CGSize
    }

    private static let prototype: Prototype? = load()

    static func makeInstance() -> Instance? {
        guard let prototype else { return nil }
        let node = prototype.node.clone()
        return Instance(
            node: node,
            frontCenter: prototype.frontCenter,
            frontSize: prototype.frontSize,
            lid: node.childNode(withName: lidName, recursively: false)
        )
    }

    private static func load() -> Prototype? {
        guard let url = Bundle.main.url(forResource: "RecordCrate", withExtension: "usdz") else {
            print("RecordCrateModel: RecordCrate.usdz is not in the app bundle; drawing the crate from boxes")
            return nil
        }
        let loaded: SCNScene
        do {
            loaded = try SCNScene(url: url, options: [.checkConsistency: false])
        } catch {
            print("RecordCrateModel: couldn't load RecordCrate.usdz (\(error)); drawing the crate from boxes")
            return nil
        }

        let container = SCNNode()
        for child in Array(loaded.rootNode.childNodes) {
            child.removeFromParentNode()
            container.addChildNode(child)
        }

        var frontFace: SCNNode?
        var lidParts: [SCNNode] = []
        container.enumerateHierarchy { node, _ in
            guard let geometry = node.geometry else { return }
            let part = partName(of: node)
            if part.hasPrefix("CrateLid") { lidParts.append(node) }
            switch part {
            case "CrateFrontFace":
                frontFace = node
            case "CrateSteel", "CrateLidSteel":
                let steel = SCNMaterial()
                steel.lightingModel = .blinn
                steel.diffuse.contents = UIColor(red: 0.24, green: 0.23, blue: 0.24, alpha: 1)
                steel.specular.contents = UIColor(white: 0.85, alpha: 1)
                steel.shininess = 0.55
                geometry.materials = [steel]
            default:
                // The wood keeps its baked colour and normal maps, lit the same way as the rest of
                // the scene.
                for material in geometry.materials {
                    SceneKitCrateView.Coordinator.configureWood(material)
                    material.diffuse.maxAnisotropy = 4
                    material.metalness.contents = nil
                    material.roughness.contents = nil
                }
            }
        }

        guard let frontFace else {
            print("RecordCrateModel: the model has no CrateFrontFace; drawing the crate from boxes")
            return nil
        }
        let face = bounds(of: frontFace, in: container)
        frontFace.removeFromParentNode()

        // Gather the lid's meshes under one node at the lid's centre, keeping where they are.
        if !lidParts.isEmpty {
            var low = SCNVector3(Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude)
            var high = SCNVector3(-Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude)
            for part in lidParts {
                let box = bounds(of: part, in: container)
                low = SCNVector3(min(low.x, box.min.x), min(low.y, box.min.y), min(low.z, box.min.z))
                high = SCNVector3(max(high.x, box.max.x), max(high.y, box.max.y), max(high.z, box.max.z))
            }
            let lid = SCNNode()
            lid.name = lidName
            lid.position = SCNVector3((low.x + high.x) / 2, (low.y + high.y) / 2, (low.z + high.z) / 2)
            container.addChildNode(lid)
            for part in lidParts {
                let transform = container.convertTransform(SCNMatrix4Identity, from: part)
                part.removeFromParentNode()
                lid.addChildNode(part)
                part.transform = lid.convertTransform(transform, from: container)
            }
        }

        // Make sure the model came in at the size and orientation the scene is laid out for: Y up,
        // the floor at 0, the front facing +Z. Otherwise the sleeves and cards wouldn't fit.
        let all = bounds(of: container, in: container)
        let size = SCNVector3(all.max.x - all.min.x, all.max.y - all.min.y, all.max.z - all.min.z)
        let frontZ = (face.min.z + face.max.z) / 2
        guard (1.45...1.8).contains(size.x), (0.95...1.2).contains(size.y), (1.1...1.35).contains(size.z),
              abs(all.min.y) < 0.03, frontZ > 0.5 else {
            print("RecordCrateModel: unexpected model size \(size) / front at z \(frontZ); drawing the crate from boxes")
            return nil
        }

        return Prototype(
            node: container,
            frontCenter: SCNVector3((face.min.x + face.max.x) / 2, (face.min.y + face.max.y) / 2, face.max.z + 0.0005),
            frontSize: CGSize(width: CGFloat(face.max.x - face.min.x), height: CGFloat(face.max.y - face.min.y))
        )
    }

    /// The model part a node belongs to: its own name or its parent's (USD puts each mesh inside
    /// a transform node of the same name).
    private static func partName(of node: SCNNode) -> String {
        var current: SCNNode? = node
        while let candidate = current {
            for part in ["CrateFrontFace", "CrateLidSteel", "CrateLidWood", "CrateSteel", "CrateWood"] where candidate.name?.hasPrefix(part) == true {
                return part
            }
            current = candidate.parent
        }
        return ""
    }

    /// The box around every mesh under `node`, in `space`'s coordinates.
    private static func bounds(of node: SCNNode, in space: SCNNode) -> (min: SCNVector3, max: SCNVector3) {
        var low = SCNVector3(Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude)
        var high = SCNVector3(-Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude)
        node.enumerateHierarchy { child, _ in
            guard child.geometry != nil else { return }
            let (a, b) = child.boundingBox
            for x in [a.x, b.x] {
                for y in [a.y, b.y] {
                    for z in [a.z, b.z] {
                        let p = space.convertPosition(SCNVector3(x, y, z), from: child)
                        low = SCNVector3(min(low.x, p.x), min(low.y, p.y), min(low.z, p.z))
                        high = SCNVector3(max(high.x, p.x), max(high.y, p.y), max(high.z, p.z))
                    }
                }
            }
        }
        return (low, high)
    }
}

/// Stops the crate's animations while it isn't on screen (scrolled away, or a covered screen).
final class CrateSCNView: SCNView {
    override func didMoveToWindow() {
        super.didMoveToWindow()
        scene?.isPaused = window == nil
    }
}

/// Timings shared by the scene's rising animation and the haptics that go with it.
enum CrateRiseTiming {
    static let cardCount = 10
    static func cardEmerges(_ index: Int) -> Double { 0.12 + Double(index) * 0.08 + 0.2 }
    /// When the last card has settled into the fan.
    static let finished: Double = 0.12 + Double(cardCount - 1) * 0.08 + 0.82
}
