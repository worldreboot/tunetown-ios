import Foundation

/// Expanded source mesh vertices. Positions are homogeneous Metal clip coordinates;
/// normals remain in the configured gameplay camera's world space. normal.w is fade.
struct PortraitRhythmMetalVertex {
    var position: SIMD4<Float>
    var uv: SIMD2<Float>
    var color: SIMD4<Float>
    var normal: SIMD4<Float>

    init(position: SIMD4<Float>, uv: SIMD2<Float> = .zero,
         color: SIMD4<Float> = SIMD4(repeating: 1),
         normal: SIMD4<Float> = SIMD4(0, 0, 1, 1)) {
        self.position = position; self.uv = uv; self.color = color; self.normal = normal
    }
}

enum PortraitRhythmMetalShader: String, CaseIterable { case textured, matcap, sdf, plasma, haze, waves, depthReset }
enum PortraitRhythmMetalFrontFace { case clockwise, counterClockwise }
enum PortraitRhythmMetalBlend: String, CaseIterable {
    case opaque, alpha, additive, premultiplied, addOne
}

struct PortraitRhythmMetalDraw {
    var vertices: [PortraitRhythmMetalVertex]
    var texture: String?
    var secondaryTexture: String?
    var shader: PortraitRhythmMetalShader
    var blend: PortraitRhythmMetalBlend
    var depthWrite: Bool
    var depthTest: Bool
    /// matcap: x = _Blend, y = _SolidColorOverride. SDF: z = edge, w = softness.
    var material: SIMD4<Float>
    var cullBack: Bool
    var frontFace: PortraitRhythmMetalFrontFace
    var wave: PortraitRhythmMetalWaveUniforms
    var rgbOnly: Bool

    init(vertices: [PortraitRhythmMetalVertex], texture: String? = nil,
         secondaryTexture: String? = nil, shader: PortraitRhythmMetalShader = .textured,
         blend: PortraitRhythmMetalBlend = .alpha, depthWrite: Bool = false,
         depthTest: Bool = false, material: SIMD4<Float> = SIMD4(1, 0, 0.5, 1),
         cullBack: Bool = false, frontFace: PortraitRhythmMetalFrontFace = .clockwise,
         wave: PortraitRhythmMetalWaveUniforms = PortraitRhythmMetalWaveUniforms(), rgbOnly: Bool = false) {
        self.vertices = vertices; self.texture = texture; self.secondaryTexture = secondaryTexture
        self.shader = shader; self.blend = blend; self.depthWrite = depthWrite
        self.depthTest = depthTest; self.material = material
        self.cullBack = cullBack; self.frontFace = frontFace; self.wave = wave
        self.rgbOnly = rgbOnly
    }
}

/// Column-major transforms preserve the MSL ABI without the simd module in
/// the executable geometry tests.
struct PortraitRhythmMetalWaveUniforms {
    var object0 = SIMD4<Float>(1,0,0,0)
    var object1 = SIMD4<Float>(0,1,0,0)
    var object2 = SIMD4<Float>(0,0,1,0)
    var object3 = SIMD4<Float>(0,0,0,1)
    var inverse0 = SIMD4<Float>(1,0,0,0)
    var inverse1 = SIMD4<Float>(0,1,0,0)
    var inverse2 = SIMD4<Float>(0,0,1,0)
    var inverse3 = SIMD4<Float>(0,0,0,1)
    var scroll = SIMD4<Float>(repeating:0)
    var fresnel = SIMD4<Float>(repeating:0)
    var albedo = SIMD4<Float>(repeating:0)
    var camera = SIMD4<Float>(0,0,-10,1)
}

struct PortraitRhythmMetalEffectBatches {
    var background: [PortraitRhythmMetalDraw] = []
    var foreground: [PortraitRhythmMetalDraw] = []
}

enum PortraitRhythmMetalError: LocalizedError {
    case asset(String), shader(String), device(String), frame(String)
    var errorDescription: String? {
        switch self {
        case .asset(let detail): return "PortraitRhythm native asset: \(detail)"
        case .shader(let detail): return "PortraitRhythm Metal shader: \(detail)"
        case .device(let detail): return "PortraitRhythm Metal device: \(detail)"
        case .frame(let detail): return "PortraitRhythm native frame: \(detail)"
        }
    }
}

/// JSON helpers deliberately preserve configured floating-point values.
enum PortraitRhythmAssetJSON {
    static func load(_ path: String, root: URL) throws -> [String: Any] {
        let url = root.appendingPathComponent(path)
        guard let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] else {
            throw PortraitRhythmMetalError.asset("Expected an object in \(path)")
        }
        return object
    }
    static func number(_ object: [String: Any], _ key: String, _ fallback: Double = 0) -> Double {
        (object[key] as? NSNumber)?.doubleValue ?? fallback
    }
    static func color(_ object: Any?, fallback: SIMD4<Float> = SIMD4(repeating: 1)) -> SIMD4<Float> {
        if let values = object as? [NSNumber], values.count >= 3 {
            return SIMD4(values[0].floatValue, values[1].floatValue, values[2].floatValue,
                         values.count > 3 ? values[3].floatValue : 1)
        }
        guard let object = object as? [String: Any] else { return fallback }
        return SIMD4(Float(number(object, "r", Double(fallback.x))), Float(number(object, "g", Double(fallback.y))),
                     Float(number(object, "b", Double(fallback.z))), Float(number(object, "a", Double(fallback.w))))
    }
}
