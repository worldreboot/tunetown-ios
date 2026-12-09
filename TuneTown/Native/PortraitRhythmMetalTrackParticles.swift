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
    private struct ChainNode {var key:String,matrix:simd_double4x4,rotation:simd_double4x4}
    private struct System {
        var id:String,data:BSEffectJSON,minimum:Int,colorSource:Int,index:Int
        // Read once at load: see PortraitRhythmMetalParticles.Program.
        var program:PortraitRhythmMetalParticles.Program,chain:[ChainNode],localScale:SIMD3<Double>
        var layer:Int,materialKey:String,batchKey:String,isBendy:Bool,multiplier:SIMD4<Double>
    }
    private struct Positioner {
        var positionValue:Double,rotationStart:Double,rotationEnd:Double,scalingStart:Double,scalingEnd:Double
        var denominator:Double,outputScale:SIMD3<Double>,laneIndex:Double,laneWidthMultiplier:Double,key:String
    }
    private struct MaterialInfo {var texture:String,isBendy:Bool}
    private var systems:[System]=[]
    private var positioners:[Positioner]=[]
    private var circleCenterKeys:[String]=[]
    private var circleCenterY=0.0,cameraHalf=5.0,cameraNear=0.1,cameraFar=2000.0,colorTweenSeconds=0.2
    private var materials:[String:MaterialInfo]=[:]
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
                let chain=D.objects(system["transformChain"])
                let nodes=chain.map{ChainNode(key:D.string($0["key"]),matrix:D.compose($0),rotation:D.compose(.zero,D.color($0["rotation"],SIMD4(0,0,0,1)),.one))}
                let layer=D.integer(system["layer"]),materialKey=(system["materials"] as? [String])?.first ?? "",material=D.object(D.object(manifest["materials"])[materialKey])
                let isBendy=D.string(material["shader"])=="scene:699",multiplier=isBendy ? D.color(D.object(material["colors"])["_TintColor"])*D.number(D.object(material["floats"])["_AdditiveScale"],1):.one
                systems.append(System(id:id,data:system,minimum:D.integer(definition["IntensityLevelForPlay"]),colorSource:D.integer(data["defaultColorSource"]),index:index,
                    program:PortraitRhythmMetalParticles.Program(system:system),chain:nodes,localScale:D.vector(chain.last?["scale"],.one),
                    layer:layer,materialKey:materialKey,batchKey:"\(layer):\(materialKey)",isBendy:isBendy,multiplier:multiplier))
                if materials[materialKey]==nil{
                    let binding=D.object(D.object(material["textures"])["_MainTex"]),texture=D.object(D.object(manifest["textures"])[D.string(binding["texture"])])
                    materials[materialKey]=MaterialInfo(texture:D.texture(texture),isBendy:isBendy)
                }
            }
        }
        let settings=D.object(manifest["settings"]),positionTransforms=D.object(manifest["positionTransforms"]),scalers=D.object(manifest["positionScalers"])
        func source(_ value:Any?)->String{let id=String(D.integer(D.object(value)["m_PathID"]));return "scene:"+String(D.integer(D.object(D.object(positionTransforms[id])["m_GameObject"])["m_PathID"]))}
        positioners=D.objects(settings["positioners"]).map{p in
            let scaler=D.object(scalers[String(D.integer(D.object(p["scaling"])["m_PathID"]))]),system=D.object(all["scene:"+String(D.integer(D.object(scaler["particle"])["m_PathID"]))])
            let shape=D.vector(D.object(D.object(system["data"])["ShapeModule"])["m_Scale"]),multiplier=D.vector(scaler["shapeMultiplier"])
            return Positioner(positionValue:D.number(p["positionValue"]),rotationStart:D.number(p["rotationStartValue"]),rotationEnd:D.number(p["rotationEndValue"]),
                scalingStart:D.number(p["scalingStartValue"]),scalingEnd:D.number(p["scalingEndValue"]),denominator:(shape*multiplier).sum(),
                outputScale:D.vector(scaler["outputScaleMultiplier"]),laneIndex:D.number(p["laneIndex"]),laneWidthMultiplier:D.number(p["laneWidthMultiplier"],1),key:source(p["toPosition"]))
        }
        let camera=D.object(D.object(manifest["gameCamera"])["camera"])
        cameraHalf=D.number(camera["orthographic size"],5);cameraNear=D.number(camera["near clip plane"],0.1);cameraFar=D.number(camera["far clip plane"],2000)
        circleCenterY=(D.number(rules["hudCircleCenterYFraction"],0.915)-0.5)*D.number(camera["orthographic size"],5)*2
        circleCenterKeys=D.objects(settings["moveToCircleCenter"]).map{source($0)}
        colorTweenSeconds=D.number(rules["colorTweenSeconds"],0.2)
    }
    func reset(){emitters.removeAll();paletteFrom = .one;paletteTo = .one;paletteStart = -.infinity;lastTier = -1}
    private func palette(_ time:Double)->SIMD4<Double>{D.mix(paletteFrom,paletteTo,pow(D.clamp((time-paletteStart)/colorTweenSeconds),2))}
    private func transforms(_ track:PortraitRhythmTrackProjection)->(matrices:[String:simd_double4x4],rotations:[String:simd_double4x4]){
        func normal(_ p:SIMD3<Double>)->SIMD3<Double>{let l=simd_length(p);return l>0 ? p/l:p}
        var matrices:[String:simd_double4x4]=[:],rotations:[String:simd_double4x4]=[:]
        for p in positioners{
            let point=track.sample(p.positionValue),a=track.sample(p.rotationStart),b=track.sample(p.rotationEnd)
            let forward=normal(SIMD3(a.x-b.x,a.y-b.y,a.z-b.z)),right=normal(SIMD3(forward.z,0,-forward.x)),up=simd_cross(forward,right)
            let c=track.sample(p.scalingStart),e=track.sample(p.scalingEnd),distance=simd_length(SIMD3(c.x-e.x,c.y-e.y,c.z-e.z))
            let scale=p.outputScale*(p.denominator != 0 ? distance/p.denominator:0)
            let position=SIMD3((p.laneIndex-1)*(track.fullWidth/3)*p.laneWidthMultiplier,point.y,point.z)
            matrices[p.key]=simd_double4x4(columns:(SIMD4(right*scale.x,0),SIMD4(up*scale.y,0),SIMD4(forward*scale.z,0),SIMD4(position,1)))
            rotations[p.key]=simd_double4x4(columns:(SIMD4(right,0),SIMD4(up,0),SIMD4(forward,0),SIMD4(0,0,0,1)))
        }
        for key in circleCenterKeys{var m=matrix_identity_double4x4;m.columns.3.y=circleCenterY;matrices[key]=m;rotations[key]=matrix_identity_double4x4}
        return (matrices,rotations)
    }
    func draws(configuration:PortraitRhythmConfiguration,frame:PortraitRhythmFrame,projection:PortraitRhythmTrackProjection,intensity:Int,tier:Int)->PortraitRhythmMetalEffectBatches{
        if tier != lastTier{
            let visuals=D.objects(D.object(D.object(rules["background"])["streakVisuals"])["5"]),index=tier>=0&&tier<visuals.count ? D.integer(visuals[tier]["songColorIndex"]):0
            paletteFrom=palette(frame.time);paletteTo=index>1 ? D.hex(configuration.chart.color):.one;paletteStart=frame.time;lastTier=tier
        }
        let transform=transforms(projection),half=cameraHalf,near=cameraNear,far=cameraFar
        struct Batch {var vertices:[PortraitRhythmMetalVertex],material:String,layer:Int}
        var batches:[String:Batch]=[:],order:[String]=[]
        for system in systems{
            var matrix=matrix_identity_double4x4,rotation=matrix_identity_double4x4
            for node in system.chain{matrix=transform.matrices[node.key] ?? matrix*node.matrix;rotation=transform.rotations[node.key] ?? rotation*node.rotation}
            if emitters[system.id]==nil{emitters[system.id]=PortraitRhythmMetalParticles.Emitter(program:system.program,seed:UInt32(truncatingIfNeeded:configuration.generation)&*2654435761 ^ UInt32(truncatingIfNeeded:system.index*7919+system.minimum*1013),start:frame.time)}
            guard let emitter=emitters[system.id] else{continue}
            let tint=system.colorSource==5 ? palette(frame.time):SIMD4<Double>.one,localScale=system.localScale
            emitter.advance(time:frame.time,matrix:matrix,localScale:localScale,emitting:intensity>=system.minimum,color:tint,rotation:rotation)
            let layer=system.layer,materialKey=system.materialKey,key=system.batchKey,isBendy=system.isBendy,multiplier=system.multiplier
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
        for key in order{guard let batch=batches[key],let material=materials[batch.material] else{continue}
            let bendy=material.isBendy
            let draw=PortraitRhythmMetalDraw(vertices:batch.vertices,texture:material.texture,blend:.additive,depthTest:!bendy,rgbOnly:bendy)
            if batch.layer==16{result.foreground.append(draw)}else{result.background.append(draw)}
        }
        return result
    }
}
