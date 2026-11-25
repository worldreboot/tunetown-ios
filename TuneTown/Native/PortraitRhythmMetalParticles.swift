import Foundation
import simd

/// The active tap/hold prefab emitters, sampled natively from their serialized
/// ParticleSystem modules. These six systems use line shapes, distance emission,
/// inherited velocity, lifetime size/color, 3D rotation and 2x2 UV sheets. No
/// generic replacement burst is emitted when the source emitter is disabled.
/// Source device auto-seeds/Unity's hidden random-stream scheduling are unknown;
/// this adapter uses stable xorshift128 streams so pause/replay are reproducible.
final class PortraitRhythmMetalParticles {
    private typealias D = BSEffectData
    private let manifest:BSEffectJSON
    private let rules:BSEffectJSON
    private struct Group {var systems:[String],minimum:Int,colorSource:Int,widthScale:Double,meshSize:SIMD3<Double>,heightScale:Double?}
    private var groups:[String:Group]=[:]
    private var instances:[Int:[Emitter]]=[:]
    /// Per-system data read once from the manifest (see Program).
    private struct ChainNode {var position:SIMD3<Double>,isPerfectLineRoot:Bool,particle:String,rotation:SIMD4<Double>,scale:SIMD3<Double>}
    private struct SystemInfo {var program:Program,chain:[ChainNode],lastScale:SIMD3<Double>,materialKey:String,multiplier:SIMD4<Double>}
    private struct MaterialInfo {var renderQueue:Int,texture:String}
    private var systemInfo:[String:SystemInfo]=[:]
    private var materialInfo:[String:MaterialInfo]=[:]
    private let fadeTime:Double
    init(assetRoot:URL)throws{
        manifest=try D.load(assetRoot,"assets/visuals/particles/manifest.json");rules=try D.load(assetRoot,"assets/visuals/rules.json")
        fadeTime=D.number(D.object(rules["hitFeedback"])["fadeOutTime"],0.3)
        for name in ["tap","hold"]{
            let prefab=D.object(D.object(manifest["prefabs"])[name]);var components:[String:BSEffectJSON]=[:]
            func walk(_ node:BSEffectJSON){for c in D.objects(node["components"]){components[D.string(c["key"])]=c};for child in D.objects(node["children"]){walk(child)}}
            walk(prefab)
            guard let controller=D.objects(prefab["components"]).first(where:{D.string($0["class"]).hasSuffix("InteractionVisual3DBendy")}) else{throw PortraitRhythmMetalError.asset("Missing \(name) particle controller")}
            let data=D.object(controller["data"])
            func reference(_ value:Any?)->BSEffectJSON{D.object(components["scene:"+String(D.integer(D.object(value)["m_PathID"]))]?["data"])}
            let vfx=reference(data["visualIntensityVFX"]),definition=reference(vfx["vfxDefinition"])
            let systems=D.objects(vfx["particleSystems"]).map{"scene:"+String(D.integer($0["m_PathID"]))}
            let ptr=data["standardTapMesh"] ?? data["standardHoldMesh"] ?? data["interactionBodyMesh"]
            let meshComponent=components["scene:"+String(D.integer(D.object(ptr)["m_PathID"]))] ?? [:]
            groups[name]=Group(systems:systems,minimum:D.integer(definition["IntensityLevelForPlay"],3),colorSource:D.integer(vfx["defaultColorSource"]),widthScale:D.number(D.object(meshComponent["data"])["widthScale"],0.9),meshSize:D.vector(D.object(meshComponent["mesh"])["size"],.one),heightScale:(data["vfxHeightScale"] as? NSNumber)?.doubleValue)
            // Fail on an unsupported newly active module instead of quietly
            // substituting a simplified visual after an asset refresh.
            for key in systems{
                let system=D.object(D.object(manifest["systems"])[key]),s=D.object(system["data"])
                let supported:Set<String>=["InitialModule","ShapeModule","EmissionModule","SizeModule","ColorModule","RotationModule","UVModule","InheritVelocityModule"]
                for (name,value) in s where name.hasSuffix("Module") && D.flag(D.object(value)["enabled"]){if !supported.contains(name){throw PortraitRhythmMetalError.asset("Unsupported active particle module: \(key) / \(name)")}}
                guard D.integer(D.object(s["ShapeModule"])["type"])==12 else{throw PortraitRhythmMetalError.asset("Unsupported tap/hold particle shape in \(key)")}
                guard D.objects(D.object(s["EmissionModule"])["m_Bursts"]).isEmpty else{throw PortraitRhythmMetalError.asset("Unexpected tap/hold burst emission in \(key)")}
                if systemInfo[key]==nil{systemInfo[key]=info(system)}
            }
        }
    }
    private func info(_ system:BSEffectJSON)->SystemInfo{
        let chain=D.objects(system["transformChain"])
        let nodes=chain.dropFirst().map{ChainNode(position:D.vector($0["position"]),isPerfectLineRoot:D.string($0["name"])=="PerfectLineEffectsRoot",particle:D.string($0["particle"]),rotation:D.color($0["rotation"],SIMD4(0,0,0,1)),scale:D.vector($0["scale"],.one))}
        let materialKey=(system["materials"] as? [String])?.first ?? "",material=D.object(D.object(manifest["materials"])[materialKey])
        let multiplier=D.color(D.object(material["colors"])["_TintColor"])*D.number(D.object(material["floats"])["_AdditiveScale"],1)
        return SystemInfo(program:Program(system:system),chain:nodes,lastScale:D.vector(chain.last?["scale"],.one),materialKey:materialKey,multiplier:multiplier)
    }
    private func material(_ key:String)->MaterialInfo{
        if let cached=materialInfo[key]{return cached}
        let material=D.object(D.object(manifest["materials"])[key]),binding=D.object(D.object(material["textures"])["_MainTex"]),texture=D.object(D.object(manifest["textures"])[D.string(binding["texture"])])
        let info=MaterialInfo(renderQueue:D.integer(material["renderQueue"],3000),texture:D.texture(texture))
        materialInfo[key]=info
        return info
    }
    func reset(){instances.removeAll()}
    func draws(configuration:PortraitRhythmConfiguration,frame:PortraitRhythmFrame,projection:PortraitRhythmTrackProjection,intensity:Int)->[PortraitRhythmMetalDraw]{
        let states=Dictionary(uniqueKeysWithValues:frame.notes.map{($0.id,$0)})
        var alive=Set<Int>(),batches:[String:[PortraitRhythmMetalVertex]]=[:]
        for note in configuration.chart.notes {
            guard let group=groups[note.kind] else{continue}
            let state=states[note.id],isResolved=state?.state=="hit" || state?.state=="holding"
            let hitTime=state?.hitTime ?? state?.completedAt ?? note.time
            let progress:Double
            if isResolved {let snap=["perfect","great"].contains(state?.result ?? "");progress=snap ? projection.perfectProgress:projection.progress(songTime:hitTime,noteTime:note.time)}
            else{progress=projection.progress(songTime:frame.time,noteTime:note.time)}
            guard state?.state != "missed",state?.result != "miss",progress>=0,progress<=1.35,frame.time<(state?.completedAt ?? .infinity)+fadeTime,!(isResolved && frame.time<hitTime) else{continue}
            alive.insert(note.id)
            let point=projection.point(progress:progress,lane:Double(note.lane)),sample=projection.sample(progress)
            let root=simd_double4x4(columns:(SIMD4(1,0,0,0),SIMD4(0,sample.ny,sample.nz,0),SIMD4(0,-sample.dy,-sample.dz,0),SIMD4(Double(point.x),Double(point.y),Double(point.z),1)))
            let scale=projection.laneWidth*group.widthScale/max(0.000001,group.meshSize.z),height=group.heightScale.map{scale*group.meshSize.y*$0}
            if instances[note.id]==nil {
                instances[note.id]=group.systems.enumerated().map{index,key in
                    let program=systemInfo[key]?.program ?? Program(system:D.object(D.object(manifest["systems"])[key]))
                    return Emitter(program:program,seed:UInt32(truncatingIfNeeded:configuration.generation)&*2654435761 ^ UInt32(truncatingIfNeeded:(note.id+1)*1013+index*7919),start:frame.time)
                }
            }
            // Hold's source enum3 is authored SongVfx. TuneTown has only album
            // base, so preserve source fallback white; tap enum1 uses album tint.
            let tint=group.colorSource==1 ? D.hex(configuration.chart.color):SIMD4<Double>.one
            for (index,emitter) in (instances[note.id] ?? []).enumerated() {
                var matrix=root
                let key=group.systems[index],info=systemInfo[key] ?? self.info(emitter.system)
                if systemInfo[key]==nil{systemInfo[key]=info}
                for transform in info.chain{var position=transform.position;if transform.isPerfectLineRoot,let height{position.y=height};let factor=group.systems.contains(transform.particle) ? scale:1;matrix=matrix*D.compose(position,transform.rotation,transform.scale*factor)}
                let localScale=info.lastScale*scale
                emitter.advance(time:frame.time,matrix:matrix,localScale:localScale,emitting:intensity>=group.minimum,color:tint)
                let materialKey=info.materialKey,multiplier=info.multiplier
                for particle in emitter.sample(time:frame.time,matrix:matrix,localScale:localScale){
                    guard particle.color.w>0.0001 else{continue}
                    let positions=Self.quad(particle,matrix:matrix),uvs=[SIMD2(particle.uv.x,particle.uv.y),SIMD2(particle.uv.z,particle.uv.y),SIMD2(particle.uv.x,particle.uv.w),SIMD2(particle.uv.x,particle.uv.w),SIMD2(particle.uv.z,particle.uv.y),SIMD2(particle.uv.z,particle.uv.w)]
                    for i in positions.indices{
                        let world=SIMD3<Float>(positions[i]);var color=particle.color*multiplier;color.w=D.clamp(color.w*Double(projection.fade(world:world)))
                        batches[materialKey,default:[]].append(PortraitRhythmMetalVertex(position:projection.clip(world:world),uv:SIMD2<Float>(uvs[i]),color:SIMD4<Float>(color)))
                    }
                }
            }
        }
        instances=instances.filter{alive.contains($0.key)}
        return batches.keys.sorted{material($0).renderQueue<material($1).renderQueue}.map{key in
            PortraitRhythmMetalDraw(vertices:batches[key] ?? [],texture:material(key).texture,blend:.additive,rgbOnly:true)
        }
    }
    struct ParticleSample {var position:SIMD3<Double>,size:SIMD3<Double>,rotation:SIMD3<Double>,color:SIMD4<Double>,uv:SIMD4<Double>,alignment:Int,pivot:SIMD3<Double>}
    static func quad(_ p:ParticleSample,matrix:simd_double4x4)->[SIMD3<Double>]{
        func normal(_ v:SIMD3<Double>)->SIMD3<Double>{let n=simd_length(v);return n>0 ? v/n:v}
        var right=SIMD3<Double>(1,0,0),up=SIMD3<Double>(0,1,0),forward=SIMD3<Double>(0,0,-1)
        if p.alignment==2{right=normal(D.point(matrix,SIMD3(1,0,0),w:0));up=normal(D.point(matrix,SIMD3(0,1,0),w:0));forward=normal(D.point(matrix,SIMD3(0,0,1),w:0))}
        else if p.alignment==3{forward=normal(SIMD3(0,0,-10)-p.position);right=simd_cross(forward,SIMD3(0,1,0));if simd_length(right)<1e-8{right=simd_cross(forward,SIMD3(1,0,0))};right=normal(right);up=normal(simd_cross(right,forward))}
        let rotation=D.compose(.zero,D.euler(p.rotation),.one)
        func axis(_ i:Int)->SIMD3<Double>{right*rotation[i].x+up*rotation[i].y+forward*rotation[i].z}
        let r=axis(0),v=axis(1),f=axis(2),center=p.position-r*p.pivot.x*p.size.x-v*p.pivot.y*p.size.y-f*p.pivot.z*p.size.z
        return [SIMD2<Double>(-0.5,-0.5),SIMD2(0.5,-0.5),SIMD2(-0.5,0.5),SIMD2(-0.5,0.5),SIMD2(0.5,-0.5),SIMD2(0.5,0.5)].map{center+r*$0.x*p.size.x+v*$0.y*p.size.y}
    }

    struct Random {
        private var state:SIMD4<UInt32>
        init(seed:UInt32){let b=seed&*0x6c078965&+1,c=b&*0x6c078965&+1,d=c&*0x6c078965&+1;state=SIMD4(seed,b,c,d)}
        mutating func value()->Double{let t=state.x^(state.x<<11),n=t^(t>>8)^state.w^(state.w>>19);state=SIMD4(state.y,state.z,state.w,n);return Double(Float(n&0x7fffff)*Float(1.0/8388607.0))}
    }
    /// One particle system's serialized modules, read once. Shared by every
    /// Emitter instance of that system (one per note for tap/hold effects).
    final class Program {
        let system:BSEffectJSON
        let data:BSEffectJSON
        let simulationSpeed:Double,lengthInSec:Double,looping:Bool,scalingMode:Int,moveWithTransform:Bool
        let startDelay:BSMinMax
        // InitialModule
        let startLifetime:BSMinMax,maxNumParticles:Int,startSize:BSMinMax,size3D:Bool,startSizeY:BSMinMax,startSizeZ:BSMinMax,startSpeed:BSMinMax
        let rotation3D:Bool,startRotationX:BSMinMax,startRotationY:BSMinMax,startRotation:BSMinMax,randomizeRotationDirection:Double,gravityModifier:BSMinMax
        // ShapeModule
        let shapeEnabled:Bool,shapeRadius:Double,shapeRotation:simd_double4x4,shapeScale:SIMD3<Double>,shapePosition:SIMD3<Double>
        // InheritVelocityModule
        let inheritEnabled:Bool,inheritMode:Int,inheritCurve:BSMinMax
        // EmissionModule
        struct Burst {let repeatInterval:Double,cycleCount:Int,time:Double,probability:Double,countCurve:BSMinMax}
        let emissionEnabled:Bool,rateOverTime:BSMinMax,rateOverDistance:BSMinMax,variableRate:Bool,bursts:[Burst]
        // ClampVelocityModule
        let clampEnabled:Bool,clamp:ClampModule,maximumParticleTimestep:Double
        // SizeModule / RotationModule / ColorModule
        let sizeEnabled:Bool,sizeSeparateAxes:Bool,sizeCurves:[BSMinMax]
        let rotationEnabled:Bool,rotationSeparateAxes:Bool,rotationCurves:[BSMinMax]
        let colorEnabled:Bool,colorGradient:BSGradient
        // UVModule
        let uvEnabled:Bool,uvStartFrame:BSMinMax,uvTilesYNumber:Double,uvFlipU:Double,uvFlipV:Double,uvTilesX:Int,uvTilesY:Int,uvSingleRow:Bool,uvTimeMode:Int
        let uvSpeedMin:Double,uvSpeedMax:Double,uvFPS:Double,uvFrameOverTime:BSMinMax,uvCycles:Double,uvRowMode:Int,uvRowIndex:Int
        // Renderer
        let alignment:Int,pivot:SIMD3<Double>

        init(system:BSEffectJSON){
            self.system=system;let data=D.object(system["data"]);self.data=data
            simulationSpeed=D.number(data["simulationSpeed"],1);lengthInSec=D.number(data["lengthInSec"],1);looping=D.flag(data["looping"])
            scalingMode=D.integer(data["scalingMode"]);moveWithTransform=D.integer(data["moveWithTransform"])==1;startDelay=BSMinMax(data["startDelay"])
            let initial=D.object(data["InitialModule"])
            startLifetime=BSMinMax(initial["startLifetime"]);maxNumParticles=D.integer(initial["maxNumParticles"],1000)
            startSize=BSMinMax(initial["startSize"]);size3D=D.flag(initial["size3D"]);startSizeY=BSMinMax(initial["startSizeY"]);startSizeZ=BSMinMax(initial["startSizeZ"]);startSpeed=BSMinMax(initial["startSpeed"])
            rotation3D=D.flag(initial["rotation3D"]);startRotationX=BSMinMax(initial["startRotationX"]);startRotationY=BSMinMax(initial["startRotationY"]);startRotation=BSMinMax(initial["startRotation"])
            randomizeRotationDirection=D.number(initial["randomizeRotationDirection"]);gravityModifier=BSMinMax(initial["gravityModifier"])
            let shape=D.object(data["ShapeModule"])
            shapeEnabled=D.flag(shape["enabled"]);shapeRadius=D.number(D.object(shape["radius"])["value"],1)
            shapeRotation=D.compose(.zero,D.euler(D.vector(shape["m_Rotation"])*(.pi/180)),.one);shapeScale=D.vector(shape["m_Scale"],.one);shapePosition=D.vector(shape["m_Position"])
            let inherit=D.object(data["InheritVelocityModule"])
            inheritEnabled=D.flag(inherit["enabled"]);inheritMode=D.integer(inherit["m_Mode"]);inheritCurve=BSMinMax(inherit["m_Curve"])
            let emission=D.object(data["EmissionModule"])
            emissionEnabled=D.flag(emission["enabled"]);rateOverTime=BSMinMax(emission["rateOverTime"]);rateOverDistance=BSMinMax(emission["rateOverDistance"])
            variableRate=["rateOverTime","rateOverDistance"].contains{[1,2].contains(D.integer(D.object(emission[$0])["minMaxState"]))}
            bursts=D.objects(emission["m_Bursts"]).map{Burst(repeatInterval:D.number($0["repeatInterval"]),cycleCount:D.integer($0["cycleCount"]),time:D.number($0["time"]),probability:D.number($0["probability"],1),countCurve:BSMinMax($0["countCurve"]))}
            let clampModule=D.object(data["ClampVelocityModule"])
            clampEnabled=D.flag(clampModule["enabled"]);clamp=ClampModule(clampModule);maximumParticleTimestep=D.number(system["maximumParticleTimestep"],0.10000000149011612)
            let sizing=D.object(data["SizeModule"])
            sizeEnabled=D.flag(sizing["enabled"]);sizeSeparateAxes=D.flag(sizing["separateAxes"]);sizeCurves=["curve","y","z"].map{BSMinMax(sizing[$0])}
            let angular=D.object(data["RotationModule"])
            rotationEnabled=D.flag(angular["enabled"]);rotationSeparateAxes=D.flag(angular["separateAxes"]);rotationCurves=["x","y","curve"].map{BSMinMax(angular[$0])}
            let colors=D.object(data["ColorModule"])
            colorEnabled=D.flag(colors["enabled"]);colorGradient=BSGradient(colors["gradient"])
            let uv=D.object(data["UVModule"])
            uvEnabled=D.flag(uv["enabled"]);uvStartFrame=BSMinMax(uv["startFrame"]);uvTilesYNumber=D.number(uv["tilesY"],1);uvFlipU=D.number(uv["flipU"]);uvFlipV=D.number(uv["flipV"])
            uvTilesX=max(1,D.integer(uv["tilesX"],1));uvTilesY=max(1,D.integer(uv["tilesY"],1));uvSingleRow=D.integer(uv["animationType"])==1;uvTimeMode=D.integer(uv["timeMode"])
            let range=D.object(uv["speedRange"]);uvSpeedMin=D.number(range["x"]);uvSpeedMax=D.number(range["y"],1);uvFPS=D.number(uv["fps"],30)
            uvFrameOverTime=BSMinMax(uv["frameOverTime"]);uvCycles=D.number(uv["cycles"],1);uvRowMode=D.integer(uv["rowMode"]);uvRowIndex=D.integer(uv["rowIndex"])
            let renderer=D.object(system["renderer"])
            alignment=D.integer(renderer["m_RenderAlignment"]);pivot=D.vector(renderer["m_Pivot"])
        }
    }

    /// Compiled ClampVelocityModule (limits and drag curves).
    struct ClampModule {
        let dampen:Double,separateAxis:Bool,axes:[BSMinMax],magnitude:BSMinMax,drag:BSMinMax,dragBySize:Bool,dragByVelocity:Bool
        init(_ module:BSEffectJSON){
            dampen=D.clamp(D.number(module["dampen"],1));separateAxis=D.flag(module["separateAxis"]);axes=["x","y","z"].map{BSMinMax(module[$0])}
            magnitude=BSMinMax(module["magnitude"]);drag=BSMinMax(module["drag"])
            dragBySize=D.flag(module["multiplyDragByParticleSize"]);dragByVelocity=D.flag(module["multiplyDragByParticleVelocity"])
        }
    }

    final class Emitter {
        let program:Program
        var system:BSEffectJSON{program.system}
        var data:BSEffectJSON{program.data}
        private var random:Random
        private let start:Double,delay:Double,rateRandom:Double,distanceRandom:Double
        private var last:Double,fraction=0.0,previous:simd_double4x4?,velocity=SIMD3<Double>.zero,first=true
        private var rotationMatrix:simd_double4x4?,previousRotation:simd_double4x4?
        private var physicsFrames:[(from:Double,to:Double)]=[]
        private final class Physics {
            var frame:Int,time:Double,position:SIMD3<Double>,velocity:SIMD3<Double>
            init(frame:Int,time:Double,position:SIMD3<Double>,velocity:SIMD3<Double>){self.frame=frame;self.time=time;self.position=position;self.velocity=velocity}
        }
        private struct Particle {
            var birth:Double,life:Double,position:SIMD3<Double>,velocity:SIMD3<Double>,size:SIMD3<Double>,rotation:SIMD3<Double>,color:SIMD4<Double>,world:Bool,worldScale:SIMD3<Double>,randoms:[Double],inheritRandom:Double,startFrame:Double,row:Int,flipU:Bool,flipV:Bool,gravity:Double,physics:Physics
        }
        private var live:[Particle]=[]
        convenience init(system:BSEffectJSON,seed:UInt32,start:Double){self.init(program:Program(system:system),seed:seed,start:start)}
        init(program:Program,seed:UInt32,start:Double){self.program=program;self.start=start;last=start;var rng=Random(seed:seed);delay=program.startDelay.value(0,rng.value());rateRandom=rng.value();distanceRandom=rng.value();random=rng}
        private func phase(_ time:Double)->Double{let elapsed=(time-start)*program.simulationSpeed-delay,duration=max(1e-6,program.lengthInSec);return program.looping ? ((elapsed.truncatingRemainder(dividingBy:duration)+duration).truncatingRemainder(dividingBy:duration))/duration:D.clamp(elapsed/duration)}
        private func effective(_ matrix:simd_double4x4,_ localScale:SIMD3<Double>,rotation:simd_double4x4?=nil)->simd_double4x4{
            let mode=program.scalingMode
            guard mode==1||mode==2 else{return matrix}
            let basis=mode==2 ? (rotation ?? matrix):matrix
            var result=matrix;let scales=D.scales(basis),own=mode==2 ? SIMD3<Double>.one:localScale
            for axis in 0..<3{for row in 0..<3{result[axis][row]=(scales[axis]>0 ? basis[axis][row]/scales[axis]:(axis==row ? 1:0))*own[axis]}}
            return result
        }
        private func spawn(_ time:Double,matrix:simd_double4x4,localScale:SIMD3<Double>,color:SIMD4<Double>,rotationHint:simd_double4x4?=nil){
            let p=program,phase=phase(time),world=p.moveWithTransform
            // Preserve source RNG order even though the six active shapes are lines.
            var position=SIMD3<Double>.zero,direction=SIMD3<Double>(0,0,1)
            if p.shapeEnabled{
                _=random.value();_=random.value()
                position=SIMD3((random.value()*2-1)*p.shapeRadius,0,0)
                position=D.point(p.shapeRotation,position*p.shapeScale,w:0)+p.shapePosition;direction=D.point(p.shapeRotation,direction,w:0)
            }
            let emissionMatrix=effective(matrix,localScale,rotation:rotationHint),shapeOnly=p.scalingMode==2
            let shapeWorld=D.point(shapeOnly ? matrix:emissionMatrix,position)
            if shapeOnly{let offset=shapeWorld-D.point(emissionMatrix,.zero);position=SIMD3((offset*D.point(emissionMatrix,SIMD3(1,0,0),w:0)).sum(),(offset*D.point(emissionMatrix,SIMD3(0,1,0),w:0)).sum(),(offset*D.point(emissionMatrix,SIMD3(0,0,1),w:0)).sum())}
            let life=max(0,p.startLifetime.value(phase,random.value()))
            guard life>0 else{return}
            live.removeAll{(time-$0.birth)*p.simulationSpeed>=$0.life}
            guard live.count<p.maxNumParticles else{return}
            let sx=p.startSize.value(phase,random.value())
            let size=p.size3D ? SIMD3(sx,p.startSizeY.value(phase,random.value()),p.startSizeZ.value(phase,random.value())):SIMD3(repeating:sx)
            var particleVelocity=direction*p.startSpeed.value(phase,random.value())
            var rotation:SIMD3<Double>
            if p.rotation3D{rotation=SIMD3(p.startRotationX.value(phase,random.value()),p.startRotationY.value(phase,random.value()),p.startRotation.value(phase,random.value()))}else{rotation=SIMD3(0,0,p.startRotation.value(phase,random.value()))}
            if random.value()<p.randomizeRotationDirection{rotation *= -1}
            let inheritRandom=random.value()
            if world{particleVelocity=D.point(emissionMatrix,particleVelocity,w:0);if p.inheritEnabled,p.inheritMode==0{particleVelocity+=velocity*p.inheritCurve.value(0,inheritRandom)}}
            let startFrame=p.uvStartFrame.value(phase,random.value()),randoms=(0..<9).map{_ in random.value()},row=Int(floor(random.value()*p.uvTilesYNumber)),flipU=random.value()<p.uvFlipU,flipV=random.value()<p.uvFlipV,gravity=p.gravityModifier.value(phase,random.value())
            let birthPosition=world ? shapeWorld:position
            live.append(Particle(birth:time,life:life,position:birthPosition,velocity:particleVelocity,size:size,rotation:rotation,color:color,world:world,worldScale:D.scales(emissionMatrix),randoms:randoms,inheritRandom:inheritRandom,startFrame:startFrame,row:row,flipU:flipU,flipV:flipV,gravity:gravity,physics:Physics(frame:physicsFrames.count,time:time,position:birthPosition,velocity:particleVelocity)))
        }
        func advance(time:Double,matrix:simd_double4x4,localScale:SIMD3<Double>,emitting:Bool,color:SIMD4<Double>,rotation:simd_double4x4?=nil){
            let p=program
            rotationMatrix=rotation
            let dt=max(0,time-last),old=previous ?? matrix,speed=p.simulationSpeed
            velocity=dt>0 ? (D.point(matrix,.zero)-D.point(old,.zero))/dt:.zero
            let activeStart=start+delay/speed,activeEnd=p.looping ? Double.infinity:activeStart+p.lengthInSec/speed
            if emitting,p.emissionEnabled,time>=activeStart{
                let a=max(last,activeStart),b=min(time,activeEnd),span=max(0,b-a)
                let steps=p.variableRate ? min(4096,max(1,Int(ceil(span*speed*60)))):1
                var births:[(time:Double,count:Int,burst:Int?)]=[]
                for step in 0..<steps where span>0{
                    let t0=a+span*Double(step)/Double(steps),t1=a+span*Double(step+1)/Double(steps),middle=(t0+t1)/2
                    let rate=max(0,p.rateOverTime.value(phase(middle),rateRandom)),distance=max(0,p.rateOverDistance.value(phase(middle),distanceRandom))
                    let amount=(rate+distance*simd_length(velocity))*(t1-t0)*speed,before=fraction,total=before+amount,count=max(0,Int(floor(total+1e-10)))
                    if count>0{for j in 1...min(count,20000){let when=t0+(t1-t0)*D.clamp((Double(j)-before)/(amount==0 ? 1:amount));births.append((when,1,nil))}}
                    fraction=max(0,total-Double(count))
                }
                let duration=max(1e-6,p.lengthInSec),elapsed0=(last-start)*speed-delay,elapsed1=(time-start)*speed-delay
                let cycle0=p.looping ? max(0,Int(floor(elapsed0/duration))):0,cycle1=p.looping ? max(0,Int(floor(elapsed1/duration))):0
                if cycle1>=cycle0 {for cycle in cycle0...min(cycle1,cycle0+4096){for (index,burst) in p.bursts.enumerated(){
                    let interval=max(0.01,burst.repeatInterval),cycles=burst.cycleCount,repeats=cycles==0 ? Int(ceil(duration/interval)):max(1,cycles)
                    for j in 0..<min(repeats,10000){let age=Double(cycle)*duration+burst.time+Double(j)*interval,when=activeStart+age/speed
                        if age>Double(cycle)*duration+duration{break}
                        if when>time+1e-10||when<last-1e-10||(!first&&when<=last+1e-10)||when>activeEnd{continue}
                        if births.count<20000{births.append((when,0,index))}
                    }
                }}}
                births.sort{$0.time<$1.time}
                for birth in births{
                    var count=birth.count
                    if let index=birth.burst{let burst=p.bursts[index];count=random.value()<=burst.probability ? max(0,Int(burst.countCurve.value(phase(birth.time),random.value()).rounded())):0}
                    let at=dt>0 ? D.clamp((birth.time-last)/dt):1,birthMatrix=old+(matrix-old)*at
                    let rotationHint:simd_double4x4?=rotation.flatMap{next in previousRotation.map{$0+(next-$0)*at} ?? next}
                    for _ in 0..<min(count,p.maxNumParticles){spawn(birth.time,matrix:birthMatrix,localScale:localScale,color:color,rotationHint:rotationHint)}
                }
            }
            if p.clampEnabled,dt>0{
                let count=max(1,Int(ceil(dt*speed/p.maximumParticleTimestep))),step=dt/Double(count)
                for i in 0..<count{physicsFrames.append((last+Double(i)*step,last+Double(i+1)*step))}
            }
            live.removeAll{(time-$0.birth)*speed>=$0.life};previous=matrix;previousRotation=rotation;last=time;first=false
        }
        private func motion(_ p:Particle,age:Double)->SIMD3<Double>{
            let program=self.program
            guard program.clampEnabled else{return p.position+p.velocity*age+SIMD3(0,-4.905*p.gravity*age*age,0)}
            let speed=program.simulationSpeed,target=p.birth+age/speed,cache=p.physics
            func integrate(position:SIMD3<Double>,velocity:SIMD3<Double>,from:Double,to:Double)->(SIMD3<Double>,SIMD3<Double>){
                let at=(from-p.birth)*speed,dt=(to-from)*speed,t=D.clamp(at/p.life)
                var size=p.size
                if program.sizeEnabled{for i in 0..<3{let axis=program.sizeSeparateAxes;size[i]*=max(0,program.sizeCurves[axis ? i:0].value(t,p.randoms[axis ? i:0]))}}
                var v=velocity;v.y=Double(Float(v.y-9.81*p.gravity*dt))
                let next=PortraitRhythmMetalParticles.clampVelocity(v,module:program.clamp,dt:dt,age:at,life:p.life,size:size,random:p.randoms[6])
                let pos=SIMD3(Double(Float(position.x+Double(Float(next.x*dt)))),Double(Float(position.y+Double(Float(next.y*dt)))),Double(Float(position.z+Double(Float(next.z*dt)))))
                return (pos,next)
            }
            while cache.frame<physicsFrames.count{
                let step=physicsFrames[cache.frame],from=max(cache.time,max(step.from,p.birth))
                if target<step.to-1e-10{return target>from ? integrate(position:cache.position,velocity:cache.velocity,from:from,to:target).0:cache.position}
                if step.to>from{let next=integrate(position:cache.position,velocity:cache.velocity,from:from,to:step.to);cache.position=next.0;cache.velocity=next.1;cache.time=step.to};cache.frame+=1
            }
            return cache.position
        }
        func sample(time:Double,matrix:simd_double4x4,localScale:SIMD3<Double>)->[ParticleSample]{
            let program=self.program,speed=program.simulationSpeed,simulation=effective(matrix,localScale,rotation:rotationMatrix)
            return live.compactMap{p in
                let age=(time-p.birth)*speed;guard age>=0,age<p.life else{return nil};let t=D.clamp(age/p.life)
                var size=p.size,rotation=p.rotation,position=motion(p,age:age)
                if program.sizeEnabled{for i in 0..<3{size[i]*=max(0,program.sizeCurves[program.sizeSeparateAxes ? i:0].value(t,p.randoms[program.sizeSeparateAxes ? i:0]))}}
                if program.rotationEnabled{for i in 0..<3 where i==2||program.rotationSeparateAxes{rotation[i]+=program.rotationCurves[i].integral(t,p.randoms[1+i])*p.life}}
                var color=p.color*(program.colorEnabled ? program.colorGradient.evaluate(t,p.randoms[4]):.one);color=simd_max(color,.zero);color.w=D.clamp(color.w)
                if p.world,program.inheritEnabled,program.inheritMode==1{position+=velocity*program.inheritCurve.integral(t,p.inheritRandom)*p.life}
                if !p.world{position=D.point(simulation,position)}
                let scaling=program.scalingMode,scale=scaling==2 ? SIMD3<Double>.one:(scaling==1 ? D.scales(simulation):(p.world ? p.worldScale:D.scales(matrix)))
                size=simd_max(.zero,size*scale)
                var uv=SIMD4<Double>(0,0,1,1)
                if program.uvEnabled{
                    let nx=program.uvTilesX,ny=program.uvTilesY,single=program.uvSingleRow,total=single ? nx:nx*ny
                    var phase=t
                    if program.uvTimeMode==1{let a=program.uvSpeedMin,b=program.uvSpeedMax;phase=D.clamp((simd_length(p.velocity)-a)/(b==a ? 1:b-a))}else if program.uvTimeMode==2{phase=age*program.uvFPS/Double(total)}
                    let frame=p.startFrame+program.uvFrameOverTime.value(phase,p.randoms[5])*program.uvCycles,wrapped=(frame.truncatingRemainder(dividingBy:1)+1).truncatingRemainder(dividingBy:1),index=Int(floor(wrapped*Double(total))),x=index%nx,y=single ? (program.uvRowMode==1 ? p.row:program.uvRowIndex):index/nx
                    uv=SIMD4(Double(x)/Double(nx),1-Double(y+1)/Double(ny),Double(x+1)/Double(nx),1-Double(y)/Double(ny))
                }
                if p.flipU{let u=uv.x;uv.x=uv.z;uv.z=u};if p.flipV{let v=uv.y;uv.y=uv.w;uv.w=v}
                return ParticleSample(position:position,size:size,rotation:rotation,color:color,uv:uv,alignment:program.alignment,pivot:program.pivot)
            }
        }
    }

    /// Velocity clamping precedes drag; limiter uses 1-(1-dampen)^(abs(dt)*30).
    /// Float rounding follows the configured scalar instructions at module boundaries.
    static func clampVelocity(_ velocity:SIMD3<Double>,module:BSEffectJSON,dt:Double,age:Double,life:Double,size:SIMD3<Double>,random:Double)->SIMD3<Double>{
        clampVelocity(velocity,module:ClampModule(module),dt:dt,age:age,life:life,size:size,random:random)
    }
    static func clampVelocity(_ velocity:SIMD3<Double>,module:ClampModule,dt:Double,age:Double,life:Double,size:SIMD3<Double>,random:Double)->SIMD3<Double>{
        func f(_ v:Double)->Double{Double(Float(v))}
        let t=D.clamp(age/life),dampen=module.dampen,damping=f(1-f(pow(f(1-dampen),f(abs(dt)*30))))
        var v=SIMD3(f(velocity.x),f(velocity.y),f(velocity.z))
        if dampen>0{
            if module.separateAxis{for i in 0..<3{let limit=abs(module.axes[i].value(t,random)),speed=abs(v[i]);if speed>limit{v[i]=f((v[i]<0 ? -1:1)*f(speed+f(damping*f(limit-speed))))}}}
            else{let limit=max(0,module.magnitude.value(t,random)),speed=simd_length(v);if speed>limit,speed>0{let next=f(speed+f(damping*f(limit-speed)));for i in 0..<3{v[i]=f(v[i]/speed*next)}}}
        }
        let drag=module.drag.value(t,random),speed=simd_length(v)
        if drag != 0,speed>1e-15{
            let radius=f(max(size.x,max(size.y,size.z))*0.5),area=module.dragBySize ? f(radius*f(radius*f(.pi))):1,speedFactor=module.dragByVelocity ? f(speed*speed):1
            let next=max(0,f(speed-f(dt*f(f(drag*area)*speedFactor))))
            for i in 0..<3{v[i]=f(v[i]/speed*next)}
        }
        return v
    }
}
