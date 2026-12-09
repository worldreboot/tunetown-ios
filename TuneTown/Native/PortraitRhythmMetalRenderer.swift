import Foundation
import MetalKit

/// Native Metal rendering of the configured portrait meshes/materials. This class
/// never owns audio, hit windows, input, scoring or reward submission.
final class PortraitRhythmMetalRenderer {
    private struct Uniforms { var material: SIMD4<Float>; var flags: SIMD4<Float>; var wave: PortraitRhythmMetalWaveUniforms }
    private struct PipelineKey: Hashable {
        var shader: String; var blend: String; var samples: Int; var color: UInt; var depth: UInt
        var rgbOnly: Bool
    }
    private final class GPUFailure: @unchecked Sendable {
        private let lock = NSLock()
        private var message: String?
        func store(_ value: String) { lock.lock(); message = value; lock.unlock() }
        func read() -> String? { lock.lock(); defer { lock.unlock() }; return message }
    }
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let library: MTLLibrary
    private let geometry: PortraitRhythmNativeGeometry
    private let effects: PortraitRhythmMetalEffects
    private let waves: PortraitRhythmMetalWaves
    private let trackEqualizer: PortraitRhythmMetalTrackEqualizer
    private let assetRoot: URL
    private var configuration: PortraitRhythmConfiguration?
    private var textures: [String: MTLTexture] = [:]
    private let white: MTLTexture
    private let clampSampler: MTLSamplerState
    private let repeatSampler: MTLSamplerState
    private var pipelines: [PipelineKey: MTLRenderPipelineState] = [:]
    private var depthStates: [Int: MTLDepthStencilState] = [:]
    private let inFlight = DispatchSemaphore(value: 3)
    private let gpuFailure = GPUFailure()
    private var vertexBuffers: [MTLBuffer?] = [nil,nil,nil]
    private var frameIndex = 0
    /// Vertices submitted in the last drawn frame (profiling).
    private(set) var lastVertexCount = 0

    init(device: MTLDevice, assetRoot: URL) throws {
        self.device = device; self.assetRoot = assetRoot
        guard let queue = device.makeCommandQueue() else { throw PortraitRhythmMetalError.device("Cannot create command queue") }
        self.queue = queue; queue.label = "PortraitRhythm native presentation"
        let options = MTLCompileOptions(); options.languageVersion = .version2_4
        do { library = try device.makeLibrary(source: Self.metalSource + "\n" + PortraitRhythmMetalWaves.shaderSource, options: options) }
        catch { throw PortraitRhythmMetalError.shader(error.localizedDescription) }
        geometry = try PortraitRhythmNativeGeometry(assetRoot: assetRoot)
        effects = try PortraitRhythmMetalEffects(assetRoot: assetRoot)
        waves = try PortraitRhythmMetalWaves(assetRoot: assetRoot)
        trackEqualizer = try PortraitRhythmMetalTrackEqualizer(assetRoot: assetRoot)
        let whiteDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,width: 1,height: 1,mipmapped: false)
        whiteDescriptor.usage = .shaderRead
        guard let white = device.makeTexture(descriptor: whiteDescriptor) else { throw PortraitRhythmMetalError.device("Cannot allocate white texture") }
        let bytes: [UInt8] = [255,255,255,255]
        bytes.withUnsafeBytes { white.replace(region: MTLRegionMake2D(0,0,1,1),mipmapLevel: 0,withBytes: $0.baseAddress!,bytesPerRow: 4) }
        self.white = white
        let sampler = MTLSamplerDescriptor(); sampler.minFilter = .linear; sampler.magFilter = .linear
        sampler.sAddressMode = .clampToEdge; sampler.tAddressMode = .clampToEdge
        guard let clampSampler = device.makeSamplerState(descriptor:sampler) else { throw PortraitRhythmMetalError.device("Cannot allocate sampler") }
        self.clampSampler = clampSampler
        sampler.sAddressMode = .repeat; sampler.tAddressMode = .repeat
        guard let repeatSampler = device.makeSamplerState(descriptor:sampler) else { throw PortraitRhythmMetalError.device("Cannot allocate repeat sampler") }
        self.repeatSampler = repeatSampler
        for test in [false,true] { for write in [false,true] {
            let descriptor = MTLDepthStencilDescriptor()
            descriptor.depthCompareFunction = test ? .lessEqual : .always; descriptor.isDepthWriteEnabled = write
            guard let state = device.makeDepthStencilState(descriptor: descriptor) else { throw PortraitRhythmMetalError.device("Cannot allocate depth state") }
            depthStates[(test ? 2 : 0)+(write ? 1 : 0)] = state
        } }
        // Init runs off the main thread. Decode and compile before announcing
        // readiness; an omitted/corrupt asset is a visible startup failure.
        let samples = device.supportsTextureSampleCount(4) ? 4 : 1
        for shader in PortraitRhythmMetalShader.allCases { for blend in PortraitRhythmMetalBlend.allCases {
            _ = try pipeline(shader: shader,blend: blend,samples: samples,color: .bgra8Unorm,depth: .depth32Float)
        } }
        for blend in PortraitRhythmMetalBlend.allCases {
            _ = try pipeline(shader:.textured,blend:blend,samples:samples,color:.bgra8Unorm,depth:.depth32Float,rgbOnly:true)
        }
        try prewarmTextures()
    }

    func configure(_ configuration: PortraitRhythmConfiguration) throws {
        try geometry.configure(configuration)
        trackEqualizer.reset()
        self.configuration = configuration
    }

    /// Highway edges by screen height for this drawable, from the same projection
    /// the frame is drawn with. Used to map touches to the lane under the finger.
    func laneEdges(drawableSize: CGSize) throws -> RhythmLaneEdges {
        RhythmLaneEdges(projection: try geometry.projection(width: Double(drawableSize.width), height: Double(drawableSize.height)))
    }

    /// false means no drawable or all three streaming buffers are in flight.
    /// Native gameplay continues from its audio clock; renderer never waits GPU.
    @discardableResult
    func draw(frame: PortraitRhythmFrame, in view: MTKView) throws -> Bool {
        if let failure = gpuFailure.read() { throw PortraitRhythmMetalError.device(failure) }
        guard let configuration else { throw PortraitRhythmMetalError.frame("Renderer is not configured") }
        guard frame.generation == configuration.generation else { return false }
        guard frame.time.isFinite else { throw PortraitRhythmMetalError.frame("Nonfinite song clock") }
        guard view.drawableSize.width > 0, view.drawableSize.height > 0,
              inFlight.wait(timeout: .now()) == .success else { return false }
        var submitted = false
        defer { if !submitted { inFlight.signal() } }
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return false }
        let viewport = view.drawableSize
        let track = try geometry.projection(width: Double(viewport.width),height: Double(viewport.height))
        let extra = effects.draws(configuration: configuration,frame: frame,projection: track,viewport: viewport)
        let intensity = geometry.visualIntensity(for:frame.combo)
        let equalizer = trackEqualizer.draw(time:frame.time,intensity:intensity,meters:frame.eq,
            baseColor:SIMD4<Float>(BSEffectData.hex(configuration.chart.color)),darkColor:SIMD4(0,0,0,1),track:track)
        // Built up with explicit types: as one chained `+` expression, Xcode's type checker gave
        // up on it ("unable to type-check this expression in reasonable time").
        var allDraws: [PortraitRhythmMetalDraw] = geometry.background(frame:frame,track:track)
        allDraws.append(waves.draw(time:max(0,frame.time),viewport:viewport))
        allDraws.append(contentsOf: extra.background)
        allDraws.append(Self.depthReset)
        allDraws.append(contentsOf: geometry.trackDraws(frame:frame,track:track,equalizer:equalizer))
        allDraws.append(contentsOf: geometry.noteDraws(frame:frame,track:track))
        allDraws.append(contentsOf: extra.foreground)
        let draws: [PortraitRhythmMetalDraw] = allDraws.filter { !$0.vertices.isEmpty }
        let count = draws.reduce(0) { $0+$1.vertices.count }
        lastVertexCount = count
        guard count > 0 else { return false }
        let size = count * MemoryLayout<PortraitRhythmMetalVertex>.stride, slot = frameIndex % 3
        if vertexBuffers[slot] == nil || vertexBuffers[slot]!.length < size {
            let capacity = max(1 << 20, ((size + 65535) / 65536) * 65536)
            vertexBuffers[slot] = device.makeBuffer(length:capacity,options:.storageModeShared)
            vertexBuffers[slot]?.label = "PortraitRhythm native vertices \(slot)"
        }
        guard let buffer = vertexBuffers[slot] else { throw PortraitRhythmMetalError.device("Cannot allocate native mesh stream") }
        var offset = 0
        for draw in draws {
            draw.vertices.withUnsafeBytes { raw in
                if let source = raw.baseAddress { buffer.contents().advanced(by:offset).copyMemory(from:source,byteCount:raw.count) }
            }
            offset += draw.vertices.count * MemoryLayout<PortraitRhythmMetalVertex>.stride
        }
        guard let command = queue.makeCommandBuffer() else { throw PortraitRhythmMetalError.device("Cannot create frame command buffer") }
        command.label = "PortraitRhythm frame \(frame.generation):\(frame.sequence)"
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0,0,0,1)
        pass.depthAttachment.loadAction = .clear; pass.depthAttachment.clearDepth = 1
        guard let encoder = command.makeRenderCommandEncoder(descriptor:pass) else { throw PortraitRhythmMetalError.device("Cannot create native render pass") }
        encoder.label = "Source highway, notes, HUD and particles"
        encoder.setCullMode(.none)
        encoder.setViewport(MTLViewport(originX:0,originY:0,width:Double(viewport.width),height:Double(viewport.height),znear:0,zfar:1))
        offset = 0
        do {
            for draw in draws {
                let pipeline = try pipeline(shader:draw.shader,blend:draw.blend,samples:view.sampleCount,
                                            color:view.colorPixelFormat,depth:view.depthStencilPixelFormat,rgbOnly:draw.rgbOnly)
                encoder.setRenderPipelineState(pipeline)
                encoder.setDepthStencilState(depthStates[(draw.depthTest ? 2 : 0)+(draw.depthWrite ? 1 : 0)])
                encoder.setCullMode(draw.cullBack ? .back : .none)
                encoder.setFrontFacing(draw.frontFace == .clockwise ? .clockwise : .counterClockwise)
                encoder.setVertexBuffer(buffer,offset:offset,index:0)
                var uniforms = Uniforms(material:draw.material,flags:SIMD4(draw.blend == .premultiplied ? 1 : 0,0,0,0),wave:draw.wave)
                encoder.setVertexBytes(&uniforms,length:MemoryLayout<Uniforms>.stride,index:1)
                encoder.setFragmentBytes(&uniforms,length:MemoryLayout<Uniforms>.stride,index:0)
                encoder.setFragmentTexture(try texture(draw.texture),index:0)
                encoder.setFragmentTexture(try texture(draw.secondaryTexture),index:1)
                encoder.setFragmentSamplerState(draw.shader == .plasma ? repeatSampler : clampSampler,index:0)
                encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:draw.vertices.count)
                offset += draw.vertices.count * MemoryLayout<PortraitRhythmMetalVertex>.stride
            }
            encoder.endEncoding()
        } catch {
            encoder.endEncoding(); throw error
        }
        let semaphore = inFlight, failure = gpuFailure, profiler = RhythmRunProfiler.shared
        command.addCompletedHandler { completed in
            if completed.status == .error { failure.store(completed.error?.localizedDescription ?? "Native GPU frame failed") }
            profiler?.recordGPU(milliseconds: (completed.gpuEndTime - completed.gpuStartTime) * 1000)
            semaphore.signal()
        }
        command.present(drawable)
        submitted = true; frameIndex += 1; command.commit()
        return true
    }

    private func pipeline(shader: PortraitRhythmMetalShader, blend: PortraitRhythmMetalBlend, samples: Int,
                          color: MTLPixelFormat, depth: MTLPixelFormat, rgbOnly: Bool = false) throws -> MTLRenderPipelineState {
        let key = PipelineKey(shader:shader.rawValue,blend:blend.rawValue,samples:samples,color:color.rawValue,depth:depth.rawValue,rgbOnly:rgbOnly)
        if let existing = pipelines[key] { return existing }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "PortraitRhythm \(shader.rawValue)/\(blend.rawValue)"
        descriptor.vertexFunction = library.makeFunction(name:shader == .waves ? "portraitRhythm_waves_vertex" : "portraitRhythm_vertex")
        descriptor.fragmentFunction = library.makeFunction(name:"portraitRhythm_"+shader.rawValue)
        guard descriptor.vertexFunction != nil, descriptor.fragmentFunction != nil else {
            throw PortraitRhythmMetalError.shader("Missing native entry point \(shader.rawValue)")
        }
        descriptor.rasterSampleCount = samples; descriptor.depthAttachmentPixelFormat = depth
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = color; attachment.isBlendingEnabled = blend != .opaque
        attachment.rgbBlendOperation = .add; attachment.alphaBlendOperation = .add
        switch blend {
        case .opaque: break
        case .alpha:
            attachment.sourceRGBBlendFactor = .sourceAlpha; attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.sourceAlphaBlendFactor = .sourceAlpha; attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        case .additive:
            attachment.sourceRGBBlendFactor = .sourceAlpha; attachment.destinationRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .sourceAlpha; attachment.destinationAlphaBlendFactor = .one
        case .addOne:
            attachment.sourceRGBBlendFactor = .one; attachment.destinationRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .one; attachment.destinationAlphaBlendFactor = .one
        case .premultiplied:
            attachment.sourceRGBBlendFactor = .one; attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.sourceAlphaBlendFactor = .one; attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        if shader == .haze || rgbOnly { attachment.writeMask = [.red,.green,.blue] }
        if shader == .depthReset { attachment.writeMask = [] }
        do {
            let pipeline = try device.makeRenderPipelineState(descriptor:descriptor)
            pipelines[key] = pipeline; return pipeline
        } catch { throw PortraitRhythmMetalError.shader(error.localizedDescription) }
    }

    private func texture(_ path: String?) throws -> MTLTexture {
        guard let path, !path.isEmpty else { return white }
        let canonical = path.replacingOccurrences(of:".webp",with:".png")
        guard let value = textures[canonical] else { throw PortraitRhythmMetalError.asset("Texture was not prepared: \(canonical)") }
        return value
    }

    // The orthographic background and perspective highway use independent
    // depth projections. Match the source depth clear between them without
    // ending a memoryless MSAA render pass or discarding its color samples.
    private static let depthReset = PortraitRhythmMetalDraw(vertices:[
        PortraitRhythmMetalVertex(position:SIMD4(-1,-1,1,1)),
        PortraitRhythmMetalVertex(position:SIMD4(3,-1,1,1)),
        PortraitRhythmMetalVertex(position:SIMD4(-1,3,1,1))
    ],shader:.depthReset,blend:.opaque,depthWrite:true)

    private func prewarmTextures() throws {
        let manifest = try PortraitRhythmAssetJSON.load("texture-bytes.json", root: assetRoot)
        guard manifest["format"] as? String == "rgba8Unorm",
              manifest["alpha"] as? String == "straight", manifest["origin"] as? String == "bottomLeft",
              let entries = manifest["textures"] as? [String: [String: Any]], !entries.isEmpty else {
            throw PortraitRhythmMetalError.asset("Invalid native texture byte manifest")
        }
        for (key, entry) in entries {
            guard let path = entry["path"] as? String, path.hasPrefix("assets/"), !path.contains(".."),
                  let width = entry["width"] as? Int, let height = entry["height"] as? Int,
                  let bytesPerRow = entry["bytesPerRow"] as? Int,
                  width > 0, height > 0, width <= 8192, height <= 8192, bytesPerRow == width * 4 else {
                throw PortraitRhythmMetalError.asset("Invalid source texture entry: \(key)")
            }
            let bytes = try Data(contentsOf:assetRoot.appendingPathComponent(path),options:.mappedIfSafe)
            guard bytes.count == bytesPerRow * height else { throw PortraitRhythmMetalError.asset("Truncated texture: \(path)") }
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:width,height:height,mipmapped:false)
            descriptor.usage = .shaderRead
            guard let texture = device.makeTexture(descriptor:descriptor) else { throw PortraitRhythmMetalError.device("Cannot allocate texture: \(path)") }
            texture.label = key
            // Packaging supplies exact decoded straight-alpha source channels,
            // already in GL UNPACK_FLIP_Y order. No ImageIO premultiplication,
            // gamma conversion, lossy unpremultiply or runtime image decoding.
            bytes.withUnsafeBytes { texture.replace(region:MTLRegionMake2D(0,0,width,height),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:bytesPerRow) }
            textures[key] = texture
        }
        _ = try texture("assets/game/lanes_3.png")
    }

    // Native equivalents of configured shaders 706, 714, 702, 685 and 699.
    // Gamma/LDR output is intentional: the source gameplay camera has no bloom.
    private static let metalSource = """
    #include <metal_stdlib>
    using namespace metal;
    struct SourceVertex { float4 position; float2 uv; float4 color; float4 normal; };
    struct Raster { float4 position [[position]]; float2 uv; float4 color; float4 normal; };
    struct WaveUniforms { float4x4 objectToWorld; float4x4 worldToObject; float4 scroll; float4 fresnel; float4 albedo; float4 camera; };
    struct Uniforms { float4 material; float4 flags; WaveUniforms wave; };
    vertex Raster portraitRhythm_vertex(const device SourceVertex *vertices [[buffer(0)]], uint id [[vertex_id]]) {
        Raster result; SourceVertex v=vertices[id];
        result.position=v.position; result.uv=v.uv; result.color=v.color;
        result.normal=float4(normalize(v.normal.xyz),v.normal.w);
        return result;
    }
    fragment float4 portraitRhythm_depthReset() { return float4(0); }
    fragment float4 portraitRhythm_textured(Raster in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                                     texture2d<float> main [[texture(0)]], sampler s [[sampler(0)]]) {
        float4 color=main.sample(s,in.uv)*in.color;
        color.a*=in.normal.w;
        if(u.flags.x>0.5) color.rgb*=color.a;
        return color;
    }
    fragment float4 portraitRhythm_matcap(Raster in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                                   texture2d<float> albedo [[texture(0)]], texture2d<float> matcap [[texture(1)]], sampler s [[sampler(0)]]) {
        // Shader706 computes matcap UV from the normalized vertex normal, then
        // interpolates it; renormalizing in the fragment changes the highlights.
        float3 base=albedo.sample(s,in.uv).rgb+u.material.x*matcap.sample(s,in.normal.xy*0.5+0.5).rgb;
        float4 color=mix(float4(base,1)*in.color,in.color,u.material.y);
        color.a*=in.normal.w;
        return color;
    }
    fragment float4 portraitRhythm_haze(Raster in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                                 texture2d<float> main [[texture(0)]], sampler s [[sampler(0)]]) {
        float4 color=main.sample(s,in.uv)*in.color*u.material.x;
        color.a=saturate(color.a*in.normal.w);
        return color;
    }
    fragment float4 portraitRhythm_sdf(Raster in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                                texture2d<float> atlas [[texture(0)]], sampler s [[sampler(0)]]) {
        float a=atlas.sample(s,in.uv).a;
        float scale=max(in.normal.w,0.00001);
        float coverage=saturate((a-u.material.z)*scale+0.5);
        float alpha=in.color.a*coverage;
        return float4(in.color.rgb*alpha,alpha);
    }
    fragment float4 portraitRhythm_plasma(Raster in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                                   texture2d<float> noise [[texture(0)]], sampler s [[sampler(0)]]) {
        float2 p=in.uv*0.25-0.125;
        float ratio=min(abs(p.x),abs(p.y))/max(max(abs(p.x),abs(p.y)),1.0e-20);
        float ratio2=ratio*ratio;
        float polynomial=((((ratio2*0.0208350997-0.0851330012)*ratio2+0.180141002)*ratio2-0.330299497)*ratio2+0.999866009);
        float angle=ratio*polynomial;
        if(abs(p.y)<abs(p.x)) angle=1.57079637-angle;
        if(p.y<0) angle-=3.14159274;
        if(max(p.y,p.x)>=0 && min(p.y,p.x)<0) angle=-angle;
        float radius=length(p);
        float2 polar=float2((1.10000002-min(radius*3.0+0.349999994,1.0))*radius*2.0,angle*0.159235656);
        float4 scroll=fract((u.material.x/20.0)*float4(-0.125,0.25,-0.25,-0.25));
        float2 first=noise.sample(s,polar+scroll.xy).xy, second=noise.sample(s,polar+scroll.zw).xy;
        float value=first.x*10.0*second.x*second.y*first.y+saturate(first.y+0.5)*0.150000006;
        float strength=(1.0-min(radius*9.0,1.0))*u.material.y;
        // Source ONE/ONE shader RGB deliberately ignores _Tint.a.
        return (value*(in.color-float4(0,0,0,1))+float4(0,0,0,1))*strength;
    }
    """
}
