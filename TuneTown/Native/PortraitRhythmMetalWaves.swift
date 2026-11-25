import Foundation

/// Source PolygonOceanPreCalculated mesh and shader22. Its simplex-noise
/// samples alter per-triangle normals, not the authored vertex positions.
final class PortraitRhythmMetalWaves {
    private typealias D = PortraitRhythmWaveData
    private let raw: [[Double]]
    private let uv: [[Double]]
    private let uv1: [[Double]]
    private let uv2: [[Double]]
    private let indices: [Int]
    private let objectToWorld: [Double]
    private let cameraToWorld: [Double]
    private let camera: [String: Any]
    private let material: SIMD4<Float>
    private var uniforms = PortraitRhythmMetalWaveUniforms()
    private var cachedSize = CGSize.zero
    private var cachedVertices: [PortraitRhythmMetalVertex] = []

    init(assetRoot: URL) throws {
        let scene = try D.load(assetRoot,"assets/visuals/device-vfx/scene.json")
        let nodes = D.objects(scene["nodes"])
        guard let root = nodes.first, let node = nodes.first(where: { D.integer($0["id"]) == 439 }) else {
            throw PortraitRhythmMetalError.asset("Missing PolygonOcean source node")
        }
        let mesh = D.object(D.object(scene["meshes"])[D.string(node["mesh"])])
        guard let raw = mesh["vertices"] as? [[Double]], let uv = mesh["uv"] as? [[Double]],
              let uv1 = mesh["uv1"] as? [[Double]], let uv2 = mesh["uv2"] as? [[Double]],
              let indices = mesh["indices"] as? [Int], raw.count == uv.count, raw.count == uv1.count,
              raw.count == uv2.count, !raw.isEmpty, indices.allSatisfy({ raw.indices.contains($0) }) else {
            throw PortraitRhythmMetalError.asset("Missing source ocean UV/neighbor channels")
        }
        self.raw = raw; self.uv = uv; self.uv1 = uv1; self.uv2 = uv2; self.indices = indices
        objectToWorld = D.multiply(D.compose(root),D.compose(node))
        camera = D.object(scene["camera"])
        var world = D.identity
        for transform in D.objects(camera["transformChain"]).reversed() { world = D.multiply(world,D.compose(transform)) }
        cameraToWorld = world
        let materials = node["materials"] as? [String] ?? []
        let definition = D.object(D.object(scene["materials"])[materials.first ?? ""])
        let floats = D.object(definition["floats"]), colors = D.object(definition["colors"])
        material = SIMD4(0,Float(D.number(floats["_Frequency"])),Float(D.number(floats["_Amplitude"])),Float(D.number(floats["_FresnelPower"])))
        let inverse = D.inverse(objectToWorld)
        uniforms.object0 = SIMD4<Float>(D.column(objectToWorld,0)); uniforms.object1 = SIMD4<Float>(D.column(objectToWorld,1))
        uniforms.object2 = SIMD4<Float>(D.column(objectToWorld,2)); uniforms.object3 = SIMD4<Float>(D.column(objectToWorld,3))
        uniforms.inverse0 = SIMD4<Float>(D.column(inverse,0)); uniforms.inverse1 = SIMD4<Float>(D.column(inverse,1))
        uniforms.inverse2 = SIMD4<Float>(D.column(inverse,2)); uniforms.inverse3 = SIMD4<Float>(D.column(inverse,3))
        uniforms.scroll = SIMD4<Float>(D.color(colors["_ScrollSpeed"]))
        uniforms.fresnel = SIMD4<Float>(D.color(colors["_FresnelColor"]))
        uniforms.albedo = SIMD4<Float>(D.color(colors["_Albedo"]))
        uniforms.camera = SIMD4<Float>(D.column(world,3))
    }

    func draw(time: Double, viewport: CGSize) -> PortraitRhythmMetalDraw {
        if viewport != cachedSize {
            cachedSize = viewport
            let aspect = Double(viewport.width / viewport.height), size = D.number(camera["orthographicSize"],5)
            let near = D.number(camera["near"],0.1), far = D.number(camera["far"],2000)
            let view = D.inverse(cameraToWorld)
            let vertices = raw.indices.map { i -> PortraitRhythmMetalVertex in
                let original = SIMD3(raw[i][0],raw[i][1],raw[i][2])
                let p = D.point(view,D.point(objectToWorld,original))
                let clip = SIMD4<Float>(Float(p.x/(size*aspect)),Float(p.y/size),Float((p.z-near)/(far-near)),1)
                // Wave vertex shader receives all three original neighbor UVs;
                // color temporarily carries the undeformed object-space point.
                return PortraitRhythmMetalVertex(position:clip,uv:SIMD2(Float(uv[i][0]),Float(uv[i][1])),
                    color:SIMD4(Float(original.x),Float(original.y),Float(original.z),1),
                    normal:SIMD4(Float(uv1[i][0]),Float(uv1[i][1]),Float(uv2[i][0]),Float(uv2[i][1])))
            }
            cachedVertices = indices.map { vertices[$0] }
        }
        var values = material; values.x = Float(time)
        return PortraitRhythmMetalDraw(vertices:cachedVertices,shader:.waves,blend:.addOne,depthWrite:true,depthTest:true,
                                 material:values,cullBack:true,frontFace:.counterClockwise,wave:uniforms)
    }

    // Syntax-only GLES-to-MSL translation of shared-scene-3 shader22.
    // Kept in native source so the iOS app loads no GLSL or browser executable.
    static let shaderSource = """
    vertex Raster portraitRhythm_waves_vertex(const device SourceVertex *vertices [[buffer(0)]], constant Uniforms& u [[buffer(1)]], uint id [[vertex_id]]) {
        const SourceVertex input=vertices[id];
        const float4 in_POSITION0=input.color;
        const float2 in_TEXCOORD0=input.uv, in_TEXCOORD1=input.normal.xy, in_TEXCOORD2=input.normal.zw;
        const float4 _Time=float4(u.material.x/20.0,u.material.x,u.material.x*2.0,u.material.x*3.0);
        const float2 _ScrollSpeed=u.wave.scroll.xy;
        const float _Frequency=u.material.y, _Amplitude=u.material.z;
        const float3 _WorldSpaceCameraPos=u.wave.camera.xyz;
        const float4x4 hlslcc_mtx4x4unity_ObjectToWorld=u.wave.objectToWorld;
        const float4x4 hlslcc_mtx4x4unity_WorldToObject=u.wave.worldToObject;
        Raster result; result.position=input.position; result.uv=input.uv; result.color=float4(0,0,0,1); result.normal=float4(0,0,1,1);
    float4 u_xlat0;
    float4 u_xlat1;
    float3 u_xlat2;
    float4 u_xlat3;
    float4 u_xlat4;
    float4 u_xlat5;
    float4 u_xlat6;
    float4 u_xlat7;
    float4 u_xlat8;
    float2 u_xlat9;
    float2 u_xlat10;
    float3 u_xlat11;
    float3 u_xlat12;
    float3 u_xlat13;
    float2 u_xlat19;
    float2 u_xlat20;
    float2 u_xlat21;
    float u_xlat27;
    bool u_xlatb27;
    float u_xlat28;
    bool u_xlatb28;
        u_xlat0.x = float(0.0);
        u_xlat0.z = float(1.0);
        u_xlat1.xy = _Time.yy * _ScrollSpeed.xy + in_TEXCOORD1.xy;
        u_xlat19.xy = u_xlat1.xy * float2(_Frequency);
        u_xlat27 = dot(u_xlat19.xy, float2(0.366025418, 0.366025418));
        u_xlat19.xy = u_xlat1.xy * float2(_Frequency) + float2(u_xlat27);
        u_xlat19.xy = floor(u_xlat19.xy);
        u_xlat2.xy = u_xlat19.xy * float2(0.00346020772, 0.00346020772);
        u_xlat2.xy = floor(u_xlat2.xy);
        u_xlat2.xy = (-u_xlat2.xy) * float2(289.0, 289.0) + u_xlat19.xy;
        u_xlat1.xy = u_xlat1.xy * float2(_Frequency) + (-u_xlat19.xy);
        u_xlat27 = dot(u_xlat19.xy, float2(0.211324871, 0.211324871));
        u_xlat1.xy = float2(u_xlat27) + u_xlat1.xy;
        u_xlatb27 = u_xlat1.y<u_xlat1.x;
        u_xlat3 = (bool(u_xlatb27)) ? float4(1.0, 0.0, -1.0, -0.0) : float4(0.0, 1.0, -0.0, -1.0);
        u_xlat0.y = u_xlat3.y;
        u_xlat0.xyz = u_xlat0.xyz + u_xlat2.yyy;
        u_xlat11.xyz = u_xlat0.xyz * float3(34.0, 34.0, 34.0) + float3(1.0, 1.0, 1.0);
        u_xlat0.xyz = u_xlat0.xyz * u_xlat11.xyz;
        u_xlat11.xyz = u_xlat0.xyz * float3(0.00346020772, 0.00346020772, 0.00346020772);
        u_xlat11.xyz = floor(u_xlat11.xyz);
        u_xlat0.xyz = (-u_xlat11.xyz) * float3(289.0, 289.0, 289.0) + u_xlat0.xyz;
        u_xlat0.xyz = u_xlat2.xxx + u_xlat0.xyz;
        u_xlat2.x = float(0.0);
        u_xlat2.z = float(1.0);
        u_xlat2.y = u_xlat3.x;
        u_xlat0.xyz = u_xlat0.xyz + u_xlat2.xyz;
        u_xlat2.xyz = u_xlat0.xyz * float3(34.0, 34.0, 34.0) + float3(1.0, 1.0, 1.0);
        u_xlat0.xyz = u_xlat0.xyz * u_xlat2.xyz;
        u_xlat2.xyz = u_xlat0.xyz * float3(0.00346020772, 0.00346020772, 0.00346020772);
        u_xlat2.xyz = floor(u_xlat2.xyz);
        u_xlat0.xyz = (-u_xlat2.xyz) * float3(289.0, 289.0, 289.0) + u_xlat0.xyz;
        u_xlat0.xyz = u_xlat0.xyz * float3(0.024390243, 0.024390243, 0.024390243);
        u_xlat0.xyz = fract(u_xlat0.xyz);
        u_xlat2.xyz = u_xlat0.xyz * float3(2.0, 2.0, 2.0) + float3(-0.5, -0.5, -0.5);
        u_xlat0.xyz = u_xlat0.xyz * float3(2.0, 2.0, 2.0) + float3(-1.0, -1.0, -1.0);
        u_xlat2.xyz = floor(u_xlat2.xyz);
        u_xlat2.xyz = u_xlat0.xyz + (-u_xlat2.xyz);
        u_xlat0.xyz = abs(u_xlat0.xyz) + float3(-0.5, -0.5, -0.5);
        u_xlat4.xyz = u_xlat0.xyz * u_xlat0.xyz;
        u_xlat4.xyz = u_xlat2.xyz * u_xlat2.xyz + u_xlat4.xyz;
        u_xlat4.xyz = (-u_xlat4.xyz) * float3(0.853734732, 0.853734732, 0.853734732) + float3(1.79284286, 1.79284286, 1.79284286);
        u_xlat5.x = dot(u_xlat1.xy, u_xlat1.xy);
        u_xlat6 = u_xlat1.xyxy + float4(0.211324871, 0.211324871, -0.577350259, -0.577350259);
        u_xlat6.xy = u_xlat3.zw + u_xlat6.xy;
        u_xlat5.y = dot(u_xlat6.xy, u_xlat6.xy);
        u_xlat5.z = dot(u_xlat6.zw, u_xlat6.zw);
        u_xlat3.xyz = (-u_xlat5.xyz) + float3(0.5, 0.5, 0.5);
        u_xlat3.xyz = max(u_xlat3.xyz, float3(0.0, 0.0, 0.0));
        u_xlat3.xyz = u_xlat3.xyz * u_xlat3.xyz;
        u_xlat3.xyz = u_xlat3.xyz * u_xlat3.xyz;
        u_xlat3.xyz = u_xlat4.xyz * u_xlat3.xyz;
        u_xlat0.x = u_xlat1.y * u_xlat0.x;
        u_xlat9.xy = u_xlat0.yz * u_xlat6.yw;
        u_xlat4.yz = u_xlat2.yz * u_xlat6.xz + u_xlat9.xy;
        u_xlat4.x = u_xlat2.x * u_xlat1.x + u_xlat0.x;
        u_xlat0.x = dot(u_xlat3.xyz, u_xlat4.xyz);
        u_xlat9.x = _Amplitude * 0.100000001;
        u_xlat0.x = u_xlat0.x * u_xlat9.x;
        u_xlat1.yz = in_TEXCOORD1.xy;
        u_xlat1.x = 0.0;
        u_xlat0.xzw = u_xlat0.xxx * float3(130.0, 130.0, 130.0) + u_xlat1.xyz;
        u_xlat1.x = float(0.0);
        u_xlat1.z = float(1.0);
        u_xlat2.xy = _Time.yy * _ScrollSpeed.xy + in_TEXCOORD0.xy;
        u_xlat20.xy = u_xlat2.xy * float2(_Frequency);
        u_xlat28 = dot(u_xlat20.xy, float2(0.366025418, 0.366025418));
        u_xlat20.xy = u_xlat2.xy * float2(_Frequency) + float2(u_xlat28);
        u_xlat20.xy = floor(u_xlat20.xy);
        u_xlat3.xy = u_xlat20.xy * float2(0.00346020772, 0.00346020772);
        u_xlat3.xy = floor(u_xlat3.xy);
        u_xlat3.xy = (-u_xlat3.xy) * float2(289.0, 289.0) + u_xlat20.xy;
        u_xlat2.xy = u_xlat2.xy * float2(_Frequency) + (-u_xlat20.xy);
        u_xlat28 = dot(u_xlat20.xy, float2(0.211324871, 0.211324871));
        u_xlat2.xy = float2(u_xlat28) + u_xlat2.xy;
        u_xlatb28 = u_xlat2.y<u_xlat2.x;
        u_xlat4 = (bool(u_xlatb28)) ? float4(1.0, 0.0, -1.0, -0.0) : float4(0.0, 1.0, -0.0, -1.0);
        u_xlat1.y = u_xlat4.y;
        u_xlat1.xyz = u_xlat1.xyz + u_xlat3.yyy;
        u_xlat12.xyz = u_xlat1.xyz * float3(34.0, 34.0, 34.0) + float3(1.0, 1.0, 1.0);
        u_xlat1.xyz = u_xlat1.xyz * u_xlat12.xyz;
        u_xlat12.xyz = u_xlat1.xyz * float3(0.00346020772, 0.00346020772, 0.00346020772);
        u_xlat12.xyz = floor(u_xlat12.xyz);
        u_xlat1.xyz = (-u_xlat12.xyz) * float3(289.0, 289.0, 289.0) + u_xlat1.xyz;
        u_xlat1.xyz = u_xlat3.xxx + u_xlat1.xyz;
        u_xlat3.x = float(0.0);
        u_xlat3.z = float(1.0);
        u_xlat3.y = u_xlat4.x;
        u_xlat1.xyz = u_xlat1.xyz + u_xlat3.xyz;
        u_xlat3.xyz = u_xlat1.xyz * float3(34.0, 34.0, 34.0) + float3(1.0, 1.0, 1.0);
        u_xlat1.xyz = u_xlat1.xyz * u_xlat3.xyz;
        u_xlat3.xyz = u_xlat1.xyz * float3(0.00346020772, 0.00346020772, 0.00346020772);
        u_xlat3.xyz = floor(u_xlat3.xyz);
        u_xlat1.xyz = (-u_xlat3.xyz) * float3(289.0, 289.0, 289.0) + u_xlat1.xyz;
        u_xlat1.xyz = u_xlat1.xyz * float3(0.024390243, 0.024390243, 0.024390243);
        u_xlat1.xyz = fract(u_xlat1.xyz);
        u_xlat3.xyz = u_xlat1.xyz * float3(2.0, 2.0, 2.0) + float3(-0.5, -0.5, -0.5);
        u_xlat1.xyz = u_xlat1.xyz * float3(2.0, 2.0, 2.0) + float3(-1.0, -1.0, -1.0);
        u_xlat3.xyz = floor(u_xlat3.xyz);
        u_xlat3.xyz = u_xlat1.xyz + (-u_xlat3.xyz);
        u_xlat1.xyz = abs(u_xlat1.xyz) + float3(-0.5, -0.5, -0.5);
        u_xlat5.xyz = u_xlat1.xyz * u_xlat1.xyz;
        u_xlat5.xyz = u_xlat3.xyz * u_xlat3.xyz + u_xlat5.xyz;
        u_xlat5.xyz = (-u_xlat5.xyz) * float3(0.853734732, 0.853734732, 0.853734732) + float3(1.79284286, 1.79284286, 1.79284286);
        u_xlat6.x = dot(u_xlat2.xy, u_xlat2.xy);
        u_xlat7 = u_xlat2.xyxy + float4(0.211324871, 0.211324871, -0.577350259, -0.577350259);
        u_xlat7.xy = u_xlat4.zw + u_xlat7.xy;
        u_xlat6.y = dot(u_xlat7.xy, u_xlat7.xy);
        u_xlat6.z = dot(u_xlat7.zw, u_xlat7.zw);
        u_xlat4.xyz = (-u_xlat6.xyz) + float3(0.5, 0.5, 0.5);
        u_xlat4.xyz = max(u_xlat4.xyz, float3(0.0, 0.0, 0.0));
        u_xlat4.xyz = u_xlat4.xyz * u_xlat4.xyz;
        u_xlat4.xyz = u_xlat4.xyz * u_xlat4.xyz;
        u_xlat4.xyz = u_xlat5.xyz * u_xlat4.xyz;
        u_xlat1.x = u_xlat2.y * u_xlat1.x;
        u_xlat10.xy = u_xlat1.yz * u_xlat7.yw;
        u_xlat5.yz = u_xlat3.yz * u_xlat7.xz + u_xlat10.xy;
        u_xlat5.x = u_xlat3.x * u_xlat2.x + u_xlat1.x;
        u_xlat1.x = dot(u_xlat4.xyz, u_xlat5.xyz);
        u_xlat1.x = u_xlat1.x * 130.0;
        u_xlat2.xz = in_TEXCOORD0.yx;
        u_xlat2.y = 0.0;
        u_xlat1.xyz = u_xlat1.xxx * u_xlat9.xxx + u_xlat2.xyz;
        u_xlat0.xzw = u_xlat0.xzw + (-u_xlat1.yzx);
        u_xlat2.x = float(0.0);
        u_xlat2.z = float(1.0);
        u_xlat3.xy = _Time.yy * _ScrollSpeed.xy + in_TEXCOORD2.xy;
        u_xlat21.xy = u_xlat3.xy * float2(_Frequency);
        u_xlat28 = dot(u_xlat21.xy, float2(0.366025418, 0.366025418));
        u_xlat21.xy = u_xlat3.xy * float2(_Frequency) + float2(u_xlat28);
        u_xlat21.xy = floor(u_xlat21.xy);
        u_xlat4.xy = u_xlat21.xy * float2(0.00346020772, 0.00346020772);
        u_xlat4.xy = floor(u_xlat4.xy);
        u_xlat4.xy = (-u_xlat4.xy) * float2(289.0, 289.0) + u_xlat21.xy;
        u_xlat3.xy = u_xlat3.xy * float2(_Frequency) + (-u_xlat21.xy);
        u_xlat28 = dot(u_xlat21.xy, float2(0.211324871, 0.211324871));
        u_xlat3.xy = float2(u_xlat28) + u_xlat3.xy;
        u_xlatb28 = u_xlat3.y<u_xlat3.x;
        u_xlat5 = (bool(u_xlatb28)) ? float4(1.0, 0.0, -1.0, -0.0) : float4(0.0, 1.0, -0.0, -1.0);
        u_xlat2.y = u_xlat5.y;
        u_xlat2.xyz = u_xlat2.xyz + u_xlat4.yyy;
        u_xlat13.xyz = u_xlat2.xyz * float3(34.0, 34.0, 34.0) + float3(1.0, 1.0, 1.0);
        u_xlat2.xyz = u_xlat2.xyz * u_xlat13.xyz;
        u_xlat13.xyz = u_xlat2.xyz * float3(0.00346020772, 0.00346020772, 0.00346020772);
        u_xlat13.xyz = floor(u_xlat13.xyz);
        u_xlat2.xyz = (-u_xlat13.xyz) * float3(289.0, 289.0, 289.0) + u_xlat2.xyz;
        u_xlat2.xyz = u_xlat4.xxx + u_xlat2.xyz;
        u_xlat4.x = float(0.0);
        u_xlat4.z = float(1.0);
        u_xlat4.y = u_xlat5.x;
        u_xlat2.xyz = u_xlat2.xyz + u_xlat4.xyz;
        u_xlat4.xyz = u_xlat2.xyz * float3(34.0, 34.0, 34.0) + float3(1.0, 1.0, 1.0);
        u_xlat2.xyz = u_xlat2.xyz * u_xlat4.xyz;
        u_xlat4.xyz = u_xlat2.xyz * float3(0.00346020772, 0.00346020772, 0.00346020772);
        u_xlat4.xyz = floor(u_xlat4.xyz);
        u_xlat2.xyz = (-u_xlat4.xyz) * float3(289.0, 289.0, 289.0) + u_xlat2.xyz;
        u_xlat2.xyz = u_xlat2.xyz * float3(0.024390243, 0.024390243, 0.024390243);
        u_xlat2.xyz = fract(u_xlat2.xyz);
        u_xlat4.xyz = u_xlat2.xyz * float3(2.0, 2.0, 2.0) + float3(-0.5, -0.5, -0.5);
        u_xlat2.xyz = u_xlat2.xyz * float3(2.0, 2.0, 2.0) + float3(-1.0, -1.0, -1.0);
        u_xlat4.xyz = floor(u_xlat4.xyz);
        u_xlat4.xyz = u_xlat2.xyz + (-u_xlat4.xyz);
        u_xlat2.xyz = abs(u_xlat2.xyz) + float3(-0.5, -0.5, -0.5);
        u_xlat6.xyz = u_xlat2.xyz * u_xlat2.xyz;
        u_xlat6.xyz = u_xlat4.xyz * u_xlat4.xyz + u_xlat6.xyz;
        u_xlat6.xyz = (-u_xlat6.xyz) * float3(0.853734732, 0.853734732, 0.853734732) + float3(1.79284286, 1.79284286, 1.79284286);
        u_xlat7.x = dot(u_xlat3.xy, u_xlat3.xy);
        u_xlat8 = u_xlat3.xyxy + float4(0.211324871, 0.211324871, -0.577350259, -0.577350259);
        u_xlat8.xy = u_xlat5.zw + u_xlat8.xy;
        u_xlat7.y = dot(u_xlat8.xy, u_xlat8.xy);
        u_xlat7.z = dot(u_xlat8.zw, u_xlat8.zw);
        u_xlat5.xyz = (-u_xlat7.xyz) + float3(0.5, 0.5, 0.5);
        u_xlat5.xyz = max(u_xlat5.xyz, float3(0.0, 0.0, 0.0));
        u_xlat5.xyz = u_xlat5.xyz * u_xlat5.xyz;
        u_xlat5.xyz = u_xlat5.xyz * u_xlat5.xyz;
        u_xlat5.xyz = u_xlat6.xyz * u_xlat5.xyz;
        u_xlat28 = u_xlat3.y * u_xlat2.x;
        u_xlat2.xy = u_xlat2.yz * u_xlat8.yw;
        u_xlat2.yz = u_xlat4.yz * u_xlat8.xz + u_xlat2.xy;
        u_xlat2.x = u_xlat4.x * u_xlat3.x + u_xlat28;
        u_xlat28 = dot(u_xlat5.xyz, u_xlat2.xyz);
        u_xlat9.x = u_xlat9.x * u_xlat28;
        u_xlat2.xz = in_TEXCOORD2.yx;
        u_xlat2.y = 0.0;
        u_xlat2.xyz = u_xlat9.xxx * float3(130.0, 130.0, 130.0) + u_xlat2.xyz;
        u_xlat1.xyz = (-u_xlat1.xyz) + u_xlat2.xyz;
        u_xlat2.xyz = u_xlat0.xzw * u_xlat1.xyz;
        u_xlat0.xyz = u_xlat0.wxz * u_xlat1.yzx + (-u_xlat2.xyz);
        u_xlat27 = dot(u_xlat0.xyz, u_xlat0.xyz);
        u_xlat27 = rsqrt(u_xlat27);
        u_xlat0.xyz = float3(u_xlat27) * u_xlat0.xyz;
        u_xlat1.x = dot(u_xlat0.xyz, hlslcc_mtx4x4unity_WorldToObject[0].xyz);
        u_xlat1.y = dot(u_xlat0.xyz, hlslcc_mtx4x4unity_WorldToObject[1].xyz);
        u_xlat1.z = dot(u_xlat0.xyz, hlslcc_mtx4x4unity_WorldToObject[2].xyz);
        u_xlat0.x = dot(u_xlat1.xyz, u_xlat1.xyz);
        u_xlat0.x = rsqrt(u_xlat0.x);
        result.normal.xyz = u_xlat0.xxx * u_xlat1.xyz;
        u_xlat0.xyz = in_POSITION0.yyy * hlslcc_mtx4x4unity_ObjectToWorld[1].xyz;
        u_xlat0.xyz = hlslcc_mtx4x4unity_ObjectToWorld[0].xyz * in_POSITION0.xxx + u_xlat0.xyz;
        u_xlat0.xyz = hlslcc_mtx4x4unity_ObjectToWorld[2].xyz * in_POSITION0.zzz + u_xlat0.xyz;
        u_xlat0.xyz = hlslcc_mtx4x4unity_ObjectToWorld[3].xyz * in_POSITION0.www + u_xlat0.xyz;
        u_xlat0.xyz = (-u_xlat0.xyz) + _WorldSpaceCameraPos.xyz;
        u_xlat27 = dot(u_xlat0.xyz, u_xlat0.xyz);
        u_xlat27 = rsqrt(u_xlat27);
        result.color.xyz = float3(u_xlat27) * u_xlat0.xyz;
        return result;

    }
    fragment float4 portraitRhythm_waves(Raster in [[stage_in]],constant Uniforms& u [[buffer(0)]]) {
        float value=saturate(dot(in.normal.xyz,in.color.xyz));
        value=exp2(log2(value)*u.material.w);
        return float4(value*u.wave.fresnel.rgb+u.wave.albedo.rgb,u.wave.albedo.a);
    }
    """
}


// Scalar column-major math keeps the actual wave geometry executable on Linux
// for parity against the configured camera/transform implementation.
private enum PortraitRhythmWaveData {
    typealias JSON = [String: Any]
    static let identity: [Double] = [1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]
    static func object(_ value: Any?) -> JSON { value as? JSON ?? [:] }
    static func objects(_ value: Any?) -> [JSON] { value as? [JSON] ?? [] }
    static func string(_ value: Any?) -> String { value as? String ?? "" }
    static func number(_ value: Any?, _ fallback: Double = 0) -> Double { (value as? NSNumber)?.doubleValue ?? fallback }
    static func integer(_ value: Any?) -> Int { (value as? NSNumber)?.intValue ?? 0 }
    static func load(_ root: URL, _ path: String) throws -> JSON { try PortraitRhythmAssetJSON.load(path,root:root) }
    static func color(_ value: Any?) -> SIMD4<Double> {
        let values = value as? [Double] ?? [0,0,0,0]
        return SIMD4(values[0],values[1],values[2],values[3])
    }
    static func column(_ matrix: [Double], _ i: Int) -> SIMD4<Double> {
        SIMD4(matrix[i*4],matrix[i*4+1],matrix[i*4+2],matrix[i*4+3])
    }
    static func compose(_ node: JSON) -> [Double] {
        let p = node["position"] as? [Double] ?? [0,0,0]
        let q = node["rotation"] as? [Double] ?? [0,0,0,1]
        let s = node["scale"] as? [Double] ?? [1,1,1]
        let n = sqrt(q.reduce(0) { $0+$1*$1 })
        let divisor = n == 0 ? 1 : n
        let x=q[0]/divisor,y=q[1]/divisor,z=q[2]/divisor,w=q[3]/divisor
        return [(1-2*(y*y+z*z))*s[0],2*(x*y+w*z)*s[0],2*(x*z-w*y)*s[0],0,
                2*(x*y-w*z)*s[1],(1-2*(x*x+z*z))*s[1],2*(y*z+w*x)*s[1],0,
                2*(x*z+w*y)*s[2],2*(y*z-w*x)*s[2],(1-2*(x*x+y*y))*s[2],0,p[0],p[1],p[2],1]
    }
    static func multiply(_ a: [Double], _ b: [Double]) -> [Double] {
        var result=Array(repeating:0.0,count:16)
        for c in 0..<4 { for r in 0..<4 { for k in 0..<4 { result[c*4+r] += a[k*4+r]*b[c*4+k] } } }
        return result
    }
    static func point(_ m: [Double], _ p: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(m[0]*p.x+m[4]*p.y+m[8]*p.z+m[12],m[1]*p.x+m[5]*p.y+m[9]*p.z+m[13],m[2]*p.x+m[6]*p.y+m[10]*p.z+m[14])
    }
    static func inverse(_ m: [Double]) -> [Double] {
        let a=m[0],b=m[4],c=m[8],d=m[1],e=m[5],f=m[9],g=m[2],h=m[6],i=m[10]
        let determinant=a*(e*i-f*h)-b*(d*i-f*g)+c*(d*h-e*g)
        var r=[(e*i-f*h)/determinant,(f*g-d*i)/determinant,(d*h-e*g)/determinant,0,
               (c*h-b*i)/determinant,(a*i-c*g)/determinant,(b*g-a*h)/determinant,0,
               (b*f-c*e)/determinant,(c*d-a*f)/determinant,(a*e-b*d)/determinant,0,0,0,0,1]
        for j in 0..<3 { r[12+j] = -(r[j]*m[12]+r[4+j]*m[13]+r[8+j]*m[14]) }
        return r
    }
}
