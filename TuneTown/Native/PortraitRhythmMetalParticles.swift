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
    init(assetRoot:URL)throws{
        manifest=try D.load(assetRoot,"assets/visuals/particles/manifest.json");rules=try D.load(assetRoot,"assets/visuals/rules.json")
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
            }
        }
    }
    func reset(){instances.removeAll()}
    func draws(configuration:PortraitRhythmConfiguration,frame:PortraitRhythmFrame,projection:PortraitRhythmTrackProjection,intensity:Int)->[PortraitRhythmMetalDraw]{
        let states=Dictionary(uniqueKeysWithValues:frame.notes.map{($0.id,$0)}),systems=D.object(manifest["systems"])
        let fadeTime=D.number(D.object(rules["hitFeedback"])["fadeOutTime"],0.3)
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
                instances[note.id]=group.systems.enumerated().map{index,key in Emitter(system:D.object(systems[key]),seed:UInt32(truncatingIfNeeded:configuration.generation)&*2654435761 ^ UInt32(truncatingIfNeeded:(note.id+1)*1013+index*7919),start:frame.time)}
            }
            // Hold's source enum3 is authored SongVfx. TuneTown has only album
            // base, so preserve source fallback white; tap enum1 uses album tint.
            let tint=group.colorSource==1 ? D.hex(configuration.chart.color):SIMD4<Double>.one
            for emitter in instances[note.id] ?? [] {
                var matrix=root
                let chain=D.objects(emitter.system["transformChain"])
                for transform in chain.dropFirst(){var position=D.vector(transform["position"]);if D.string(transform["name"])=="PerfectLineEffectsRoot",let height{position.y=height};let factor=group.systems.contains(D.string(transform["particle"])) ? scale:1;matrix=matrix*D.compose(position,D.color(transform["rotation"],SIMD4(0,0,0,1)),D.vector(transform["scale"],.one)*factor)}
                let localScale=D.vector(chain.last?["scale"],.one)*scale
                emitter.advance(time:frame.time,matrix:matrix,localScale:localScale,emitting:intensity>=group.minimum,color:tint)
                let materialKey=(emitter.system["materials"] as? [String])?.first ?? "",material=D.object(D.object(manifest["materials"])[materialKey])
                let multiplier=D.color(D.object(material["colors"])["_TintColor"])*D.number(D.object(material["floats"])["_AdditiveScale"],1)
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
        return batches.keys.sorted{D.integer(D.object(D.object(manifest["materials"])[$0])["renderQueue"],3000)<D.integer(D.object(D.object(manifest["materials"])[$1])["renderQueue"],3000)}.map{key in
            let material=D.object(D.object(manifest["materials"])[key]),binding=D.object(D.object(material["textures"])["_MainTex"]),texture=D.object(D.object(manifest["textures"])[D.string(binding["texture"])])
            return PortraitRhythmMetalDraw(vertices:batches[key] ?? [],texture:D.texture(texture),blend:.additive,rgbOnly:true)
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
    final class Emitter {
        let system:BSEffectJSON
        let data:BSEffectJSON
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
        init(system:BSEffectJSON,seed:UInt32,start:Double){self.system=system;data=D.object(system["data"]);self.start=start;last=start;var rng=Random(seed:seed);delay=D.minMax(data["startDelay"],0,rng.value());rateRandom=rng.value();distanceRandom=rng.value();random=rng}
        private func phase(_ time:Double)->Double{let elapsed=(time-start)*D.number(data["simulationSpeed"],1)-delay,duration=max(1e-6,D.number(data["lengthInSec"],1));return D.flag(data["looping"]) ? ((elapsed.truncatingRemainder(dividingBy:duration)+duration).truncatingRemainder(dividingBy:duration))/duration:D.clamp(elapsed/duration)}
        private func effective(_ matrix:simd_double4x4,_ localScale:SIMD3<Double>,rotation:simd_double4x4?=nil)->simd_double4x4{
            let mode=D.integer(data["scalingMode"])
            guard mode==1||mode==2 else{return matrix}
            let basis=mode==2 ? (rotation ?? matrix):matrix
            var result=matrix;let scales=D.scales(basis),own=mode==2 ? SIMD3<Double>.one:localScale
            for axis in 0..<3{for row in 0..<3{result[axis][row]=(scales[axis]>0 ? basis[axis][row]/scales[axis]:(axis==row ? 1:0))*own[axis]}}
            return result
        }
        private func spawn(_ time:Double,matrix:simd_double4x4,localScale:SIMD3<Double>,color:SIMD4<Double>,rotationHint:simd_double4x4?=nil){
            let initial=D.object(data["InitialModule"]),shape=D.object(data["ShapeModule"]),phase=phase(time),world=D.integer(data["moveWithTransform"])==1
            // Preserve source RNG order even though the six active shapes are lines.
            var position=SIMD3<Double>.zero,direction=SIMD3<Double>(0,0,1)
            if D.flag(shape["enabled"]){
                _=random.value();_=random.value()
                let radius=D.number(D.object(shape["radius"])["value"],1)
                position=SIMD3((random.value()*2-1)*radius,0,0)
                let shapeRotation=D.compose(.zero,D.euler(D.vector(shape["m_Rotation"])*(.pi/180)),.one)
                position=D.point(shapeRotation,position*D.vector(shape["m_Scale"],.one),w:0)+D.vector(shape["m_Position"]);direction=D.point(shapeRotation,direction,w:0)
            }
            let emissionMatrix=effective(matrix,localScale,rotation:rotationHint),shapeOnly=D.integer(data["scalingMode"])==2
            let shapeWorld=D.point(shapeOnly ? matrix:emissionMatrix,position)
            if shapeOnly{let offset=shapeWorld-D.point(emissionMatrix,.zero);position=SIMD3((offset*D.point(emissionMatrix,SIMD3(1,0,0),w:0)).sum(),(offset*D.point(emissionMatrix,SIMD3(0,1,0),w:0)).sum(),(offset*D.point(emissionMatrix,SIMD3(0,0,1),w:0)).sum())}
            let life=max(0,D.minMax(initial["startLifetime"],phase,random.value()))
            guard life>0 else{return}
            live.removeAll{(time-$0.birth)*D.number(data["simulationSpeed"],1)>=$0.life}
            guard live.count<D.integer(initial["maxNumParticles"],1000) else{return}
            let sx=D.minMax(initial["startSize"],phase,random.value())
            let size=D.flag(initial["size3D"]) ? SIMD3(sx,D.minMax(initial["startSizeY"],phase,random.value()),D.minMax(initial["startSizeZ"],phase,random.value())):SIMD3(repeating:sx)
            var particleVelocity=direction*D.minMax(initial["startSpeed"],phase,random.value())
            var rotation:SIMD3<Double>
            if D.flag(initial["rotation3D"]){rotation=SIMD3(D.minMax(initial["startRotationX"],phase,random.value()),D.minMax(initial["startRotationY"],phase,random.value()),D.minMax(initial["startRotation"],phase,random.value()))}else{rotation=SIMD3(0,0,D.minMax(initial["startRotation"],phase,random.value()))}
            if random.value()<D.number(initial["randomizeRotationDirection"]){rotation *= -1}
            let inherit=D.object(data["InheritVelocityModule"]),inheritRandom=random.value()
            if world{particleVelocity=D.point(emissionMatrix,particleVelocity,w:0);if D.flag(inherit["enabled"]),D.integer(inherit["m_Mode"])==0{particleVelocity+=velocity*D.minMax(inherit["m_Curve"],0,inheritRandom)}}
            let uv=D.object(data["UVModule"]),startFrame=D.minMax(uv["startFrame"],phase,random.value()),randoms=(0..<9).map{_ in random.value()},row=Int(floor(random.value()*D.number(uv["tilesY"],1))),flipU=random.value()<D.number(uv["flipU"]),flipV=random.value()<D.number(uv["flipV"]),gravity=D.minMax(initial["gravityModifier"],phase,random.value())
            let birthPosition=world ? shapeWorld:position
            live.append(Particle(birth:time,life:life,position:birthPosition,velocity:particleVelocity,size:size,rotation:rotation,color:color,world:world,worldScale:D.scales(emissionMatrix),randoms:randoms,inheritRandom:inheritRandom,startFrame:startFrame,row:row,flipU:flipU,flipV:flipV,gravity:gravity,physics:Physics(frame:physicsFrames.count,time:time,position:birthPosition,velocity:particleVelocity)))
        }
        func advance(time:Double,matrix:simd_double4x4,localScale:SIMD3<Double>,emitting:Bool,color:SIMD4<Double>,rotation:simd_double4x4?=nil){
            rotationMatrix=rotation
            let dt=max(0,time-last),old=previous ?? matrix,speed=D.number(data["simulationSpeed"],1),emission=D.object(data["EmissionModule"])
            velocity=dt>0 ? (D.point(matrix,.zero)-D.point(old,.zero))/dt:.zero
            let activeStart=start+delay/speed,activeEnd=D.flag(data["looping"]) ? Double.infinity:activeStart+D.number(data["lengthInSec"],1)/speed
            if emitting,D.flag(emission["enabled"]),time>=activeStart{
                let a=max(last,activeStart),b=min(time,activeEnd),span=max(0,b-a)
                let variable=["rateOverTime","rateOverDistance"].contains{[1,2].contains(D.integer(D.object(emission[$0])["minMaxState"]))}
                let steps=variable ? min(4096,max(1,Int(ceil(span*speed*60)))):1
                var births:[(time:Double,count:Int,burst:BSEffectJSON?)]=[]
                for step in 0..<steps where span>0{
                    let t0=a+span*Double(step)/Double(steps),t1=a+span*Double(step+1)/Double(steps),middle=(t0+t1)/2
                    let rate=max(0,D.minMax(emission["rateOverTime"],phase(middle),rateRandom)),distance=max(0,D.minMax(emission["rateOverDistance"],phase(middle),distanceRandom))
                    let amount=(rate+distance*simd_length(velocity))*(t1-t0)*speed,before=fraction,total=before+amount,count=max(0,Int(floor(total+1e-10)))
                    if count>0{for j in 1...min(count,20000){let when=t0+(t1-t0)*D.clamp((Double(j)-before)/(amount==0 ? 1:amount));births.append((when,1,nil))}}
                    fraction=max(0,total-Double(count))
                }
                let duration=max(1e-6,D.number(data["lengthInSec"],1)),elapsed0=(last-start)*speed-delay,elapsed1=(time-start)*speed-delay
                let cycle0=D.flag(data["looping"]) ? max(0,Int(floor(elapsed0/duration))):0,cycle1=D.flag(data["looping"]) ? max(0,Int(floor(elapsed1/duration))):0
                if cycle1>=cycle0 {for cycle in cycle0...min(cycle1,cycle0+4096){for burst in D.objects(emission["m_Bursts"]){
                    let interval=max(0.01,D.number(burst["repeatInterval"])),cycles=D.integer(burst["cycleCount"]),repeats=cycles==0 ? Int(ceil(duration/interval)):max(1,cycles)
                    for j in 0..<min(repeats,10000){let age=Double(cycle)*duration+D.number(burst["time"])+Double(j)*interval,when=activeStart+age/speed
                        if age>Double(cycle)*duration+duration{break}
                        if when>time+1e-10||when<last-1e-10||(!first&&when<=last+1e-10)||when>activeEnd{continue}
                        if births.count<20000{births.append((when,0,burst))}
                    }
                }}}
                births.sort{$0.time<$1.time}
                for birth in births{
                    var count=birth.count
                    if let burst=birth.burst{count=random.value()<=D.number(burst["probability"],1) ? max(0,Int(D.minMax(burst["countCurve"],phase(birth.time),random.value()).rounded())):0}
                    let at=dt>0 ? D.clamp((birth.time-last)/dt):1,birthMatrix=old+(matrix-old)*at
                    let rotationHint:simd_double4x4?=rotation.flatMap{next in previousRotation.map{$0+(next-$0)*at} ?? next}
                    for _ in 0..<min(count,D.integer(D.object(data["InitialModule"])["maxNumParticles"],1000)){spawn(birth.time,matrix:birthMatrix,localScale:localScale,color:color,rotationHint:rotationHint)}
                }
            }
            if D.flag(D.object(data["ClampVelocityModule"])["enabled"]),dt>0{
                let count=max(1,Int(ceil(dt*speed/D.number(system["maximumParticleTimestep"],0.10000000149011612)))),step=dt/Double(count)
                for i in 0..<count{physicsFrames.append((last+Double(i)*step,last+Double(i+1)*step))}
            }
            live.removeAll{(time-$0.birth)*speed>=$0.life};previous=matrix;previousRotation=rotation;last=time;first=false
        }
        private func motion(_ p:Particle,age:Double)->SIMD3<Double>{
            let module=D.object(data["ClampVelocityModule"])
            guard D.flag(module["enabled"]) else{return p.position+p.velocity*age+SIMD3(0,-4.905*p.gravity*age*age,0)}
            let speed=D.number(data["simulationSpeed"],1),target=p.birth+age/speed,cache=p.physics
            func integrate(position:SIMD3<Double>,velocity:SIMD3<Double>,from:Double,to:Double)->(SIMD3<Double>,SIMD3<Double>){
                let at=(from-p.birth)*speed,dt=(to-from)*speed,t=D.clamp(at/p.life),sizing=D.object(data["SizeModule"])
                var size=p.size
                if D.flag(sizing["enabled"]){for i in 0..<3{let axis=D.flag(sizing["separateAxes"]);size[i]*=max(0,D.minMax(sizing[axis ? ["curve","y","z"][i]:"curve"],t,p.randoms[axis ? i:0]))}}
                var v=velocity;v.y=Double(Float(v.y-9.81*p.gravity*dt))
                let next=PortraitRhythmMetalParticles.clampVelocity(v,module:module,dt:dt,age:at,life:p.life,size:size,random:p.randoms[6])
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
            let speed=D.number(data["simulationSpeed"],1),simulation=effective(matrix,localScale,rotation:rotationMatrix),renderer=D.object(system["renderer"])
            return live.compactMap{p in
                let age=(time-p.birth)*speed;guard age>=0,age<p.life else{return nil};let t=D.clamp(age/p.life)
                var size=p.size,rotation=p.rotation,position=motion(p,age:age)
                let sizing=D.object(data["SizeModule"])
                if D.flag(sizing["enabled"]){for i in 0..<3{size[i]*=max(0,D.minMax(sizing[D.flag(sizing["separateAxes"]) ? ["curve","y","z"][i]:"curve"],t,p.randoms[D.flag(sizing["separateAxes"]) ? i:0]))}}
                let angular=D.object(data["RotationModule"])
                if D.flag(angular["enabled"]){for i in 0..<3 where i==2||D.flag(angular["separateAxes"]){rotation[i]+=D.integral(angular[["x","y","curve"][i]],t,p.randoms[1+i])*p.life}}
                let colors=D.object(data["ColorModule"]);var color=p.color*(D.flag(colors["enabled"]) ? D.gradient(colors["gradient"],t,p.randoms[4]):.one);color=simd_max(color,.zero);color.w=D.clamp(color.w)
                let inherit=D.object(data["InheritVelocityModule"])
                if p.world,D.flag(inherit["enabled"]),D.integer(inherit["m_Mode"])==1{position+=velocity*D.integral(inherit["m_Curve"],t,p.inheritRandom)*p.life}
                if !p.world{position=D.point(simulation,position)}
                let scaling=D.integer(data["scalingMode"]),scale=scaling==2 ? SIMD3<Double>.one:(scaling==1 ? D.scales(simulation):(p.world ? p.worldScale:D.scales(matrix)))
                size=simd_max(.zero,size*scale)
                var uv=SIMD4<Double>(0,0,1,1);let sheet=D.object(data["UVModule"])
                if D.flag(sheet["enabled"]){
                    let nx=max(1,D.integer(sheet["tilesX"],1)),ny=max(1,D.integer(sheet["tilesY"],1)),single=D.integer(sheet["animationType"])==1,total=single ? nx:nx*ny
                    var phase=t
                    if D.integer(sheet["timeMode"])==1{let r=D.object(sheet["speedRange"]),a=D.number(r["x"]),b=D.number(r["y"],1);phase=D.clamp((simd_length(p.velocity)-a)/(b==a ? 1:b-a))}else if D.integer(sheet["timeMode"])==2{phase=age*D.number(sheet["fps"],30)/Double(total)}
                    let frame=p.startFrame+D.minMax(sheet["frameOverTime"],phase,p.randoms[5])*D.number(sheet["cycles"],1),wrapped=(frame.truncatingRemainder(dividingBy:1)+1).truncatingRemainder(dividingBy:1),index=Int(floor(wrapped*Double(total))),x=index%nx,y=single ? (D.integer(sheet["rowMode"])==1 ? p.row:D.integer(sheet["rowIndex"])):index/nx
                    uv=SIMD4(Double(x)/Double(nx),1-Double(y+1)/Double(ny),Double(x+1)/Double(nx),1-Double(y)/Double(ny))
                }
                if p.flipU{let u=uv.x;uv.x=uv.z;uv.z=u};if p.flipV{let v=uv.y;uv.y=uv.w;uv.w=v}
                return ParticleSample(position:position,size:size,rotation:rotation,color:color,uv:uv,alignment:D.integer(renderer["m_RenderAlignment"]),pivot:D.vector(renderer["m_Pivot"]))
            }
        }
    }

    /// Velocity clamping precedes drag; limiter uses 1-(1-dampen)^(abs(dt)*30).
    /// Float rounding follows the configured scalar instructions at module boundaries.
    static func clampVelocity(_ velocity:SIMD3<Double>,module:BSEffectJSON,dt:Double,age:Double,life:Double,size:SIMD3<Double>,random:Double)->SIMD3<Double>{
        func f(_ v:Double)->Double{Double(Float(v))}
        let t=D.clamp(age/life),dampen=D.clamp(D.number(module["dampen"],1)),damping=f(1-f(pow(f(1-dampen),f(abs(dt)*30))))
        var v=SIMD3(f(velocity.x),f(velocity.y),f(velocity.z))
        if dampen>0{
            if D.flag(module["separateAxis"]){for i in 0..<3{let limit=abs(D.minMax(module[["x","y","z"][i]],t,random)),speed=abs(v[i]);if speed>limit{v[i]=f((v[i]<0 ? -1:1)*f(speed+f(damping*f(limit-speed))))}}}
            else{let limit=max(0,D.minMax(module["magnitude"],t,random)),speed=simd_length(v);if speed>limit,speed>0{let next=f(speed+f(damping*f(limit-speed)));for i in 0..<3{v[i]=f(v[i]/speed*next)}}}
        }
        let drag=D.minMax(module["drag"],t,random),speed=simd_length(v)
        if drag != 0,speed>1e-15{
            let radius=f(max(size.x,max(size.y,size.z))*0.5),area=D.flag(module["multiplyDragByParticleSize"]) ? f(radius*f(radius*f(.pi))):1,speedFactor=D.flag(module["multiplyDragByParticleVelocity"]) ? f(speed*speed):1
            let next=max(0,f(speed-f(dt*f(f(drag*area)*speedFactor))))
            for i in 0..<3{v[i]=f(v[i]/speed*next)}
        }
        return v
    }
}
