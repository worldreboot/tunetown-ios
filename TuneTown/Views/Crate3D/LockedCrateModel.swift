import SceneKit
import UIKit

/// The chained, padlocked oak crate: `Resources/Crate/LockedCrate.usdz` and its opening animation,
/// `LockedCrateOpen.json`, both exported from `assets/locked-crate/CrateOpen.blend` by
/// `assets/locked-crate/export_locked_crate.py`.
///
/// Opening it plays the animation made in Blender: the padlock springs open and drops, the chains
/// slither off and fall away, and the lid swings open on its back hinge. Every chain link is its
/// own part, and the app plays each part's keyframes itself (SceneKit doesn't reliably play the
/// skinned chain the .blend uses).
///
/// The model and keyframes are loaded once and shared by every crate on screen. Crates that never
/// open (lists, the buy popup) get a static copy with no keyframes to play.
enum LockedCrateModel {
    /// How wide the crate is in the scene: big enough to fill the portrait crate views, with room
    /// for the padlock and chains hanging off it.
    static let width: Float = 1.25
    /// The animation was made at 30 fps; it plays a little faster in the app.
    static let openSpeed: Double = 1.5

    /// Seconds from the start of the opening until the lid has swung open, or 0 if the model
    /// couldn't be loaded.
    static var openDuration: Double {
        guard let prototype else { return 0 }
        return Double(prototype.lidOpenFrames) / prototype.fps / openSpeed
    }

    final class Instance {
        /// The crate, scaled into the scene: origin = middle of the floor, +Y up, front +Z.
        let node: SCNNode
        let height: CGFloat
        /// Where the artist's label goes on the front planks, and how big it is.
        let labelCenter: SCNVector3
        let labelSize: CGSize
        fileprivate let parts: [(node: SCNNode, track: Track)]

        fileprivate init(node: SCNNode, height: CGFloat, labelCenter: SCNVector3, labelSize: CGSize, parts: [(node: SCNNode, track: Track)]) {
            self.node = node
            self.height = height
            self.labelCenter = labelCenter
            self.labelSize = labelSize
            self.parts = parts
        }

        /// Back to chained and padlocked.
        func showLocked() {
            for part in parts {
                part.node.removeAnimation(forKey: "open")
                part.node.position = part.track.firstPosition
                part.node.orientation = part.track.firstOrientation
                part.node.scale = part.track.firstScale
            }
        }

        /// Unlocks: the padlock drops, the chains fall away and the lid swings open.
        func playOpen() {
            for part in parts {
                part.node.removeAnimation(forKey: "open")
                part.node.addAnimation(part.track.animation, forKey: "open")
            }
        }
    }

    /// Makes a crate. `animated` crates can open; the others are a static copy.
    static func makeInstance(animated: Bool) -> Instance? {
        guard let prototype else { return nil }
        guard animated else {
            return Instance(
                node: prototype.staticCopy.clone(),
                height: prototype.height,
                labelCenter: prototype.labelCenter,
                labelSize: prototype.labelSize,
                parts: []
            )
        }
        let node = prototype.node.clone()
        var parts: [(node: SCNNode, track: Track)] = []
        for (name, track) in prototype.tracks {
            guard let part = findPart(name, in: node) else { return nil }
            parts.append((part, track))
        }
        return Instance(
            node: node,
            height: prototype.height,
            labelCenter: prototype.labelCenter,
            labelSize: prototype.labelSize,
            parts: parts
        )
    }

    // MARK: - Loading

    private struct OpenData: Decodable {
        struct Box: Decodable {
            let min: [Float]
            let max: [Float]
        }
        let fps: Double
        let frameCount: Int
        let lidOpenFrames: Int
        let body: Box
        let frontPlanks: Box
        /// Per part, per frame: position x y z, rotation w x y z, scale x y z.
        let tracks: [String: [[Float]]]
    }

    fileprivate final class Track {
        let animation: CAAnimation
        let firstPosition: SCNVector3
        let firstOrientation: SCNQuaternion
        let firstScale: SCNVector3

        init(frames: [[Float]], frameCount: Int, fps: Double, speed: Double) {
            var positions: [NSValue] = []
            var orientations: [NSValue] = []
            var scales: [NSValue] = []
            var keyTimes: [NSNumber] = []
            var previous: SCNVector4?
            let span = Double(max(1, frameCount - 1))
            for (index, frame) in frames.enumerated() {
                positions.append(NSValue(scnVector3: SCNVector3(frame[0], frame[1], frame[2])))
                // Keep each rotation on the same side as the one before, so it turns the short way.
                var rotation = SCNVector4(frame[4], frame[5], frame[6], frame[3])
                if let previous, previous.x * rotation.x + previous.y * rotation.y + previous.z * rotation.z + previous.w * rotation.w < 0 {
                    rotation = SCNVector4(-rotation.x, -rotation.y, -rotation.z, -rotation.w)
                }
                previous = rotation
                orientations.append(NSValue(scnVector4: rotation))
                scales.append(NSValue(scnVector3: SCNVector3(frame[7], frame[8], frame[9])))
                keyTimes.append(NSNumber(value: Double(index) / span))
            }
            // A part that stops early holds its last frame to the end.
            if frames.count < frameCount, let lastPosition = positions.last, let lastOrientation = orientations.last, let lastScale = scales.last {
                positions.append(lastPosition)
                orientations.append(lastOrientation)
                scales.append(lastScale)
                keyTimes.append(1)
            }

            func keyframes(_ keyPath: String, _ values: [NSValue]) -> CAKeyframeAnimation {
                let animation = CAKeyframeAnimation(keyPath: keyPath)
                animation.values = values
                animation.keyTimes = keyTimes
                animation.calculationMode = .linear
                return animation
            }
            let group = CAAnimationGroup()
            group.animations = [
                keyframes("position", positions),
                keyframes("orientation", orientations),
                keyframes("scale", scales)
            ]
            group.duration = span / fps / speed
            group.fillMode = .forwards
            group.isRemovedOnCompletion = false
            animation = group

            let first = frames[0]
            firstPosition = SCNVector3(first[0], first[1], first[2])
            firstOrientation = orientations[0].scnVector4Value
            firstScale = SCNVector3(first[7], first[8], first[9])
        }
    }

    private struct Prototype {
        let node: SCNNode
        let staticCopy: SCNNode
        let tracks: [(String, Track)]
        let height: CGFloat
        let labelCenter: SCNVector3
        let labelSize: CGSize
        let fps: Double
        let lidOpenFrames: Int
    }

    private static let prototype: Prototype? = load()

    private static func load() -> Prototype? {
        func fail(_ reason: String) -> Prototype? {
            // NSLog so it shows in the device log, not only in a debugger.
            NSLog("LockedCrateModel: %@; drawing the crate from boxes", reason)
            return nil
        }
        guard let modelURL = Bundle.main.url(forResource: "LockedCrate", withExtension: "usdz"),
              let animationURL = Bundle.main.url(forResource: "LockedCrateOpen", withExtension: "json") else {
            return fail("LockedCrate.usdz or LockedCrateOpen.json is missing from the app bundle")
        }
        let data: OpenData
        let loaded: SCNScene
        do {
            data = try JSONDecoder().decode(OpenData.self, from: Data(contentsOf: animationURL))
            loaded = try SCNScene(url: modelURL, options: [.checkConsistency: false])
        } catch {
            return fail("couldn't load the crate (\(error))")
        }

        // The parts' transforms are in the .blend's Z-up space; the USDZ's root node turns that
        // into Y-up, so keep the hierarchy as it is and put it in a node that scales it to size.
        let model = SCNNode()
        for child in Array(loaded.rootNode.childNodes) {
            child.removeFromParentNode()
            model.addChildNode(child)
        }
        var names: [String] = []
        var materials = Set<String>()
        model.enumerateHierarchy { child, _ in
            if names.count < 12 { names.append(child.name ?? "-") }
            for material in child.geometry?.materials ?? [] { materials.insert(material.name ?? "-") }
        }
        NSLog("LockedCrateModel: loaded %ld nodes; first %@; materials %@",
              names.count, names.joined(separator: ","), materials.sorted().joined(separator: ","))
        styleMaterials(in: model)

        let bodyWidth = data.body.max[0] - data.body.min[0]
        let bodyHeight = data.body.max[2] - data.body.min[2]
        guard bodyWidth > 0.1, bodyHeight > 0.1 else { return fail("the crate's size is missing") }
        let scale = width / bodyWidth
        let node = SCNNode()
        node.scale = SCNVector3(scale, scale, scale)
        node.addChildNode(model)

        var tracks: [(String, Track)] = []
        for (name, frames) in data.tracks.sorted(by: { $0.key < $1.key }) {
            guard frames.count > 0, frames.allSatisfy({ $0.count == 10 }) else { return fail("bad keyframes for \(name)") }
            guard findPart(name, in: node) != nil else { return fail("the model has no part \(name)") }
            tracks.append((name, Track(frames: frames, frameCount: data.frameCount, fps: data.fps, speed: openSpeed)))
        }

        // Check the model came in upright: the body should stand on the floor, as tall as the data
        // says. Blender (x, y, z) is SceneKit (x, z, -y).
        guard let body = findPart("CrateBody", in: node) else { return fail("the model has no CrateBody") }
        // Measured in the scaling node's own space, which is still the model's units (the node's
        // scale only applies to how it sits in its parent).
        let (low, high) = bounds(of: body, in: node)
        let height = high.y - low.y
        guard abs(height - bodyHeight) < 0.05, abs(low.y) < 0.05 else {
            return fail("the crate came in the wrong way up (height \(height), floor \(low.y))")
        }

        // The label: on the front planks, centred, in their upper part so the padlock hangs below.
        let planks = data.frontPlanks
        let plankWidth = planks.max[0] - planks.min[0]
        let labelWidth = plankWidth * 0.56
        let labelHeight = labelWidth * Float(CrateTextures.labelSize.height / CrateTextures.labelSize.width)
        let labelTop = planks.max[2] - 0.02
        let labelCenter = SCNVector3(
            (planks.min[0] + planks.max[0]) / 2 * scale,
            (labelTop - labelHeight / 2) * scale,
            (-planks.min[1] + 0.003) * scale
        )

        NSLog("LockedCrateModel: ready, %ld moving parts, crate height %.2f", tracks.count, Double(height))

        // The static copy: every mesh one level deep, carrying its full placement, with none of
        // the importer's transform nodes in between. Don't use flattenedClone() on this model: on
        // the phone it dropped every part's transform (the crate came out twice the size, lying on
        // its back, with the padlock in the middle of it), and merging this rebuilt copy instead
        // came out empty.
        let baked = SCNNode()
        model.enumerateHierarchy { child, _ in
            guard let geometry = child.geometry else { return }
            let copy = SCNNode(geometry: geometry)
            copy.simdTransform = model.simdConvertTransform(matrix_identity_float4x4, from: child)
            baked.addChildNode(copy)
        }
        let staticCopy = SCNNode()
        staticCopy.scale = node.scale
        staticCopy.addChildNode(baked)

        return Prototype(
            node: node,
            staticCopy: staticCopy,
            tracks: tracks,
            height: CGFloat(data.body.max[2] * scale),
            labelCenter: labelCenter,
            labelSize: CGSize(width: CGFloat(labelWidth * scale), height: CGFloat(labelHeight * scale)),
            fps: data.fps,
            lidOpenFrames: data.lidOpenFrames
        )
    }

    /// A part's node: the transform node named after it, or its mesh node if the importer merged
    /// the two.
    private static func findPart(_ name: String, in node: SCNNode) -> SCNNode? {
        node.childNode(withName: name, recursively: true) ?? node.childNode(withName: name + "Mesh", recursively: true)
    }

    /// Lit like the rest of the scene: the oak keeps its texture, the metals get their colours
    /// from the .blend with a highlight.
    private static func styleMaterials(in node: SCNNode) {
        node.enumerateHierarchy { child, _ in
            guard let geometry = child.geometry else { return }
            for material in geometry.materials {
                let name = (material.name ?? "").lowercased()
                material.lightingModel = .blinn
                material.metalness.contents = nil
                material.roughness.contents = nil
                func metal(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, specular: CGFloat, shininess: CGFloat) {
                    material.diffuse.contents = UIColor(red: red, green: green, blue: blue, alpha: 1)
                    material.specular.contents = UIColor(white: specular, alpha: 1)
                    material.shininess = shininess
                }
                if name.contains("oak") {
                    SceneKitCrateView.Coordinator.configureWood(material)
                    material.diffuse.maxAnisotropy = 4
                } else if name.contains("slate") {
                    metal(0.33, 0.45, 0.52, specular: 0.8, shininess: 0.6)
                } else if name.contains("shackle") || name.contains("steel") {
                    metal(0.5, 0.54, 0.56, specular: 0.95, shininess: 0.7)
                } else if name.contains("oxide") {
                    metal(0.17, 0.18, 0.19, specular: 0.5, shininess: 0.45)
                } else {
                    // Blackened iron: the chains.
                    metal(0.22, 0.25, 0.27, specular: 0.75, shininess: 0.5)
                }
            }
        }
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
