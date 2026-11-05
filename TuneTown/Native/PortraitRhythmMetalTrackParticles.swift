import Foundation
import simd

/// Active TrackVFX prefab groups. Four other serialized systems have emission
/// disabled in the configuration; their unused velocity/shape modules are not substituted
/// with invented particles. The five emitting systems keep their source matrices,
/// threshold gates, burst schedules, projection layers and clamp/drag physics.
final class PortraitRhythmMetalTrackParticles {
    private typealias D=BSEffectData
    private let manifest:BSEffectJSON
    private let rules:BSEffectJSON
    private struct System {var id:String,data:BSEffectJSON,minimum:Int,colorSource:Int,index:Int}
    private var systems:[System]=[]
    private var emitters:[String:PortraitRhythmMetalParticles.Emitter]=[:]
    private var paletteFrom=SIMD4<Double>.one,paletteTo=SIMD4<Double>.one,paletteStart = -Double.infinity,lastTier = -1
    init(assetRoot:URL)throws{
        manifest=try D.load(assetRoot,"assets/visuals/track-vfx/manifest.json");rules=try D.load(assetRoot,"assets/visuals/rules.json")
        let definitions=D.object(manifest["definitions"]),all=D.object(manifest["systems"])
        for key in definitions.keys.sorted(){let component=D.object(definitions[key]);guard D.string(component["class"])=="VisualIntensityVFX" else{continue}
            let data=D.object(component["data"]),definition=D.object(D.object(definitions["scene:"+String(D.integer(D.object(data["vfxDefinition"])["m_PathID"]))])["data"])
            let controlled=D.objects(data["particleSystems"]).map{"scene:"+String(D.integer($0["m_PathID"]))}
            // Controlled arrays retain source ordering. Disabled descendants do
            // not consume a stream or emit until the source enables them.
            let included=controlled+all.keys.filter{key in !controlled.contains(key)&&D.objects(D.object(all[key])["transformChain"]).contains{controlled.contains(D.string($0["particle"]))}}.sorted()
            for (index,id) in included.enumerated(){
                let system=D.object(all[id]),s=D.object(system["data"]),emission=D.object(s["EmissionModule"])
                guard D.flag(emission["enabled"]) else{continue}
                let shape=D.object(s["ShapeModule"])
                guard !D.flag(shape["enabled"])||D.integer(shape["type"])==12 else{throw PortraitRhythmMetalError.asset("Unsupported active TrackVFX shape: \(id)")}
                let supported:Set<String>=["InitialModule","ShapeModule","EmissionModule","SizeModule","ColorModule","RotationModule","UVModule","ClampVelocityModule","InheritVelocityModule"]
                for (name,value) in s where name.hasSuffix("Module")&&D.flag(D.object(value)["enabled"]){if !supported.contains(name){throw PortraitRhythmMetalError.asset("Unsupported active TrackVFX module: \(id)/\(name)")}}
                systems.append(System(id:id,data:system,minimum:D.integer(definition["IntensityLevelForPlay"]),colorSource:D.integer(data["defaultColorSource"]),index:index))
            }
        }
    }
    func reset(){emitters.removeAll();paletteFrom = .one;paletteTo = .one;paletteStart = -.infinity;lastTier = -1}
    private func palette(_ time:Double)->SIMD4<Double>{D.mix(paletteFrom,paletteTo,pow(D.clamp((time-paletteStart)/D.number(rules["colorTweenSeconds"],0.2)),2))}
    private func transforms(_ track:PortraitRhythmTrackProjection)->(matrices:[String:simd_double4x4],rotations:[String:simd_double4x4]){
        let settings=D.object(manifest["settings"]),positionTransforms=D.object(manifest["positionTransforms"]),scalers=D.object(manifest["positionScalers"]),all=D.object(manifest["systems"])
        func source(_ value:Any?)->String{let id=String(D.integer(D.object(value)["m_PathID"]));return "scene:"+String(D.integer(D.object(D.object(positionTransforms[id])["m_GameObject"])["m_PathID"]))}
        func normal(_ p:SIMD3<Double>)->SIMD3<Double>{let l=simd_length(p);return l>0 ? p/l:p}
        var matrices:[String:simd_double4x4]=[:],rotations:[String:simd_double4x4]=[:]
        for p in D.objects(settings["positioners"]){
            let point=track.sample(D.number(p["positionValue"])),a=track.sample(D.number(p["rotationStartValue"])),b=track.sample(D.number(p["rotationEndValue"]))
            let forward=normal(SIMD3(a.x-b.x,a.y-b.y,a.z-b.z)),right=normal(SIMD3(forward.z,0,-forward.x)),up=simd_cross(forward,right)
            let c=track.sample(D.number(p["scalingStartValue"])),e=track.sample(D.number(p["scalingEndValue"])),distance=simd_length(SIMD3(c.x-e.x,c.y-e.y,c.z-e.z))
            let scaler=D.object(scalers[String(D.integer(D.object(p["scaling"])["m_PathID"]))]),system=D.object(all["scene:"+String(D.integer(D.object(scaler["particle"])["m_PathID"]))])
            let shape=D.vector(D.object(D.object(system["data"])["ShapeModule"])["m_Scale"]),multiplier=D.vector(scaler["shapeMultiplier"]),denominator=(shape*multiplier).sum()
            let scale=D.vector(scaler["outputScaleMultiplier"])*(denominator != 0 ? distance/denominator:0)
            let position=SIMD3((D.number(p["laneIndex"])-1)*(track.fullWidth/3)*D.number(p["laneWidthMultiplier"],1),point.y,point.z),key=source(p["toPosition"])
            matrices[key]=simd_double4x4(columns:(SIMD4(right*scale.x,0),SIMD4(up*scale.y,0),SIMD4(forward*scale.z,0),SIMD4(position,1)))
            rotations[key]=simd_double4x4(columns:(SIMD4(right,0),SIMD4(up,0),SIMD4(forward,0),SIMD4(0,0,0,1)))
        }
        let camera=D.object(D.object(manifest["gameCamera"])["camera"]),center=(D.number(rules["hudCircleCenterYFraction"],0.915)-0.5)*D.number(camera["orthographic size"],5)*2
        for ptr in D.objects(settings["moveToCircleCenter"]){let key=source(ptr);var m=matrix_identity_double4x4;m.columns.3.y=center;matrices[key]=m;rotations[key]=matrix_identity_double4x4}
        return (matrices,rotations)
    }
    func draws(configuration:PortraitRhythmConfiguration,frame:PortraitRhythmFrame,projection:PortraitRhythmTrackProjection,intensity:Int,tier:Int)->PortraitRhythmMetalEffectBatches{
        if tier != lastTier{
            let visuals=D.objects(D.object(D.object(rules["background"])["streakVisuals"])["5"]),index=tier>=0&&tier<visuals.count ? D.integer(visuals[tier]["songColorIndex"]):0
            paletteFrom=palette(frame.time);paletteTo=index>1 ? D.hex(configuration.chart.color):.one;paletteStart=frame.time;lastTier=tier
        }
        let transform=transforms(projection),camera=D.object(D.object(manifest["gameCamera"])["camera"]),half=D.number(camera["orthographic size"],5),near=D.number(camera["near clip plane"],0.1),far=D.number(camera["far clip plane"],2000)
        struct Batch {var vertices:[PortraitRhythmMetalVertex],material:String,layer:Int}
        var batches:[String:Batch]=[:],order:[String]=[]
        for system in systems{
            var matrix=matrix_identity_double4x4,rotation=matrix_identity_double4x4
            let chain=D.objects(system.data["transformChain"])
            for node in chain{let source=D.string(node["key"]);matrix=transform.matrices[source] ?? matrix*D.compose(node);rotation=transform.rotations[source] ?? rotation*D.compose(.zero,D.color(node["rotation"],SIMD4(0,0,0,1)),.one)}
            if emitters[system.id]==nil{emitters[system.id]=PortraitRhythmMetalParticles.Emitter(system:system.data,seed:UInt32(truncatingIfNeeded:configuration.generation)&*2654435761 ^ UInt32(truncatingIfNeeded:system.index*7919+system.minimum*1013),start:frame.time)}
            guard let emitter=emitters[system.id] else{continue}
            let tint=system.colorSource==5 ? palette(frame.time):SIMD4<Double>.one,localScale=D.vector(chain.last?["scale"],.one)
            emitter.advance(time:frame.time,matrix:matrix,localScale:localScale,emitting:intensity>=system.minimum,color:tint,rotation:rotation)
            let layer=D.integer(system.data["layer"]),materialKey=(system.data["materials"] as? [String])?.first ?? "",material=D.object(D.object(manifest["materials"])[materialKey]),key="\(layer):\(materialKey)"
            let isBendy=D.string(material["shader"])=="scene:699",multiplier=isBendy ? D.color(D.object(material["colors"])["_TintColor"])*D.number(D.object(material["floats"])["_AdditiveScale"],1):.one
            for particle in emitter.sample(time:frame.time,matrix:matrix,localScale:localScale){
                if batches[key]==nil{batches[key]=Batch(vertices:[],material:materialKey,layer:layer);order.append(key)}
                let positions=PortraitRhythmMetalParticles.quad(particle,matrix:rotation),uvs=[SIMD2(particle.uv.x,particle.uv.y),SIMD2(particle.uv.z,particle.uv.y),SIMD2(particle.uv.x,particle.uv.w),SIMD2(particle.uv.x,particle.uv.w),SIMD2(particle.uv.z,particle.uv.y),SIMD2(particle.uv.z,particle.uv.w)]
                for i in positions.indices{
                    let p=positions[i],world=SIMD3<Float>(p),clip:SIMD4<Float>
                    if layer==16{clip=projection.clip(world:world)}else{clip=SIMD4(Float(p.x/(half*projection.width/projection.height)),Float(p.y/half),Float((p.z+10-near)/(far-near)),1)}
                    var color=particle.color*multiplier;if isBendy&&layer==16{color.w*=Double(projection.fade(world:world))};color.w=D.clamp(color.w)
                    batches[key]!.vertices.append(PortraitRhythmMetalVertex(position:clip,uv:SIMD2<Float>(uvs[i]),color:SIMD4<Float>(color)))
                }
            }
        }
        var result=PortraitRhythmMetalEffectBatches()
        for key in order{guard let batch=batches[key] else{continue};let material=D.object(D.object(manifest["materials"])[batch.material]),binding=D.object(D.object(material["textures"])["_MainTex"]),texture=D.object(D.object(manifest["textures"])[D.string(binding["texture"])])
            let bendy=D.string(material["shader"])=="scene:699"
            let draw=PortraitRhythmMetalDraw(vertices:batch.vertices,texture:D.texture(texture),blend:.additive,depthTest:!bendy,rgbOnly:bendy)
            if batch.layer==16{result.foreground.append(draw)}else{result.background.append(draw)}
        }
        return result
    }
}
