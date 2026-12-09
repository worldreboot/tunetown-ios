import Foundation
import CoreGraphics
import simd

/// AccuracyFeedbackView's queued selection, OutQuad tween channels and original
/// RectTransform/SDF geometry. The source UI/Additive flares share the scene
/// framebuffer; the right flare keeps its serialized 180-degree rotation.
final class PortraitRhythmMetalHUD {
    private typealias D = BSEffectData
    private let manifest: BSEffectJSON
    private let settings: BSEffectJSON
    private let labels: BSEffectJSON
    private var lastTime = -Double.infinity, currentTime = 0.0
    private var frame = 0, queuedFrame = 0
    private struct Feedback { var result:String,key:String,text:String,spacing:Double }
    private var pendingScore: Feedback?, pendingMiss: Feedback?
    private var current = "", bestStart = -Double.infinity
    private var currentKey = "", currentText = "", currentSpacing = -2.0
    private var feedback = Channel(), streak = Channel()
    private var feedbackPulse = Tween(), streakPulse = Tween()
    private var feedbackTimer = -Double.infinity, streakTimer = -Double.infinity
    private var prefabs: [String: (alpha: Double, scale: Double)] = [:]
    private var streakText = "", streakColor = SIMD4<Double>.one, streakScale = 1.0
    private var previousCombo = 0
    // Read once from the manifest instead of on every frame.
    private struct Glyph { var advance, bearingX, bearingY, width, height, rectX, rectY, rectWidth, rectHeight: Double }
    private var glyphTables: (glyphs: [Int: Glyph], chars: [Int: Int])?
    private lazy var font: BSEffectJSON = D.object(D.object(manifest["fonts"])["104594"])
    private lazy var bestCurves: [BSEffectJSON] = D.objects(D.object(D.object(manifest["clips"])["765"])["m_FloatCurves"])
    private lazy var bestEnd: Double = bestCurves.flatMap{D.objects(D.object($0["curve"])["m_Curve"])}.map{D.number($0["time"])}.max() ?? 0
    private struct Tween {
        var elapsed = 0.0, duration = 0.0, active = false
        mutating func start(_ duration: Double) { elapsed=0;self.duration=duration;active=true }
        mutating func tick(_ dt: Double) -> Double? {
            guard active else { return nil }; elapsed+=dt
            let t=D.clamp(duration>0 ? elapsed/duration:1);if elapsed>=duration{active=false};return 1-(1-t)*(1-t)
        }
    }
    private struct Channel {
        var alpha=0.0, visible=false, fadeIn=Tween(), fadeOut=Tween()
        mutating func show(_ duration:Double,force:Bool=false){fadeOut.active=false;if (!visible||force)&&(!fadeIn.active){visible=true;fadeIn.start(duration)}}
        mutating func hide(_ duration:Double){fadeIn.active=false;if visible && !fadeOut.active{visible=false;fadeOut.start(duration)}}
        mutating func tick(_ dt:Double){if let v=fadeOut.tick(dt){alpha=1-v};if let v=fadeIn.tick(dt){alpha=v}}
    }
    init(assetRoot: URL) throws { manifest=try D.load(assetRoot,"assets/visuals/hud-vfx/manifest.json");settings=D.object(manifest["settings"]);labels=try D.load(assetRoot,"assets/visuals/feedback-labels.json") }
    func reset(){lastTime = -.infinity;currentTime=0;frame=0;queuedFrame=0;pendingScore=nil;pendingMiss=nil;current="";currentKey="";currentText="";currentSpacing = -2;bestStart = -.infinity;feedback=Channel();streak=Channel();feedbackPulse=Tween();streakPulse=Tween();feedbackTimer = -.infinity;streakTimer = -.infinity;prefabs.removeAll();streakText="";streakScale=1;previousCombo=0}
    private func result(_ native:String)->String{switch native{case "perfect":return "PERFECT+";case "great":return "PERFECT";case "good","okay":return "GREAT";default:return "MISS"}}
    private func scoreType(_ name:String)->String{switch name{case "PERFECT+":return "6";case "PERFECT":return "2";case "GREAT":return "3";default:return "1"}}
    private func color(_ name:String)->SIMD4<Double>{D.color(D.object(D.object(manifest["scoreColors"])[scoreType(name)])["text"])}

    func update(time:Double,judgments:[PortraitRhythmVisualJudgment],combo:Int,priorTier:Int,tier:Int,showStreak:Bool,songColor:SIMD4<Double>){
        if time<lastTime{reset()}
        // A paused song clock may be drawn repeatedly. Do not advance the
        // queued-frame selector or apply the first zero-delta tween write.
        if time==lastTime && judgments.isEmpty{return}
        // Queue before Update, as the configured presenter does. Selection occurs
        // only after the following update, and a score takes priority over miss.
        for event in judgments{
            let name=result(event.result)
            let row=D.object(D.object(labels["normal"])[scoreType(name)]),key=D.string(row[event.delta>0 ? "lateTranslation":"earlyTranslation"])
            let text=D.string(D.object(D.object(labels["translations"])[key])["en"])
            let value=Feedback(result:name,key:key.isEmpty ? name:key,text:text.isEmpty ? name:text,spacing:D.number(row["characterSpacing"],-2))
            if name=="MISS"{if pendingMiss==nil&&pendingScore==nil{queuedFrame=frame+1};pendingMiss=value}
            else{if pendingScore==nil{queuedFrame=frame+1};pendingScore=value}
        }
        let fade=D.number(settings["textFadeInTime"],0.4),pulseTime=D.number(settings["textPulseTime"],0.4)
        if !judgments.isEmpty {
            if combo==0 {
                if priorTier>=0 && previousCombo>0 {streak.show(fade);streakText="STREAK LOST";streakColor=D.color(settings["colorForMissStreak"]);streakPulse.start(pulseTime);streakTimer=D.number(settings["missStreakNonActivityHideTime"],0.8)}
                else{streak.hide(fade)}
            } else if tier>=0 {
                streak.show(fade);streakText=showStreak ? "\(combo) STREAK":"";streakColor=songColor;streakPulse.start(pulseTime);streakTimer=D.number(settings["streakNonActivityHideTime"],2)
            } else{streak.hide(fade)}
            previousCombo=combo
        }
        let dt=lastTime.isFinite ? max(0,time-lastTime):0;lastTime=time;currentTime=time;frame+=1
        feedback.tick(dt);streak.tick(dt)
        let pulse=feedbackPulse.tick(dt),streakP=streakPulse.tick(dt),pulseScale=D.number(settings["pulseScale"],1.1)
        if !current.isEmpty{var p=prefabs[currentKey] ?? (1,1);p.alpha=feedback.alpha;if let pulse{p.scale=1+(pulseScale-1)*(1-pulse)};prefabs[currentKey]=p}
        if let streakP{streakScale=1+(pulseScale-1)*(1-streakP)}
        if feedbackTimer>=0{feedbackTimer-=dt;if feedbackTimer<0{feedback.hide(fade)}}
        if streakTimer>=0{streakTimer-=dt;if streakTimer<0{streak.hide(fade)}}
        if frame>queuedFrame,let selected=pendingScore ?? pendingMiss {
            if pendingScore != nil{pendingScore=nil}else{pendingMiss=nil}
            let changed=currentKey != selected.key
            if prefabs[selected.key]==nil{prefabs[selected.key]=(1,1)}
            current=selected.result;currentKey=selected.key;currentText=selected.text;currentSpacing=selected.spacing;feedback.alpha=prefabs[selected.key]!.alpha;feedback.show(fade,force:changed);feedbackPulse.start(pulseTime);feedbackTimer=D.number(settings["feedbackNonActivityHideTime"],1)
            if (settings["scoresTypeForBestAnimation"] as? [Int] ?? []).contains(Int(scoreType(selected.result)) ?? 0){bestStart=time}
        }
    }

    private struct Box {
        var width:Double,height:Double,pivot:SIMD2<Double>,matrix:simd_double3x3,scale:SIMD2<Double>
    }
    private func rect(_ rect:BSEffectJSON,parent:Box,position:SIMD2<Double>?=nil,scale:SIMD2<Double>?=nil)->Box{
        func pair(_ value:Any?)->SIMD2<Double>{let d=D.object(value);return SIMD2(D.number(d["x"]),D.number(d["y"]))}
        let min=pair(rect["m_AnchorMin"]),max=pair(rect["m_AnchorMax"]),pivot=pair(rect["m_Pivot"]),delta=pair(rect["m_SizeDelta"]),pos=position ?? pair(rect["m_AnchoredPosition"])
        let size=SIMD2(parent.width,parent.height)*(max-min)+delta
        let xy=SIMD2(parent.width,parent.height)*(min+(max-min)*pivot-parent.pivot)+pos
        let q=D.object(rect["m_LocalRotation"]),x=D.number(q["x"]),y=D.number(q["y"]),z=D.number(q["z"]),w=D.number(q["w"],1)
        let angle=atan2(2*(w*z+x*y),1-2*(y*y+z*z)),s=scale ?? pair(rect["m_LocalScale"]),c=cos(angle),sn=sin(angle)
        let local=simd_double3x3(columns:(SIMD3(c*s.x,sn*s.x,0),SIMD3(-sn*s.y,c*s.y,0),SIMD3(xy,1)))
        return Box(width:size.x,height:size.y,pivot:pivot,matrix:parent.matrix*local,scale:parent.scale*s)
    }
    private func owner(y:Double)->Box{Box(width:720,height:125.60000610351562,pivot:SIMD2(0.5,0.5),matrix:simd_double3x3(columns:(SIMD3(1,0,0),SIMD3(0,1,0),SIMD3(0,y,1))),scale:.one)}
    private func clip(_ point:SIMD2<Double>,_ viewport:CGSize)->SIMD4<Float>{SIMD4(Float(point.x/360),Float(point.y*2/(Double(viewport.height)/Double(viewport.width)*720)),0,1)}
    private func images(root:BSEffectJSON,viewport:CGSize,y:Double,age:Double?=nil,alpha:Double=1,tint:SIMD4<Double> = .one,rootScale:Double=1)->[PortraitRhythmMetalDraw]{
        let curves=bestCurves
        func animated(_ path:String,_ key:String,_ fallback:Double)->Double{guard let age,let curve=curves.first(where:{D.string($0["path"])==path&&D.string($0["attribute"])==key})else{return fallback};return D.curve(D.objects(D.object(curve["curve"])["m_Curve"]),age)}
        var result:[PortraitRhythmMetalDraw]=[]
        func walk(_ node:BSEffectJSON,_ path:String,_ parent:Box,_ isRoot:Bool=false){
            guard D.flag(node["active"],true) else{return}
            let r=D.component(node,"RectTransform");guard !r.isEmpty else{return}
            let p=D.object(r["m_AnchoredPosition"]),s=D.object(r["m_LocalScale"])
            let position=SIMD2(animated(path,"m_AnchoredPosition.x",D.number(p["x"])),animated(path,"m_AnchoredPosition.y",D.number(p["y"])))
            let scale=SIMD2(D.number(s["x"],1),D.number(s["y"],1))*(isRoot ? rootScale:1)
            let box=rect(r,parent:parent,position:position,scale:scale),image=D.component(node,"Image")
            if !image.isEmpty,D.flag(image["m_Enabled"],true){
                let sprite=D.object(D.object(manifest["sprites"])[String(D.integer(D.object(image["m_Sprite"])["m_PathID"]))])
                let col=D.color(image["m_Color"])*tint*SIMD4(1,1,1,alpha)
                let vertices=[SIMD2<Double>(0,0),SIMD2(1,0),SIMD2(0,1),SIMD2(0,1),SIMD2(1,0),SIMD2(1,1)].map{uv -> PortraitRhythmMetalVertex in
                    let local=(uv-box.pivot)*SIMD2(box.width,box.height),p=box.matrix*SIMD3(local,1)
                    return PortraitRhythmMetalVertex(position:clip(SIMD2(p.x,p.y),viewport),uv:SIMD2<Float>(uv),color:SIMD4<Float>(col))
                }
                let blend:PortraitRhythmMetalBlend=D.integer(D.object(image["m_Material"])["m_PathID"])==43 ? .additive:.alpha
                if !D.texture(sprite).isEmpty {result.append(PortraitRhythmMetalDraw(vertices:vertices,texture:D.texture(sprite),blend:blend,rgbOnly:blend == .additive))}
            }
            for child in D.objects(node["children"]){let name=D.string(child["name"]);walk(child,path.isEmpty ? name:path+"/"+name,box)}
        }
        walk(root,"",owner(y:y),true);return result
    }
    private struct TextGeometry {var vertices:[PortraitRhythmMetalVertex],width:Double}
    private func text(_ label:String,font:BSEffectJSON,size:Double,spacing:Double,color:SIMD4<Double>,box:Box,viewport:CGSize,geometryCenter:Bool=false,bold:Bool=false,fontScale:Double=1,offset:SIMD2<Double> = .zero,baselineOffset:Double=0)->TextGeometry {
        let face=D.object(font["m_FaceInfo"]),padding=D.number(font["m_AtlasPadding"]),glyphScale=size/D.number(face["m_PointSize"],38)*D.number(face["m_Scale"],1)*fontScale,gap=spacing*size*0.01*fontScale
        if glyphTables==nil{
            let glyphMap=Dictionary(uniqueKeysWithValues:D.objects(font["m_GlyphTable"]).map{g->(Int,Glyph) in
                let m=D.object(g["m_Metrics"]),r=D.object(g["m_GlyphRect"])
                return (D.integer(g["m_Index"]),Glyph(advance:D.number(m["m_HorizontalAdvance"]),bearingX:D.number(m["m_HorizontalBearingX"]),bearingY:D.number(m["m_HorizontalBearingY"]),width:D.number(m["m_Width"]),height:D.number(m["m_Height"]),
                    rectX:D.number(r["m_X"]),rectY:D.number(r["m_Y"]),rectWidth:D.number(r["m_Width"]),rectHeight:D.number(r["m_Height"])))}
            )
            let chars=Dictionary(uniqueKeysWithValues:D.objects(font["m_CharacterTable"]).map{(D.integer($0["m_Unicode"]),D.integer($0["m_GlyphIndex"]))})
            glyphTables=(glyphMap,chars)
        }
        let tables=glyphTables!
        let glyphs=label.unicodeScalars.compactMap{tables.chars[Int($0.value)].flatMap{tables.glyphs[$0]}}
        let width=glyphs.reduce(0.0){$0+$1.advance*glyphScale+gap}-(glyphs.isEmpty ? 0:gap)
        let low=glyphs.map{$0.bearingY-$0.height}.min() ?? 0
        let high=glyphs.map{$0.bearingY}.max() ?? 0
        let baseline=(geometryCenter ? -(low+high)*0.5*glyphScale:-D.number(face["m_CapLine"])*0.5*glyphScale)+baselineOffset
        let widthPx=Double(viewport.width),referenceHeight=Double(viewport.height)/widthPx*720,projectionX=2.0/720,projectionY=2/referenceHeight
        let pixelScale=1/hypot(1/(widthPx*projectionX),1/(Double(viewport.height)*projectionY))*abs(glyphScale*box.scale.y)*D.number(D.object(D.object(manifest["fontMaterial"])["floats"])["_GradientScale"],4)
        var cursor = -width/2,vertices:[PortraitRhythmMetalVertex]=[]
        let atlasWidth=D.number(font["m_AtlasWidth"],512),atlasHeight=D.number(font["m_AtlasHeight"],512)
        for glyph in glyphs {
            if glyph.rectWidth>0,glyph.rectHeight>0{
                let left=offset.x+cursor+(glyph.bearingX-padding)*glyphScale,right=left+(glyph.width+padding*2)*glyphScale
                let top=offset.y+baseline+(glyph.bearingY+padding)*glyphScale,bottom=top-(glyph.height+padding*2)*glyphScale
                for uv in [SIMD2<Double>(0,0),SIMD2(1,0),SIMD2(0,1),SIMD2(0,1),SIMD2(1,0),SIMD2(1,1)]{
                    let x=left+(right-left)*uv.x,y=bottom+(top-bottom)*uv.y,p=box.matrix*SIMD3(x,y,1)
                    let u=(glyph.rectX-padding+uv.x*(glyph.rectWidth+padding*2))/atlasWidth,v=(glyph.rectY-padding+uv.y*(glyph.rectHeight+padding*2))/atlasHeight
                    vertices.append(PortraitRhythmMetalVertex(position:clip(SIMD2(p.x,p.y),viewport),uv:SIMD2(Float(u),Float(v)),color:SIMD4<Float>(color),normal:SIMD4(0,0,-1,Float(pixelScale))))
                }
            }
            cursor+=glyph.advance*glyphScale+gap
        }
        return TextGeometry(vertices:vertices,width:width)
    }
    private func textDraw(_ geometry:TextGeometry,bold:Bool=false)->PortraitRhythmMetalDraw{
        let floats=D.object(D.object(manifest["fontMaterial"])["floats"]),weight=D.number(floats[bold ? "_WeightBold":"_WeightNormal"])
        let threshold=0.5-(weight*0.25+D.number(floats["_FaceDilate"]))*D.number(floats["_ScaleRatioA"],0.75)*0.5
        return PortraitRhythmMetalDraw(vertices:geometry.vertices,texture:D.string(manifest["fontAtlas"]),shader:.sdf,blend:.premultiplied,material:SIMD4(0,0,Float(threshold),1))
    }
    func draws(viewport:CGSize,yFraction:Double)->[PortraitRhythmMetalDraw]{
        let y=Double(viewport.height)/Double(viewport.width)*720*(yFraction-0.5),prefab=prefabs[currentKey] ?? (alpha:0,scale:1)
        let root=D.object(manifest["feedbackHierarchy"]),font=self.font
        var draws:[PortraitRhythmMetalDraw]=[]
        if !current.isEmpty,prefab.alpha>0{
            draws+=images(root:root,viewport:viewport,y:y,alpha:prefab.alpha,rootScale:prefab.scale)
            let rootBox=rect(D.component(root,"RectTransform"),parent:owner(y:y),scale:SIMD2(repeating:prefab.scale))
            if let mainNode=D.objects(root["children"]).first(where:{!D.component($0,"TextMeshProUGUI").isEmpty}){
                let def=D.component(mainNode,"TextMeshProUGUI"),size=D.number(def[D.flag(def["m_enableAutoSizing"]) ? "m_fontSizeMax":"m_fontSize"],42),rgba=color(current)*SIMD4(1,1,1,prefab.alpha)
                let main=text(currentText,font:font,size:size,spacing:currentSpacing,color:rgba,box:rootBox,viewport:viewport)
                draws.append(textDraw(main))
                if current=="PERFECT+",let plus=D.objects(mainNode["children"]).first(where:{!D.component($0,"TextMeshProUGUI").isEmpty}){
                    let def=D.component(plus,"TextMeshProUGUI"),face=D.object(font["m_FaceInfo"]),rich=D.string(def["m_text"])
                    let plusSize=rich.range(of:"<size=([0-9.]+)>",options:.regularExpression).flatMap{Double(rich[$0].dropFirst(6).dropLast())} ?? D.number(def["m_fontSize"])
                    let superScale=rich.contains("<sup>") ? D.number(face["m_SuperscriptSize"],0.5):1
                    let baseline=rich.contains("<sup>") ? D.number(face["m_SuperscriptOffset"])*D.number(def["m_fontSize"])/D.number(face["m_PointSize"],38)*D.number(face["m_Scale"],1)*superScale:0
                    var mainBox=rootBox;mainBox.width=main.width
                    let box=rect(D.component(plus,"RectTransform"),parent:mainBox)
                    let geometry=text("+",font:font,size:plusSize,spacing:D.number(def["m_characterSpacing"]),color:rgba,box:box,viewport:viewport,fontScale:superScale,offset:SIMD2(box.width*(0.5-box.pivot.x),box.height*(0.5-box.pivot.y)),baselineOffset:baseline)
                    draws.append(textDraw(geometry))
                }
            }
        }
        let bestAge=currentTime-bestStart,curves=bestCurves,end=bestEnd
        var pulseDraws:[PortraitRhythmMetalDraw]=[]
        if bestAge>=0,bestAge<end{
            let alphaCurve=curves.first{D.string($0["path"]).isEmpty&&D.string($0["attribute"])=="m_Alpha"}
            let alpha=alphaCurve.map{D.curve(D.objects(D.object($0["curve"])["m_Curve"]),bestAge)} ?? 1
            pulseDraws=images(root:D.object(manifest["bestHierarchy"]),viewport:viewport,y:y,age:bestAge,alpha:alpha,tint:color("PERFECT+"))
        }
        if !streakText.isEmpty,streak.alpha>0{
            let def=D.object(D.object(manifest["texts"])["105873"]),ancestor=D.objects(D.object(manifest["textAncestors"])["streak"]).first{D.string($0["name"])=="Streak Info"}
            let parent=rect(D.object(ancestor?["transform"]),parent:owner(y:y),scale:SIMD2(repeating:streakScale)),box=rect(D.component(D.object(manifest["streakHierarchy"]),"RectTransform"),parent:parent)
            let bold=D.integer(def["m_fontStyle"])&1 != 0
            let geometry=text(streakText,font:font,size:D.number(def["m_fontSize"],32),spacing:D.number(def["m_characterSpacing"]),color:streakColor*SIMD4(1,1,1,streak.alpha),box:box,viewport:viewport,geometryCenter:true,bold:bold)
            draws.append(textDraw(geometry,bold:bold))
        }
        return draws+pulseDraws
    }
}
