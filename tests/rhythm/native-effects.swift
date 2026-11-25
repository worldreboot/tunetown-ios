import Foundation
let root=URL(fileURLWithPath:CommandLine.arguments[1])
let output=URL(fileURLWithPath:CommandLine.arguments[2])
let D=BSEffectData.self
let rules=try D.load(root,"assets/visuals/rules.json")
let trackConfig=D.object(rules["track"])
let visual=try D.load(root,"assets/visuals/visual-settings.json")
var random=PortraitRhythmMetalParticles.Random(seed:12345)
let scene=try D.load(root,"assets/visuals/visualizer/scene.json")
var random2=PortraitRhythmMetalParticles.Random(seed:12345)
let meta:[String:Any]=["rng":(0..<8).map{_ in random2.value()},"eq":PortraitRhythmMetalEffects.resampleEQ([-1,-0.3,0,0.25,0.5,0.75,1,1.3],scene:scene,count:32)]
try JSONSerialization.data(withJSONObject:meta).write(to:output.appendingPathComponent("meta-swift.json"))
func encode(_ draw:PortraitRhythmMetalDraw)->[String:Any]{["texture":draw.texture ?? "","blend":draw.blend.rawValue,"shader":draw.shader.rawValue,"material":[draw.material.x,draw.material.y,draw.material.z,draw.material.w],"vertices":draw.vertices.map{v in [v.position.x,v.position.y,v.position.z,v.position.w,v.uv.x,v.uv.y,v.color.x,v.color.y,v.color.z,v.color.w,v.normal.w]}]}
let hud=try PortraitRhythmMetalHUD(assetRoot:root)
let judgment=PortraitRhythmVisualJudgment(id:1,noteId:1,lane:0,time:0,result:"perfect",delta:0)
var samples:[[String:Any]]=[]
for (index,time) in [0.0,1.0/60,2.0/60,0.1,0.2,0.4,0.6,1.0,1.2,1.5].enumerated(){
 hud.update(time:time,judgments:index==0 ? [judgment]:[],combo:10,priorTier:index==0 ? 1:2,tier:2,showStreak:true,songColor:D.hex("#B70EFF"))
 samples.append(["time":time,"draws":hud.draws(viewport:CGSize(width:390,height:844),yFraction:D.number(rules["accuracyFeedbackYFraction"])).map(encode)])
}
try JSONSerialization.data(withJSONObject:samples,options:[.sortedKeys]).write(to:output.appendingPathComponent("hud-swift.json"))
let effects=try D.load(root,"assets/visuals/effects/scene.json")
let projection=try PortraitRhythmTrackProjection(config:trackConfig,camera:D.object(effects["camera"]),width:390,height:844)
var particleRows:[[String:Any]]=[]
for (file,key) in [("particles/manifest.json","scene:41447"),("particles/manifest.json","scene:41419"),("track-vfx/manifest.json","scene:41312"),("track-vfx/manifest.json","scene:41481"),("track-vfx/manifest.json","scene:41294")]{
 let m=try D.load(root,"assets/visuals/"+file),system=D.object(D.object(m["systems"])[key]),emitter=PortraitRhythmMetalParticles.Emitter(system:system,seed:12345,start:0)
 let shapeOnly=D.integer(D.object(system["data"])["scalingMode"])==2
 for time in [0.0,0.1,0.16,0.3,0.7,1.1,1.7,2.3,3.0]{
  let q=D.euler(SIMD3(0.3,0.1,0.7)),rotation=D.compose(.zero,q,.one),matrix=D.compose(SIMD3(time*3,time*0.3,0),q,shapeOnly ? SIMD3(1.5,0,2):SIMD3(1.2,0.9,1.1)),scale=SIMD3<Double>(1.2,0.9,1.1)
  emitter.advance(time:time,matrix:matrix,localScale:scale,emitting:time<2,color:SIMD4(0.4,0.7,1,1),rotation:rotation)
  let particles=emitter.sample(time:time,matrix:matrix,localScale:scale).map{p->[Double] in [p.position.x,p.position.y,p.position.z,p.size.x,p.size.y,p.size.z,p.rotation.x,p.rotation.y,p.rotation.z,p.color.x,p.color.y,p.color.z,p.color.w,p.uv.x,p.uv.y,p.uv.z,p.uv.w,Double(p.alignment),p.pivot.x,p.pivot.y,p.pivot.z]}
  particleRows.append(["file":file,"key":key,"time":time,"particles":particles])
 }
}
try JSONSerialization.data(withJSONObject:particleRows,options:[.sortedKeys]).write(to:output.appendingPathComponent("particles-swift.json"))
let config=PortraitRhythmConfiguration(generation:1,chart:PortraitRhythmChart(notes:[],bpm:120,color:"#766BFF",title:"Test",artist:"",duration:10))
let nativeEffects=try PortraitRhythmMetalEffects(assetRoot:root)
var backgroundRows:[[String:Any]]=[]
for (index,time) in [0.0,0.1,0.25,0.5,0.75,1.0,1.5].enumerated(){
 let frame=PortraitRhythmFrame(generation:1,sequence:index,time:time,state:"running",countdownText:nil,score:0,combo:10,maxCombo:10,accuracy:100,notes:[],judgments:[],held:[],eq:[-1,-0.3,0,0.25,0.5,0.75,1,1.3])
 let batches=nativeEffects.draws(configuration:config,frame:frame,projection:projection,viewport:CGSize(width:390,height:844))
 backgroundRows.append(["time":time,"draws":batches.background.map(encode)])
}
try JSONSerialization.data(withJSONObject:backgroundRows,options:[.sortedKeys]).write(to:output.appendingPathComponent("background-swift.json"))
let nativeTrackFX=try PortraitRhythmMetalTrackParticles(assetRoot:root)
var trackRows:[[String:Any]]=[]
for (index,time) in [0.0,0.1,0.5,0.7,1.0,1.2,2.0,2.3,3.0,3.2,4.0].enumerated(){
 let combo=time<0.5 ? 0:(time<1 ? 3:(time<2 ? 6:(time<3 ? 10:0)))
 let tier=[3,6,10,25].lastIndex(where:{combo >= $0}) ?? -1,intensity=tier<0 ? 0:[1,2,5,5][tier]
 let frame=PortraitRhythmFrame(generation:1,sequence:index,time:time,state:"running",countdownText:nil,score:0,combo:combo,maxCombo:10,accuracy:100,notes:[],judgments:[],held:[],eq:Array(repeating:0,count:8))
 let batches=nativeTrackFX.draws(configuration:config,frame:frame,projection:projection,intensity:intensity,tier:tier)
 trackRows.append(["time":time,"tier":tier,"background":batches.background.map(encode),"foreground":batches.foreground.map(encode)])
}
try JSONSerialization.data(withJSONObject:trackRows,options:[.sortedKeys]).write(to:output.appendingPathComponent("track-swift.json"))

// Paused redraws and generation changes are lifecycle boundaries, not new hits.
let frozenHUD=try PortraitRhythmMetalHUD(assetRoot:root)
frozenHUD.update(time:0,judgments:[judgment],combo:10,priorTier:1,tier:2,showStreak:true,songColor:D.hex("#B70EFF"))
frozenHUD.update(time:0.1,judgments:[],combo:10,priorTier:2,tier:2,showStreak:true,songColor:D.hex("#B70EFF"))
let frozenA=try JSONSerialization.data(withJSONObject:frozenHUD.draws(viewport:CGSize(width:390,height:844),yFraction:0.7).map(encode),options:.sortedKeys)
for _ in 0..<5{frozenHUD.update(time:0.1,judgments:[],combo:10,priorTier:2,tier:2,showStreak:true,songColor:D.hex("#B70EFF"))}
let frozenB=try JSONSerialization.data(withJSONObject:frozenHUD.draws(viewport:CGSize(width:390,height:844),yFraction:0.7).map(encode),options:.sortedKeys)
precondition(frozenA==frozenB,"Paused HUD advanced on an unchanged song clock")
