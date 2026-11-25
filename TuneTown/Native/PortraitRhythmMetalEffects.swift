import Foundation
import CoreGraphics
import simd

/// Native samplers of the configured visualizer scene, AnimationClips and HUD.
/// TuneTown supplies four-lane judgments and measured audio. The combo adapter
/// triggers impact 4 at the configured 3/6/10/25 thresholds.
///
/// Scene data is read from JSON once at load (visualizer nodes, impact clips,
/// EQ mapping); per-frame work only evaluates the compiled curves. Results are
/// bit-identical to sampling the JSON directly.
final class PortraitRhythmMetalEffects {
    private typealias D = BSEffectData
    private let effects: BSEffectJSON
    private let visualizer: BSEffectJSON
    private let rules: BSEffectJSON
    private let hud: PortraitRhythmMetalHUD
    private let particles: PortraitRhythmMetalParticles
    private let trackParticles: PortraitRhythmMetalTrackParticles
    private var generation = -1
    private var previousTime = -Double.infinity
    private var previousTier = -1
    private var impacts: [(time: Double, id: String)] = []
    private var stageFrom = 0.0, stageTo = 0.0, stageStart = -Double.infinity
    private var plasmaStart = -Double.infinity
    private var lastIntensity = 0
    private var seenJudgments = Set<Int>()
    private struct Node {
        var source: BSEffectJSON, path: String, parent: Int
        var position: SIMD3<Double>, rotation: SIMD4<Double>, scale: SIMD3<Double>, color: SIMD4<Double>
        var enabled: Bool, active: Bool, visible = true
        var matrix = matrix_identity_double4x4
        init(_ source: BSEffectJSON, path: String, parent: Int) {
            self.source=source; self.path=path; self.parent=parent
            position=D.vector(source["position"]); rotation=D.color(source["rotation"], SIMD4(0,0,0,1)); scale=D.vector(source["scale"], .one); color=D.color(source["color"])
            enabled=D.flag(source["enabled"], true); active=D.flag(source["active"], true)
        }
    }
    private struct Ordered { var draw: PortraitRhythmMetalDraw; var queue: Int; var depth: Double; var index: Int }

    // MARK: Compiled scene data

    /// SpriteRenderer geometry inputs for one node.
    private struct Sprite { var size: [Double], pivot: [Double], texture: String, flipX: Bool, flipY: Bool }
    private struct Milestone { var count: Int, color: String, showStreakText: Bool }
    private struct EQResampler {
        let entries: [(offset: Int, amount: Double)]
        let total: Double
        let map: BSCurve
        let hasMap: Bool
        init(scene: BSEffectJSON) {
            let sorted=D.objects(scene["eqEntries"]).enumerated().sorted{D.integer($0.element["order"])<D.integer($1.element["order"])}
            entries=sorted.map{($0.offset,D.number($0.element["amountOfEQ"]))}
            total=entries.reduce(0.0){$0+$1.amount}
            let keys=D.objects(D.object(scene["gainToEQMap"])["keys"])
            map=BSCurve(keys);hasMap = !keys.isEmpty
        }
        func resample(_ meters: [Double], count: Int) -> [Double] {
            guard !meters.isEmpty,total>0,count>0 else{return Array(repeating:0,count:max(0,count))}
            var position=0.0,centers:[(Double,Double)]=[]
            for entry in entries {let start=position;position+=entry.amount/total;centers.append(((start+position)/2,entry.offset<meters.count ? meters[entry.offset]:0))}
            centers.insert((0,centers[0].1),at:0);centers.append((1,centers.last!.1))
            return (0..<count).map { i in
                let x=(Double(i)+0.5)/Double(count),j=centers.firstIndex(where:{$0.0>=x}) ?? centers.count-1,a=centers[max(0,j-1)],b=centers[j]
                let value=a.1+(b.1-a.1)*(a.0==b.0 ? 0:(x-a.0)/(b.0-a.0))
                return hasMap ? map.evaluate(value):value
            }
        }
    }
    private struct Plasma { var locals: [SIMD3<Double>], uvs: [SIMD2<Float>], texture: String, strength: Double }
    private struct Equalizer {
        var valid: Bool, rect: [Double], border: [Double]
        var widthPerBar: Double, minHeightRatio: Double, maxHeight: Double, exponent: Double, barSpacing: Double
        var texture: String
    }
    private enum VisualizerKind { case plasma(Plasma), equalizer(Equalizer), sprite(Sprite?, gradientRect: [Double]?, blend: PortraitRhythmMetalBlend, isSpeaker: Bool) }
    private struct VisualizerNode {
        var proto: Node
        var scaler: (low: Double, high: Double)?
        var rotator: (speed: Double, extra: Double)?
        var excluded: Bool
        var queue: Int
        var kind: VisualizerKind
    }
    private struct ImpactCurve { var node: Int, property: String, attribute: String, x: BSCurve, y: BSCurve, z: BSCurve, w: BSCurve }
    private struct ColorLink { var node: Int, source: Int?, targets: [Int?] }
    private struct ImpactProgram {
        var nodes: [Node], sprites: [Sprite?], curves: [ImpactCurve], duration: Double, parent: simd_double4x4, links: [ColorLink]
    }

    private let milestones: [Milestone]
    private let visualIntensity: [Int]
    private let transitionSeconds: Double
    private let feedbackYFraction: Double
    private let speakerHeight: Double, circleHeightFraction: Double, circleCenterFraction: Double
    private let eq: EQResampler
    private let visualizerNodes: [VisualizerNode]
    private let plasmaFadeSeconds: Double
    private let eqBarCount: Int, eqBarFadeStart: Double
    private var impactPrograms: [String: ImpactProgram?] = [:]

    init(assetRoot: URL) throws {
        effects = try D.load(assetRoot, "assets/visuals/effects/scene.json")
        visualizer = try D.load(assetRoot, "assets/visuals/visualizer/scene.json")
        rules = try D.load(assetRoot, "assets/visuals/rules.json")
        hud = try PortraitRhythmMetalHUD(assetRoot: assetRoot)
        particles = try PortraitRhythmMetalParticles(assetRoot: assetRoot)
        trackParticles = try PortraitRhythmMetalTrackParticles(assetRoot: assetRoot)

        milestones = D.objects(D.object(rules["streakMilestones"])["5"]).map { Milestone(count: D.integer($0["count"]), color: D.string($0["color"]), showStreakText: D.flag($0["showStreakText"])) }
        visualIntensity = D.objects(D.object(D.object(rules["background"])["streakVisuals"])["5"]).map { D.integer($0["intensity"]) }
        transitionSeconds = D.number(D.object(rules["background"])["transitionSeconds"], 0.5)
        feedbackYFraction = D.number(rules["accuracyFeedbackYFraction"], 0.7)
        let speaker = D.array(effects["speakerSize"])
        speakerHeight = speaker.count > 1 ? speaker[1] : 19.54
        circleHeightFraction = D.number(rules["hudCircleHeightFraction"], 0.21)
        circleCenterFraction = D.number(rules["hudCircleCenterYFraction"], 0.915)
        eq = EQResampler(scene: visualizer)
        plasmaFadeSeconds = D.number(visualizer["plasmaFadeSeconds"], 0.75)
        eqBarCount = D.integer(visualizer["eqBarCount"], 32)
        eqBarFadeStart = D.number(visualizer["eqBarFadeStart"], 0.3)
        visualizerNodes = Self.compileVisualizer(visualizer)
    }

    func reset() {
        previousTime = -.infinity; previousTier = -1; impacts.removeAll(); seenJudgments.removeAll()
        stageFrom=0; stageTo=0; stageStart = -.infinity; plasmaStart = -.infinity; lastIntensity=0
        hud.reset(); particles.reset(); trackParticles.reset()
    }

    private func stageBlend(_ time: Double) -> Double {
        let duration = transitionSeconds
        return stageFrom + (stageTo-stageFrom) * pow(D.clamp((time-stageStart)/max(duration, 0.0001)), 2)
    }

    func draws(configuration: PortraitRhythmConfiguration, frame: PortraitRhythmFrame, projection: PortraitRhythmTrackProjection, viewport: CGSize) -> PortraitRhythmMetalEffectBatches {
        if generation != configuration.generation || frame.time < previousTime - 0.00001 {
            reset(); generation=configuration.generation
        }
        guard frame.generation == generation, viewport.width > 0, viewport.height > 0 else { return PortraitRhythmMetalEffectBatches() }
        let time=frame.time, tier=milestones.lastIndex(where: { frame.combo >= $0.count }) ?? -1
        let intensity = tier>=0 && tier<visualIntensity.count ? visualIntensity[tier]:0
        if tier > previousTier { impacts.append((time, "4")) }
        if intensity != lastIntensity {
            let next = intensity >= 3 ? 1.0 : 0
            if next != stageTo { stageFrom=stageBlend(time); stageTo=next; stageStart=time }
            plasmaStart=time; lastIntensity=intensity
        }
        let fresh=frame.judgments.filter { seenJudgments.insert($0.id).inserted }
        let streakColor=tier>=0 ? D.hex(milestones[tier].color):SIMD4<Double>.one
        hud.update(time: time, judgments: fresh, combo: frame.combo, priorTier: previousTier, tier: tier, showStreak: tier>=0 && milestones[tier].showStreakText, songColor: streakColor)
        previousTier=tier; previousTime=time
        impacts.removeAll { time-$0.time > 10 }
        var background=visualizerDraws(time: time, color: D.hex(configuration.chart.color), eq: frame.eq, intensity: intensity, viewport: viewport)
        for impact in impacts { background += impactDraws(id: impact.id, age: time-impact.time, viewport: viewport, offset: background.count) }
        background.sort { $0.queue != $1.queue ? $0.queue < $1.queue : ($0.depth != $1.depth ? $0.depth > $1.depth : $0.index < $1.index) }
        let trackFX=trackParticles.draws(configuration:configuration,frame:frame,projection:projection,intensity:intensity,tier:tier)
        let foreground = particles.draws(configuration: configuration, frame: frame, projection: projection, intensity: intensity)
            + trackFX.foreground
            + hud.draws(viewport: viewport, yFraction: feedbackYFraction)
        return PortraitRhythmMetalEffectBatches(background: background.map(\.draw)+trackFX.background, foreground: foreground)
    }

    private func backgroundClip(_ world: SIMD3<Double>, _ viewport: CGSize) -> SIMD4<Float> {
        let height=Double(viewport.height), width=Double(viewport.width)
        let scale=height*circleHeightFraction/speakerHeight
        // Original injected orthographic camera. Metal depth converts [-1,1] to [0,1].
        let z=(world.z+10-0.1)/(2000-0.1)
        return SIMD4(Float(world.x*2*scale/width), Float(world.y*2*scale/height + 2*circleCenterFraction-1), Float(z), 1)
    }
    private static func sprite(_ sprite: BSEffectJSON, node: BSEffectJSON) -> Sprite? {
        let size = D.integer(node["drawMode"]) == 1 ? D.array(node["spriteSize"]) : D.array(sprite["size"])
        let pivot=D.array(sprite["pivot"])
        guard size.count>=2, pivot.count>=2, !D.texture(sprite).isEmpty else { return nil }
        return Sprite(size: size, pivot: pivot, texture: D.texture(sprite), flipX: D.flag(node["flipX"]), flipY: D.flag(node["flipY"]))
    }
    private func spriteDraw(_ sprite: Sprite, node: Node, viewport: CGSize, blend: PortraitRhythmMetalBlend = .alpha, colors: [SIMD4<Double>]? = nil) -> PortraitRhythmMetalDraw {
        let size=sprite.size, pivot=sprite.pivot
        let sx=sprite.flipX ? -1.0 : 1, sy=sprite.flipY ? -1.0 : 1
        let uv: [SIMD2<Double>] = [SIMD2(0,0),SIMD2(1,0),SIMD2(0,1),SIMD2(1,1)]
        let vertices=[0,1,2,2,1,3].map { i -> PortraitRhythmMetalVertex in
            let local=SIMD3((uv[i].x-pivot[0])*size[0]*sx, (uv[i].y-pivot[1])*size[1]*sy, 0)
            return PortraitRhythmMetalVertex(position: backgroundClip(D.point(node.matrix,local),viewport), uv: SIMD2<Float>(uv[i]), color: SIMD4<Float>(colors?[i] ?? node.color))
        }
        return PortraitRhythmMetalDraw(vertices: vertices, texture: sprite.texture, blend: blend, depthTest:true)
    }

    // MARK: Impacts

    private func impactProgram(_ id: String) -> ImpactProgram? {
        if let cached = impactPrograms[id] { return cached }
        let program = compileImpact(id)
        impactPrograms[id] = program
        return program
    }
    private func compileImpact(_ id: String) -> ImpactProgram? {
        let impact=D.object(D.object(effects["impacts"])[id]), clip=D.object(D.object(effects["clips"])[D.string(impact["clip"])])
        guard !impact.isEmpty else { return nil }
        var nodes:[Node]=[]
        func walk(_ node:BSEffectJSON,_ path:String,_ parent:Int) {
            let index=nodes.count; nodes.append(Node(node,path:path,parent:parent))
            for child in D.objects(node["children"]) { let name=D.string(child["name"]); walk(child,path.isEmpty ? name : path+"/"+name,index) }
        }
        walk(D.object(impact["root"]),"",-1)
        var duration=0.0, curves:[ImpactCurve]=[]
        for (key,property) in [("m_PositionCurves","position"),("m_ScaleCurves","scale"),("m_RotationCurves","rotation"),("m_EulerCurves","euler"),("m_FloatCurves","float")] {
            for curve in D.objects(clip[key]) {
                let keys=D.objects(D.object(curve["curve"])["m_Curve"])
                duration=max(duration,D.number(keys.last?["time"]))
                guard let index=nodes.firstIndex(where: {$0.path==D.string(curve["path"])}), !keys.isEmpty else {continue}
                if property=="float" {
                    curves.append(ImpactCurve(node:index,property:property,attribute:D.string(curve["attribute"]),x:BSCurve(keys),y:BSCurve([]),z:BSCurve([]),w:BSCurve([])))
                } else {
                    curves.append(ImpactCurve(node:index,property:property,attribute:"",x:BSCurve(keys,component:"x"),y:BSCurve(keys,component:"y"),z:BSCurve(keys,component:"z"),w:BSCurve(keys,component:"w")))
                }
            }
        }
        var parent=matrix_identity_double4x4
        for ancestor in D.objects(impact["ancestors"]).reversed() where !["Logo","PortraitRhythmVisualizer"].contains(D.string(ancestor["name"])) { parent=parent*D.compose(ancestor) }
        let rendererIndex=Dictionary(uniqueKeysWithValues:nodes.enumerated().compactMap { i,n -> (String,Int)? in let s=D.string(n.source["spriteRenderer"]); return s.isEmpty ? nil : (s,i) })
        var links:[ColorLink]=[]
        for (index,n) in nodes.enumerated() {
            for component in D.objects(n.source["components"]) where D.string(component["class"])=="SpriteRendererColorLink" {
                let data=D.object(component["data"]),source=D.string(component["key"]),file=source.split(separator:":").first.map(String.init) ?? ""
                guard D.flag(data["m_Enabled"]) else{continue}
                let src=rendererIndex[file+":"+String(D.integer(D.object(data["src"])["m_PathID"]))]
                let targets=D.objects(data["targets"]).reversed().map{rendererIndex[file+":"+String(D.integer($0["m_PathID"]))]}
                links.append(ColorLink(node:index,source:src,targets:targets))
            }
        }
        let sprites=nodes.map{Self.sprite(D.object(D.object(effects["sprites"])[D.string($0.source["sprite"])]),node:$0.source)}
        return ImpactProgram(nodes:nodes,sprites:sprites,curves:curves,duration:duration,parent:parent,links:links)
    }
    private func impactDraws(id: String, age: Double, viewport: CGSize, offset: Int) -> [Ordered] {
        guard age>=0, let program=impactProgram(id) else { return [] }
        var nodes=program.nodes
        for curve in program.curves {
            let index=curve.node
            if curve.property=="float" {
                let attribute=curve.attribute,value=curve.x.evaluate(age)
                if attribute.hasPrefix("m_Color."),let c="rgba".firstIndex(of:attribute.last ?? " ") { nodes[index].color["rgba".distance(from:"rgba".startIndex,to:c)]=value }
                else if attribute=="m_IsActive" {nodes[index].active=value>=0.5}
                else if attribute=="m_Enabled" {nodes[index].enabled=value>=0.5}
            } else {
                let v=SIMD3(curve.x.evaluate(age),curve.y.evaluate(age),curve.z.evaluate(age))
                switch curve.property {
                case "position":nodes[index].position=v
                case "scale":nodes[index].scale=v
                case "rotation":nodes[index].rotation=SIMD4(v,curve.w.evaluate(age))
                default:nodes[index].rotation=D.euler(v * (.pi/180))
                }
            }
        }
        guard age<=program.duration else{return []}
        for i in nodes.indices {
            let n=nodes[i]
            nodes[i].matrix=(n.parent<0 ? program.parent : nodes[n.parent].matrix)*D.compose(n.position,n.rotation,n.scale)
            nodes[i].visible=n.active && (n.parent<0 || nodes[n.parent].visible)
        }
        for link in program.links where nodes[link.node].visible {
            guard let i=link.source else{continue}
            let color=nodes[i].color
            for target in link.targets {
                if let j=target {nodes[j].enabled=color.w>0;if color.w>0{nodes[j].color=color}}
            }
        }
        return nodes.enumerated().compactMap { i,n in
            guard n.visible,n.enabled,n.color.w>0,let sprite=program.sprites[i] else{return nil}
            return Ordered(draw:spriteDraw(sprite,node:n,viewport:viewport,blend:.additive),queue:3000,depth:n.matrix.columns.3.z,index:offset+i)
        }
    }

    // MARK: Visualizer

    static func resampleEQ(_ meters: [Double], scene: BSEffectJSON, count: Int) -> [Double] {
        EQResampler(scene: scene).resample(meters, count: count)
    }
    private static func compileVisualizer(_ visualizer: BSEffectJSON) -> [VisualizerNode] {
        D.objects(visualizer["nodes"]).map { source in
            let proto=Node(source,path:D.string(source["path"]),parent:D.integer(source["parent"],-1))
            let scaler=D.component(source,"VisualizerFrequencyScaler"),rotator=D.component(source,"VisualizerFrequencyRotator")
            let materialKey=(source["materials"] as? [String])?.first ?? "",material=D.object(D.object(visualizer["materials"])[materialKey]),shader=D.string(material["shader"])
            let queue=max(3000,D.integer(material["renderQueue"],3000))
            let kind:VisualizerKind
            if !D.component(source,"PlasmaVortexVfx").isEmpty {
                let mesh=D.object(D.object(visualizer["meshes"])[D.string(source["mesh"])]),positions=mesh["vertices"] as? [[Double]] ?? [],uv=mesh["uv"] as? [[Double]] ?? [],indices=mesh["indices"] as? [Int] ?? []
                let texBinding=D.object(D.object(material["textures"])["_NoiseTex"]),texture=D.object(D.object(visualizer["textures"])[D.string(texBinding["texture"])])
                var locals:[SIMD3<Double>]=[],uvs:[SIMD2<Float>]=[]
                for index in indices where index<positions.count && index<uv.count {locals.append(D.vector(positions[index]));uvs.append(SIMD2(Float(uv[index][0]),Float(uv[index][1])))}
                kind = .plasma(Plasma(locals:locals,uvs:uvs,texture:D.texture(texture),strength:D.number(D.object(material["floats"])["_Strength"],2.41)))
            } else if !D.component(source,"StraightEqualizer").isEmpty {
                let settings=D.component(source,"StraightEqualizer")
                let sprite=D.object(D.object(visualizer["sprites"])[D.string(source["equalizerSprite"])])
                let rect=D.array(sprite["rect"]),border=D.array(sprite["border"])
                let binding=D.object(D.object(material["textures"])["_MainTex"]),texture=D.object(D.object(visualizer["textures"])[D.string(binding["texture"])])
                kind = .equalizer(Equalizer(valid:rect.count>=2 && border.count>=4 && rect[0]>0 && rect[1]>0,rect:rect,border:border,
                    widthPerBar:D.number(settings["widthPerBar"],0.3),minHeightRatio:D.number(settings["minHeightRatio"],1),maxHeight:D.number(settings["maxHeight"],6),
                    exponent:max(0,D.number(settings["test"]))+1,barSpacing:D.number(settings["barSpacing"],0.15),texture:D.texture(texture)))
            } else {
                let sprite=D.object(D.object(visualizer["sprites"])[D.string(source["sprite"])])
                let gradientRect:[Double]?=shader=="Flamingo/GradientUnlit" ? D.array(sprite["sourceUVRect"]):nil
                let mode:PortraitRhythmMetalBlend=shader.contains("Additive") ? .additive : (shader=="Flamingo/GradientUnlit" || shader=="Sprites/Default" ? .premultiplied:.alpha)
                kind = .sprite(Self.sprite(sprite,node:source),gradientRect:gradientRect,blend:mode,isSpeaker:D.integer(source["id"])==D.integer(visualizer["speakerNode"]))
            }
            return VisualizerNode(proto:proto,
                scaler:scaler.isEmpty ? nil:(D.number(scaler["minScale"],0.9),D.number(scaler["maxScale"],1.2)),
                rotator:rotator.isEmpty ? nil:(D.number(rotator["baseRotationSpeed"],15),D.number(rotator["visualiserExtraAngle"],30)),
                excluded:D.integer(source["id"])==534,queue:queue,kind:kind)
        }
    }
    private func visualizerDraws(time:Double,color:SIMD4<Double>,eq:[Double],intensity:Int,viewport:CGSize)->[Ordered] {
        let animationTime=max(0,time)
        let samples=self.eq.resample(eq,count:32),value=self.eq.resample(eq,count:8).first ?? 0
        let speaker=SIMD4((color.x*255*0.12).rounded()/255,(color.y*255*0.12).rounded()/255,(color.z*255*0.12).rounded()/255,1),blend=stageBlend(time)
        // TuneTown has no authored SongDarkColor. OriginalVisualizer's native
        // adapter fallback is black; the speaker has its separate album palette.
        let colorA=D.mix(color,.one,blend),colorB=D.mix(SIMD4(0,0,0,1),.one,blend)
        var nodes=visualizerNodes.map(\.proto),result:[Ordered]=[]
        for i in nodes.indices {
            if nodes[i].parent<0 {nodes[i].matrix=matrix_identity_double4x4;continue}
            let compiled=visualizerNodes[i]
            var n=nodes[i]
            if let scaler=compiled.scaler {let low=scaler.low,high=scaler.high,s=D.clamp(low+(high-low)*value,low,high);n.scale.x*=s;n.scale.y*=s}
            if let rotator=compiled.rotator {let angle=(animationTime*rotator.speed).truncatingRemainder(dividingBy:360)+rotator.extra*value;n.rotation=SIMD4(0,0,sin(angle * .pi/360),cos(angle * .pi/360))}
            n.matrix=nodes[n.parent].matrix*D.compose(n.position,n.rotation,n.scale);n.visible=nodes[n.parent].visible&&n.active;nodes[i]=n
            guard n.visible,n.enabled,!compiled.excluded else{continue} // TuneTown charts are not Deluxe charts.
            let queue=compiled.queue,depth=n.matrix.columns.3.z
            switch compiled.kind {
            case .plasma(let plasma):
                guard intensity>=3 else{continue}
                let alpha=1-D.clamp((time-plasmaStart)/plasmaFadeSeconds)
                var vertices:[PortraitRhythmMetalVertex]=[];vertices.reserveCapacity(plasma.locals.count)
                for (local,uv) in zip(plasma.locals,plasma.uvs) {vertices.append(PortraitRhythmMetalVertex(position:backgroundClip(D.point(n.matrix,local),viewport),uv:uv,color:SIMD4(Float(color.x),Float(color.y),Float(color.z),Float(alpha))))}
                let draw=PortraitRhythmMetalDraw(vertices:vertices,texture:plasma.texture,shader:.plasma,blend:.addOne,depthTest:true,material:SIMD4(Float(animationTime),Float(plasma.strength),Float(alpha),0),cullBack:true,frontFace:.counterClockwise)
                result.append(Ordered(draw:draw,queue:queue,depth:depth,index:i))
            case .equalizer(let settings):
                let vertices=equalizerVertices(settings,samples:samples,colorA:colorA,colorB:colorB,matrix:n.matrix,viewport:viewport)
                result.append(Ordered(draw:PortraitRhythmMetalDraw(vertices:vertices,texture:settings.texture,depthTest:true,cullBack:true,frontFace:.counterClockwise),queue:queue,depth:depth,index:i))
            case .sprite(let sprite, let gradientRect, let mode, let isSpeaker):
                if isSpeaker {n.color=speaker}
                var colors:[SIMD4<Double>]?=nil
                if let rect=gradientRect {let v0=rect.count>3 ? rect[1]:0,v1=v0+(rect.count>3 ? rect[3]:1);colors=[v0,v0,v1,v1].map{D.mix(colorA,colorB,$0)*n.color}}
                if let sprite {result.append(Ordered(draw:spriteDraw(sprite,node:n,viewport:viewport,blend:mode,colors:colors),queue:queue,depth:depth,index:i))}
            }
        }
        return result
    }
    private func equalizerVertices(_ settings:Equalizer,samples:[Double],colorA:SIMD4<Double>,colorB:SIMD4<Double>,matrix:simd_double4x4,viewport:CGSize)->[PortraitRhythmMetalVertex] {
        guard settings.valid else{return []}
        let rect=settings.rect,border=settings.border
        let width=settings.widthPerBar,base=width*settings.minHeightRatio,naturalHeight=width*rect[1]/rect[0],bottom=border[1]/rect[1]*naturalHeight,top=border[3]/rect[1]*naturalHeight
        let count=eqBarCount,fadeStart=eqBarFadeStart
        var vertices:[PortraitRhythmMetalVertex]=[];vertices.reserveCapacity(max(0,count)*18)
        for i in 0..<count {
            let sample=samples.isEmpty ? 0:samples[i%samples.count],height=base+(settings.maxHeight-base)*pow(sample,settings.exponent),x=Double(i)*(width+settings.barSpacing)
            var bh=bottom,th=top
            if height<bottom+top,border[1]>0,border[3]>0 {bh=height*border[1]/border[3];th=height*border[3]/border[1]}
            let ys=[-height/2,-height/2+bh,height/2-th,height/2],vs=[0,border[1]/rect[1],1-border[3]/rect[1],1]
            let p=Double(i)/Double(max(1,count-1));var color=D.mix(colorA,colorB,p);color.w=1-D.clamp((p-fadeStart)/(1-fadeStart))
            for slice in 0..<3 {for index in [0,1,2,0,2,3] {
                let u=index>=2 ? 1.0:0, upper=index==1||index==2, y=ys[slice+(upper ? 1:0)],v=vs[slice+(upper ? 1:0)]
                vertices.append(PortraitRhythmMetalVertex(position:backgroundClip(D.point(matrix,SIMD3(x+u*width,y,0)),viewport),uv:SIMD2(Float(u),Float(v)),color:SIMD4<Float>(color)))
            }}
        }
        return vertices
    }
}
