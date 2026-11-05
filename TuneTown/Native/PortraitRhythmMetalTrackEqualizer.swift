import Foundation

/// TrackEqualizer BuildEqualizerBarData/RefreshVerticesData, using the
/// original four bar families, cap seams, sample mirroring and local fade.
/// Only presentation consumes measured audio; it never changes note timing.
final class PortraitRhythmMetalTrackEqualizer {
    private typealias JSON = [String: Any]
    private let manifest: JSON, scene: JSON, settings: JSON, constants: JSON, definition: JSON
    private let sprite: JSON, texture: String
    private var lastIntensity = 0
    private var fractionFrom = 0.0, fractionTo = 0.0, fractionStart = -Double.infinity
    private var percentFrom = 1.0, percentTo = 1.0, percentStart = -Double.infinity
    private static func object(_ value: Any?) -> JSON { value as? JSON ?? [:] }
    private static func n(_ object: JSON, _ key: String, _ fallback: Double = 0) -> Double { PortraitRhythmAssetJSON.number(object,key,fallback) }
    private static func vector(_ value: Any?) -> [Double] { (value as? [NSNumber])?.map(\.doubleValue) ?? [] }
    private static func clamp(_ value: Double) -> Double { min(1,max(0,value)) }

    init(assetRoot: URL) throws {
        manifest = try PortraitRhythmAssetJSON.load("assets/visuals/track-equalizer/manifest.json",root: assetRoot)
        scene = try PortraitRhythmAssetJSON.load("assets/visuals/visualizer/scene.json",root: assetRoot)
        settings = Self.object(manifest["settings"]); constants = Self.object(manifest["constants"])
        definition = Self.object(manifest["definition"]); sprite = Self.object(manifest["sprite"])
        let material = Self.object(Self.object(manifest["materials"])[manifest["material"] as? String ?? ""])
        let binding = Self.object(Self.object(material["textures"])["_MainTex"])
        let texture = Self.object(Self.object(manifest["textures"])[binding["texture"] as? String ?? ""])
        guard let url = texture["url"] as? String, Self.vector(sprite["rect"]).count == 2,
              Self.vector(sprite["border"]).count == 4, Self.vector(sprite["outerUV"]).count == 4,
              Self.vector(sprite["innerUV"]).count == 4, Self.n(constants,"barsPerTrack") > 0 else {
            throw PortraitRhythmMetalError.asset("Invalid configured track equalizer")
        }
        self.texture = url
        reset()
    }
    func reset() {
        lastIntensity = 0; fractionFrom = 0; fractionTo = 0; fractionStart = -.infinity
        percentFrom = Self.n(definition,"DefaultColorIntensity",1); percentTo = percentFrom; percentStart = -.infinity
    }
    private func tween(_ time: Double, _ from: Double, _ to: Double, _ start: Double) -> Double {
        from + (to-from) * Self.clamp((time-start)/Self.n(constants,"fractionTweenSeconds",0.5))
    }
    /// This state transition is public internally so fixtures can compare the
    /// original interrupted Linear tween independently from mesh generation.
    func state(time: Double, intensity: Int) -> (fraction: Double, colorPercent: Double) {
        if intensity != lastIntensity {
            let current = tween(time,fractionFrom,fractionTo,fractionStart)
            var target = current
            for row in definition["equalizerLengthsForVisualIntensity"] as? [JSON] ?? [] where Self.n(row,"VisualIntensity") <= Double(intensity) {
                target = Self.n(row,"TrackEqualizerLength")
            }
            if target != current { fractionFrom = current; fractionTo = target; fractionStart = time }
            let percent = intensity >= Int(Self.n(definition,"IntensityLevelForChange",3))
                ? Self.n(definition,"ColorIntensityAtLevelForChange") : Self.n(definition,"DefaultColorIntensity",1)
            if percent != percentTo {
                percentFrom = tween(time,percentFrom,percentTo,percentStart); percentTo = percent; percentStart = time
            }
            lastIntensity = intensity
        }
        return (tween(time,fractionFrom,fractionTo,fractionStart),tween(time,percentFrom,percentTo,percentStart))
    }
    func samples(_ meters: [Double]) -> [Double] {
        let entries = scene["eqEntries"] as? [JSON] ?? []
        let sorted = entries.enumerated().sorted { Self.n($0.element,"order") < Self.n($1.element,"order") }
        let total = sorted.reduce(0.0) { $0 + Self.n($1.element,"amountOfEQ") }
        let count = Int(Self.n(settings,"numRealSamples",32))
        guard !meters.isEmpty, total > 0, count > 0 else { return Array(repeating:0,count:max(0,count)) }
        var position = 0.0, centers: [(Double,Double)] = []
        for entry in sorted {
            let begin = position; position += Self.n(entry.element,"amountOfEQ")/total
            centers.append(((begin+position)/2,entry.offset < meters.count ? meters[entry.offset] : 0))
        }
        centers.insert((0,centers[0].1),at:0); centers.append((1,centers.last!.1))
        let keys = Self.object(scene["gainToEQMap"])["keys"] as? [JSON] ?? []
        return (0..<count).map { i in
            let x = (Double(i)+0.5)/Double(count), j = centers.firstIndex { $0.0 >= x } ?? centers.count-1
            let a = centers[max(0,j-1)], b = centers[j], value = a.1+(b.1-a.1)*(a.0 == b.0 ? 0 : (x-a.0)/(b.0-a.0))
            return keys.isEmpty ? value : PortraitRhythmTrackProjection.curve(keys,at:value)
        }
    }
    func draw(time: Double, intensity: Int, meters: [Double], baseColor: SIMD4<Float>, darkColor: SIMD4<Float>, track: PortraitRhythmTrackProjection) -> PortraitRhythmMetalDraw {
        let state = state(time:time,intensity:intensity), color = PortraitRhythmAssetJSON.color(settings["offTrackColor"])
        return mesh(track:track,samples:samples(meters),startColor:color+(darkColor-color)*Float(state.colorPercent),
                    endColor:color+(baseColor-color)*Float(state.colorPercent),fraction:state.fraction)
    }
    func mesh(track: PortraitRhythmTrackProjection, samples: [Double], startColor: SIMD4<Float>, endColor: SIMD4<Float>, fraction: Double) -> PortraitRhythmMetalDraw {
        let rect = Self.vector(sprite["rect"]), border = Self.vector(sprite["border"])
        let outer = Self.vector(sprite["outerUV"]), inner = Self.vector(sprite["innerUV"])
        let referenceA = track.sample(1), referenceB = track.sample(Self.n(constants,"capReferenceProgress"))
        let width = hypot(referenceB.y-referenceA.y,referenceB.z-referenceA.z), naturalHeight = width*rect[1]/rect[0]
        let bottom = naturalHeight*border[1]/rect[1], top = naturalHeight*border[3]/rect[1], zero = bottom+top
        let half = track.fullWidth/2, gap = track.laneWidth*Self.n(settings,"edgeGapInLaneWidths")
        let innerHeight = max(zero,track.laneWidth*Self.n(settings,"maxInnerBarHeightInLaneWidths"))
        let outerHeight = max(zero,track.laneWidth*Self.n(settings,"maxOuterBarHeightInLaneWidths"))
        let uvs = [SIMD2(outer[0],outer[3]),SIMD2(outer[0],inner[3]),SIMD2(outer[0],inner[1]),SIMD2(outer[0],outer[1]),
                   SIMD2(outer[2],outer[1]),SIMD2(outer[2],inner[1]),SIMD2(outer[2],inner[3]),SIMD2(outer[2],outer[3])]
        let indices = [0,1,7,1,6,7,1,2,6,2,5,6,2,3,5,3,4,5]
        let fadeEnd = 1-fraction, fadeStart = max(fadeEnd+Self.n(constants,"fadeSpanProgress"),0)
        let fadeA = track.sample(fadeStart), fadeB = track.sample(fadeEnd), minimum = Self.n(constants,"fadeMinimum",0.0001)
        let fadeY = max(fadeB.y-fadeA.y,minimum), fadeZ = max(fadeB.z-fadeA.z,minimum)
        let innerColor = PortraitRhythmAssetJSON.color(settings["innerColor"]), count = Int(Self.n(settings,"numRealSamples",32))
        var result: [PortraitRhythmMetalVertex] = []; result.reserveCapacity(Int(Self.n(constants,"barsPerTrack"))*72)
        func endpoints(_ progress: Double, _ family: Int) -> (begin: SIMD3<Double>, direction: SIMD3<Double>, height: Double) {
            let p = track.sample(progress), point = SIMD3(0,p.y,p.z), right = family < 2
            if family.isMultiple(of:2) { return (point+SIMD3(right ? half-gap : -half+gap,0,0),SIMD3(right ? -1:1,0,0),innerHeight) }
            let angle = (right ? -1.0:1.0)*Self.n(settings,"offTrackAngle") * .pi/180
            let rotated = SIMD3(cos(angle),p.dz*sin(angle),-p.dy*sin(angle))
            let direction = rotated * (right ? 1.0:-1.0)
            return (point+SIMD3(right ? half:-half,0,0)+direction*gap,direction,outerHeight)
        }
        for station in 0..<Int(Self.n(constants,"barsPerTrack")) {
            let start = Double(station)*Self.n(constants,"barProgressStep")+1, end = start+Self.n(constants,"barProgressStep")
            let padding = (start-end)*Self.n(constants,"barGapFraction")/2, aProgress = start-padding, bProgress = end+padding
            let index = (station/count).isMultiple(of:2) ? station%count : count-1-station%count
            let sample = index < samples.count ? samples[index] : 0
            let ca = startColor+(endColor-startColor)*Float(1-aProgress), cb = startColor+(endColor-startColor)*Float(1-bProgress)
            for family in 0..<4 {
                let a = endpoints(aProgress,family), b = endpoints(bProgress,family), extent = bottom+(a.height-zero)*sample
                let points = [0,bottom,extent,extent+top].map { a.begin+a.direction*$0 }
                    + [extent+top,extent,bottom,0].map { b.begin+b.direction*$0 }
                let vertices = points.enumerated().map { index, world -> PortraitRhythmMetalVertex in
                    var color = family.isMultiple(of:2) ? innerColor : (index<4 ? ca:cb)
                    color.w *= Float(1-Self.clamp(max((world.y-fadeA.y)/fadeY,(world.z-fadeA.z)/fadeZ)))
                    return PortraitRhythmMetalVertex(position:track.clip(world:SIMD3<Float>(world)),uv:SIMD2<Float>(uvs[index]),color:color)
                }
                for triangle in stride(from:0,to:indices.count,by:3) {
                    let reverse = family == 1 || family == 2
                    result += [vertices[indices[triangle]],vertices[indices[triangle+(reverse ? 2:1)]],vertices[indices[triangle+(reverse ? 1:2)]]]
                }
            }
        }
        return PortraitRhythmMetalDraw(vertices:result,texture:texture,depthTest:true,cullBack:true,frontFace:.counterClockwise)
    }
}
