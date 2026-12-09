import Foundation

/// Source mesh deformation and material inputs, independent of Metal submission.
/// Chart semantics are exclusively the native TuneTown tap/hold contract.
final class PortraitRhythmNativeGeometry {
    private typealias JSON = [String: Any]
    private let rules: JSON
    private let visuals: JSON
    private let camera: JSON
    private let font: JSON
    private let noteVFX: JSON
    private let scoreColors: JSON
    private var meshes: [String: Mesh] = [:]
    private let albedo: String
    private let matcap: String
    private var configuration: PortraitRhythmConfiguration?
    private var notes: [PortraitRhythmChartNote] = []
    private var layouts: [Int: Layout] = [:]
    private var cachedTrack: PortraitRhythmTrackProjection?
    private var cachedTrackDraw: PortraitRhythmMetalDraw?
    private var lastTier = -1
    private var colorFrom = Float(0), colorTo = Float(0), colorStart = -Double.infinity
    private var backgroundFrom = Float(0), backgroundTo = Float(0), backgroundStart = -Double.infinity
    private var seenJudgments = Set<Int>()
    private struct LaneFlash { var note: Int; var color: SIMD4<Float>; var start: Double; var end: Double }
    private var laneFlashes: [Int: LaneFlash] = [:]

    private func tier(for combo: Int) -> Int {
        let rows = Self.object(rules["streakMilestones"])["5"] as? [JSON] ?? []
        return rows.lastIndex { combo >= Int(Self.n($0,"count")) } ?? -1
    }
    func visualIntensity(for combo: Int) -> Int {
        let rows = Self.object(Self.object(rules["background"])["streakVisuals"])["5"] as? [JSON] ?? []
        let index = tier(for:combo)
        return rows.indices.contains(index) ? Int(Self.n(rows[index],"intensity")) : 0
    }

    private struct Mesh {
        var vertices: [[Double]], normals: [[Double]], uv: [[Double]], indices: [Int]
        var minX: Double, rangeX: Double, rangeZ: Double
        init(_ value: JSON, unlit: Bool = false) throws {
            guard let vertices = value["vertices"] as? [[Double]], !vertices.isEmpty,
                  let uv = value["uv"] as? [[Double]], uv.count == vertices.count,
                  let indices = value["indices"] as? [Int], indices.count.isMultiple(of: 3),
                  vertices.allSatisfy({ $0.count >= 3 }),
                  uv.allSatisfy({ $0.count >= 2 }), indices.allSatisfy({ vertices.indices.contains($0) }) else {
                throw PortraitRhythmMetalError.asset("Corrupt configured note mesh")
            }
            let normals = value["normals"] as? [[Double]] ?? (unlit ? Array(repeating: [0,1,0],count:vertices.count) : [])
            guard normals.count == vertices.count, normals.allSatisfy({ $0.count >= 3 }) else {
                throw PortraitRhythmMetalError.asset("Missing configured lit-mesh normals")
            }
            self.vertices = vertices; self.normals = normals; self.uv = uv; self.indices = indices
            minX = vertices.map { $0[0] }.min()!
            rangeX = vertices.map { $0[0] }.max()! - minX
            rangeZ = vertices.map { $0[2] }.max()! - vertices.map { $0[2] }.min()!
            guard rangeX > 0, rangeZ > 0 else { throw PortraitRhythmMetalError.asset("Degenerate configured note mesh") }
        }
    }
    private struct Layout {
        var start: Double, end: Double, rate: Double, worldRate: Double, defaultHeight: Double
        var before = -Double.infinity, after = Double.infinity
    }
    private static func object(_ value: Any?) -> JSON { value as? JSON ?? [:] }
    private static func n(_ value: JSON, _ key: String, _ fallback: Double = 0) -> Double {
        PortraitRhythmAssetJSON.number(value, key, fallback)
    }

    init(assetRoot: URL) throws {
        rules = try PortraitRhythmAssetJSON.load("assets/visuals/rules.json", root: assetRoot)
        visuals = try PortraitRhythmAssetJSON.load("assets/visuals/visual-settings.json", root: assetRoot)
        camera = Self.object(try PortraitRhythmAssetJSON.load("assets/visuals/effects/scene.json", root: assetRoot)["camera"])
        font = try PortraitRhythmAssetJSON.load("assets/visuals/perfect-text.json", root: assetRoot)
        noteVFX = try PortraitRhythmAssetJSON.load("assets/visuals/note-vfx/manifest.json", root: assetRoot)
        scoreColors = Self.object(try PortraitRhythmAssetJSON.load("assets/visuals/hud-vfx/manifest.json", root: assetRoot)["scoreColors"])
        let manifest = try PortraitRhythmAssetJSON.load("assets/visuals/manifest.json", root: assetRoot)
        let textures = Self.object(manifest["textures"])
        guard let albedo = Self.object(textures["TapNote_Texture"])["url"] as? String,
              let matcap = Self.object(textures["MatCap_Flamingo"])["url"] as? String else {
            throw PortraitRhythmMetalError.asset("Missing source note material textures")
        }
        self.albedo = albedo; self.matcap = matcap
        let sourceMeshes = Self.object(manifest["meshes"])
        for name in ["Tap_Note_Standard", "Tap_Note_Hold"] {
            meshes[name] = try Mesh(Self.object(sourceMeshes[name]))
        }
        let hazeMeshes = Self.object(noteVFX["meshes"])
        meshes["LineHaze_Horizontal"] = try Mesh(Self.object(hazeMeshes["617"]), unlit:true)
        meshes["LineHaze_Vertical"] = try Mesh(Self.object(hazeMeshes["618"]), unlit:true)
    }

    func configure(_ configuration: PortraitRhythmConfiguration) throws {
        var ids = Set<Int>()
        guard !configuration.chart.notes.isEmpty, configuration.chart.notes.count <= 20_000 else {
            throw PortraitRhythmMetalError.frame("Chart has no usable notes")
        }
        for note in configuration.chart.notes {
            guard ids.insert(note.id).inserted, (0..<configuration.laneCount).contains(note.lane),
                  note.time.isFinite, note.end.isFinite, note.time >= 0, note.end >= note.time,
                  note.kind == "tap" || note.kind == "hold" else {
                throw PortraitRhythmMetalError.frame("Invalid native tap/hold chart")
            }
        }
        self.configuration = configuration
        notes = configuration.chart.notes.sorted { $0.time == $1.time ? $0.id < $1.id : $0.time < $1.time }
        layouts = [:]; cachedTrack = nil; cachedTrackDraw = nil
        lastTier = -1; colorFrom = 0; colorTo = 0; colorStart = -.infinity
        backgroundFrom = 0; backgroundTo = 0; backgroundStart = -.infinity
        seenJudgments = []; laneFlashes = [:]
    }

    func projection(width: Double, height: Double) throws -> PortraitRhythmTrackProjection {
        guard let configuration else { throw PortraitRhythmMetalError.frame("Renderer is not configured") }
        if let track = cachedTrack, track.width == width, track.height == height { return track }
        let track = try PortraitRhythmTrackProjection(config: Self.object(rules["track"]), camera: camera,
                                               width: width, height: height, laneCount: configuration.laneCount)
        cachedTrack = track; layouts = makeLayouts(track); cachedTrackDraw = trackSurface(track)
        return track
    }

    private func makeLayouts(_ track: PortraitRhythmTrackProjection) -> [Int: Layout] {
        let rate = track.perfectProgress / track.timeToPerfect, worldRate = rate * track.length
        let height = track.laneWidth * track.interactionHeightRatio, half = height / worldRate / 2
        var rows = notes.map { Layout(start: $0.time - half, end: $0.end + ($0.kind == "hold" ? 0 : half),
                                      rate: rate, worldRate: worldRate, defaultHeight: height) }
        var previous: [Int: Int] = [:]
        for i in rows.indices {
            if let p = previous[notes[i].lane], rows[i].start < rows[p].end {
                let border = (rows[i].start + rows[p].end) / 2
                rows[p].after = border; rows[i].before = border
            }
            previous[notes[i].lane] = i
        }
        var i = 0
        while i < notes.count {
            var end = i + 1
            while end < notes.count && notes[end].time == notes[i].time { end += 1 }
            let startTime = rows[i..<end].map { max($0.start, $0.before) }.max()!
            let endTime = rows[i..<end].map { min($0.end, $0.after) }.min()!
            for index in i..<end {
                let half = min(notes[index].time - startTime, endTime - notes[index].time)
                    - track.laneWidth * Self.n(rules, "interactionSpacingLaneWidthFraction", 0.05) * 0.5 / worldRate
                rows[index].start = max(rows[index].start, notes[index].time - half)
                rows[index].end = min(rows[index].end, notes[index].kind == "hold"
                                     ? min(rows[index].end, rows[index].after) : notes[index].time + half)
            }
            i = end
        }
        return Dictionary(uniqueKeysWithValues: zip(notes.map(\.id), rows))
    }

    func background(frame: PortraitRhythmFrame, track: PortraitRhythmTrackProjection) -> [PortraitRhythmMetalDraw] {
        updatePalette(frame)
        guard let configuration else { return [] }
        let bg = Self.object(rules["background"])
        let blend = interpolation(frame.time, backgroundFrom, backgroundTo, backgroundStart, Self.n(bg,"transitionSeconds",0.5))
        let tint = Self.hex(configuration.chart.color)
        let keys = Self.object(bg["defaultGradient"])["colors"] as? [JSON] ?? []
        let defaultTop = Self.hex(keys.first?["color"] as? String ?? "#BAC6CF")
        let defaultBottom = Self.hex(keys.last?["color"] as? String ?? "#363E43")
        let top = defaultTop + (tint - defaultTop) * blend
        var dark = tint * 0.12; dark.w = 1
        let bottom = defaultBottom + (dark - defaultBottom) * blend
        // GradientCore.PopuplateRadialMesh: five horizontal edge subdivisions,
        // floor(height/width*5) vertical subdivisions, byte-quantized vertices.
        let w = track.width, h = track.height, centerY = h * Self.n(rules, "hudCircleCenterYFraction", 0.915)
        let radius = hypot(w / 2, max(centerY, h - centerY)), ny = max(1, Int(h / w * 5))
        var perimeter: [SIMD2<Double>] = [SIMD2(0, h)]
        for i in 1...5 { perimeter.append(SIMD2(w * Double(i) / 5, h)) }
        for i in 1...ny { perimeter.append(SIMD2(w, h - h * Double(i) / Double(ny))) }
        for i in 1...5 { perimeter.append(SIMD2(w - w * Double(i) / 5, 0)) }
        if ny > 1 { for i in 1..<ny { perimeter.append(SIMD2(0, h * Double(i) / Double(ny))) } }
        func vertex(_ p: SIMD2<Double>) -> PortraitRhythmMetalVertex {
            let fraction = Float(min(1, hypot(p.x - w / 2, p.y - centerY) / radius))
            var color = top + (bottom - top) * fraction
            for component in 0..<4 { color[component] = (color[component] * 255).rounded() / 255 }
            return PortraitRhythmMetalVertex(position: SIMD4(Float(p.x / w * 2 - 1), Float(p.y / h * 2 - 1), 0.999, 1), color: color)
        }
        let center = vertex(SIMD2(w / 2, centerY))
        var vertices: [PortraitRhythmMetalVertex] = []
        for index in perimeter.indices {
            vertices.append(contentsOf: [center, vertex(perimeter[index]), vertex(perimeter[(index + 1) % perimeter.count])])
        }
        return [PortraitRhythmMetalDraw(vertices: vertices, blend: .opaque)]
    }

    func trackDraws(frame: PortraitRhythmFrame, track: PortraitRhythmTrackProjection, equalizer: PortraitRhythmMetalDraw? = nil) -> [PortraitRhythmMetalDraw] {
        var result = cachedTrackDraw.map { [$0] } ?? []
        if let equalizer { result.append(equalizer) }
        result.append(contentsOf: laneHighlights(frame: frame, track: track))
        let target = Self.object(visuals["target"]), sprites = Self.object(visuals["targetSprites"])
        let speedWorld = track.length * track.perfectProgress / track.timeToPerfect
        let fractions = Self.object(rules["defaultTargetAreaFractions"])
        let barHeight = Self.n(fractions, "2", 0.3) * Self.n(rules, "hitAreaDefaultTime", 0.7) * speedWorld
            + track.laneWidth * Self.n(target, "perfectZoneExtraHeightFractionOfLaneWidth", 0.12)
        let mix = interpolation(frame.time, colorFrom, colorTo, colorStart, Self.n(rules, "colorTweenSeconds", 0.3))
        var dark = Self.hex(configuration?.chart.color ?? "#766BFF") * 0.12; dark.w = 1
        let bar = SIMD4<Float>(repeating: 1) + (dark - SIMD4<Float>(repeating: 1)) * mix
        let text = Self.hex("#9C9C9C") + (SIMD4<Float>(repeating: 1) - Self.hex("#9C9C9C")) * mix
        result.append(targetSprite(track, width: track.fullWidth * Self.n(target, "indentFractionOfTrackWidth", 0.99),
                                   height: track.laneWidth * track.interactionHeightRatio * Self.n(target, "indentHeightMultipler", 1.05),
                                   definition: Self.object(sprites["PerfectIndentSpriteMesh"])))
        result.append(targetSprite(track, width: track.fullWidth * Self.n(target, "perfectZoneFractionOfTrackWidth", 0.97),
                                   height: barHeight, definition: Self.object(sprites["PerfectBarSpriteMesh"]), tint: bar))
        let textDefinition = Self.object(sprites["PerfectTextSpriteMesh"])
        let rect = textDefinition["rect"] as? [Double] ?? [512, 38]
        let textWidth = track.fullWidth * Self.n(target, "perfectZoneTextFractionOfTrackWidth", 0.7)
        result.append(targetSprite(track, width: textWidth, height: textWidth * rect[1] / rect[0], definition: textDefinition, tint: text))
        result.append(targetText(track, color: text))
        return result
    }

    func noteDraws(frame: PortraitRhythmFrame, track: PortraitRhythmTrackProjection) -> [PortraitRhythmMetalDraw] {
        let states = Dictionary(frame.notes.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        let duration = Self.n(Self.object(rules["hitFeedback"]), "fadeOutTime", 0.3)
        let ease = Int(Self.n(Self.object(rules["hitFeedback"]), "fadeOutEase", 1))
        var result: [PortraitRhythmMetalDraw] = []
        let tint = Self.hex(configuration?.chart.color ?? "#766BFF")
        for note in notes {
            // Sorted notes permit an early exit beyond the configured lookahead.
            if note.time - frame.time > track.timeToPerfect * 1.3 { break }
            let state = states[note.id], finished = state?.state == "hit", holding = state?.state == "holding"
            if state?.state == "missed" { continue }
            if note.end < frame.time - max(duration, 3), !holding { continue }
            let complete = state?.completedAt ?? note.end
            let age = frame.time - complete
            if finished && (age < 0 || age >= duration) { continue }
            guard let layout = layouts[note.id] else { continue }
            let isHold = note.kind == "hold"
            let hitTime = isHold ? state?.hitTime : state?.completedAt
            let started = hitTime.map { frame.time >= $0 } ?? false
            let fadeTime = isHold ? (finished ? state?.completedAt : nil) : state?.completedAt
            let p: Double = fadeTime.map { min(1.0, max(0.0, (frame.time - $0) / duration)) } ?? 0
            let eased: Double
            switch ease {
            case 1: eased = p * p
            case 2: eased = 1 - (1 - p) * (1 - p)
            default: eased = p
            }
            let fade = Float(1 - eased)
            let snap = state?.result == "perfect" || state?.result == "great"
            let head = finished ? (snap ? track.perfectProgress : track.progress(songTime: complete, noteTime: note.time))
                : track.progress(songTime: frame.time, noteTime: note.time)
            let tail = track.progress(songTime: frame.time, noteTime: note.end)
            if head < -0.2 || tail > 1.4 { continue }
            let front = (isHold && (holding || finished) ? track.perfectProgress : head) + (note.time - layout.start) * layout.rate
            let back = isHold ? track.progress(songTime: finished ? complete : frame.time, noteTime: layout.end)
                : head - (layout.end - note.time) * layout.rate
            guard front > back else { continue }
            let name = isHold ? "Tap_Note_Hold" : "Tap_Note_Standard"
            result.append(splineMesh(name, track: track, lane: note.lane, back: back, front: front,
                                     defaultHeight: layout.defaultHeight, color: SIMD4(1, 1, 1, fade), solid: started))
            if !started {
                let sizes = Self.object(Self.object(noteVFX["nativeMeshSizes"])[isHold ? "569" : "563"])
                let hazeHeight = track.laneWidth * 0.8999999761581421 * Self.n(sizes, "y", 0.1892) / Self.n(sizes, "z", 1) * 1.100000023841858
                if isHold {
                    let hazeFront = head + 0.10000000149011612 * track.laneWidth / track.length
                    if hazeFront > tail {
                        result.append(splineMesh("LineHaze_Vertical", track: track, lane: note.lane, back: tail, front: hazeFront,
                                                 defaultHeight: hazeHeight, color: tint, solid: false, haze: true))
                    }
                }
                result.append(splineMesh("LineHaze_Horizontal", track: track, lane: note.lane,
                                         back: head - hazeHeight / track.length / 2, front: head + hazeHeight / track.length / 2,
                                         defaultHeight: hazeHeight, color: tint, solid: false, haze: true))
            }
        }
        return result
    }

    private func splineMesh(_ name: String, track: PortraitRhythmTrackProjection, lane: Int, back: Double, front: Double,
                            defaultHeight: Double, color: SIMD4<Float>, solid: Bool, haze: Bool = false) -> PortraitRhythmMetalDraw {
        guard let mesh = meshes[name] else { return PortraitRhythmMetalDraw(vertices: []) }
        let settings = Self.object(Self.object(visuals["noteMeshes"])[name])
        let areas = settings["dontStretchAreas"] as? [[Double]] ?? []
        let widthScale = Self.n(settings, "widthScale", 0.9)
        let span = (front - back) * track.length, fixed = areas.reduce(0) { $0 + $1[1] - $1[0] }
        let base = min(defaultHeight * mesh.rangeX, span), stretch = (span - base * fixed) / max(1e-6, 1 - fixed)
        func along(_ t: Double) -> Double {
            var position = 0.0, cursor = 0.0
            for area in areas {
                if t < area[0] { return position + (t - cursor) * stretch }
                position += (area[0] - cursor) * stretch
                if t <= area[1] { return position + (t - area[0]) * base }
                position += (area[1] - area[0]) * base; cursor = area[1]
            }
            return position + (t - cursor) * stretch
        }
        let scale = track.laneWidth * widthScale / mesh.rangeZ
        let transformed = mesh.vertices.indices.map { i -> PortraitRhythmMetalVertex in
            let v = mesh.vertices[i], n = mesh.normals[i], uv = mesh.uv[i]
            let progress = front - along((v[0] - mesh.minX) / mesh.rangeX) / track.length
            let sample = track.sample(progress)
            let point = track.point(progress: progress, lane: Double(lane), across: v[2] * scale, up: v[1] * scale)
            return PortraitRhythmMetalVertex(position: track.clip(world: point), uv: SIMD2(Float(uv[0]), Float(uv[1])), color: color,
                normal: SIMD4(Float(n[2]), Float(-n[0] * sample.dy + n[1] * sample.ny),
                              Float(-n[0] * sample.dz + n[1] * sample.nz), track.fade(world: point)))
        }
        let hazeTexture = Self.object(Self.object(noteVFX["textures"])["271"])["url"] as? String
        return PortraitRhythmMetalDraw(vertices: mesh.indices.map { transformed[$0] }, texture: haze ? hazeTexture : albedo,
                                 secondaryTexture: haze ? nil : matcap, shader: haze ? .haze : .matcap,
                                 blend: haze ? .additive : .alpha, depthWrite: !haze, depthTest: !haze,
                                 material: SIMD4(haze ? 2 : 1, solid ? 1 : 0, 0.5, 1))
    }

    private func trackSurface(_ track: PortraitRhythmTrackProjection) -> PortraitRhythmMetalDraw {
        var vertices: [PortraitRhythmMetalVertex] = []
        let rows = track.splineProgress
        for i in 1..<rows.count {
            for lane in 0..<track.laneCount {
                let left = -track.fullWidth / 2 + Double(lane) * track.laneWidth
                let right = left + track.laneWidth
                let coordinates: [(Double, Double, Double)] = [(rows[i-1],left,1.0/3), (rows[i],left,1.0/3), (rows[i-1],right,2.0/3),
                                                               (rows[i-1],right,2.0/3), (rows[i],left,1.0/3), (rows[i],right,2.0/3)]
                for (p, x, u) in coordinates {
                    let t = Float(p < 0.7 ? 1 : (1 - p) / 0.3)
                    let world = track.point(progress: p, across: x)
                    vertices.append(PortraitRhythmMetalVertex(position: track.clip(world: world),
                        uv: SIMD2(Float(u), Float(1-p)), color: SIMD4(0.3294118 + 0.6705882*t, 0.3294118 + 0.6705882*t, 0.3529412 + 0.6470588*t, 1),
                        normal: SIMD4(0,0,1,track.fade(world: world))))
                }
            }
        }
        return PortraitRhythmMetalDraw(vertices: vertices, texture: "assets/game/lanes_3.png")
    }

    private func laneHighlights(frame: PortraitRhythmFrame, track: PortraitRhythmTrackProjection) -> [PortraitRhythmMetalDraw] {
        let states = Dictionary(frame.notes.map { ($0.id,$0) }, uniquingKeysWith: { _,new in new })
        for event in frame.judgments where seenJudgments.insert(event.id).inserted {
            guard (0..<track.laneCount).contains(event.lane), event.result != "miss" else { continue }
            let key = event.result == "perfect" ? "6" : event.result == "great" ? "2" : "3"
            let color = PortraitRhythmAssetJSON.color(Self.object(scoreColors[key])["lane"])
            let end = states[event.noteId]?.state == "holding" ? Double.infinity : event.time + 0.4
            laneFlashes[event.lane] = LaneFlash(note: event.noteId,color: color,start: event.time,end: end)
        }
        let feedback = Self.object(Self.object(noteVFX["laneFeedback"])["normal"])
        let settings = Self.object(feedback["settings"])
        let start = Self.n(settings,"startSplineProgress",0.2), end = Self.n(settings,"endSplineProgress",1)
        var vertices: [PortraitRhythmMetalVertex] = []
        for lane in laneFlashes.keys.sorted() {
            guard var flash = laneFlashes[lane] else { continue }
            if flash.end == .infinity, let state = states[flash.note], state.state != "holding" {
                flash.start = state.completedAt ?? frame.time; flash.end = flash.start + 0.4; laneFlashes[lane] = flash
            }
            guard frame.time >= flash.start, frame.time < flash.end else { continue }
            var color = flash.color
            if flash.end.isFinite { color.w *= Float(1-(frame.time-flash.start)/(flash.end-flash.start)) }
            let rows = track.splineProgress
            for i in 1..<rows.count {
                let a = max(start,rows[i-1]), b = min(end,rows[i])
                if a >= b { continue }
                for (p,u) in [(a,0.0),(b,0.0),(a,1.0),(a,1.0),(b,0.0),(b,1.0)] {
                    let world = track.point(progress:p,lane:Double(lane),across:(u-0.5)*track.laneWidth)
                    vertices.append(PortraitRhythmMetalVertex(position:track.clip(world:world),uv:SIMD2(Float(u),Float((end-p)/(end-start))),
                        color:color,normal:SIMD4(0,0,1,track.fade(world:world))))
                }
            }
        }
        return vertices.isEmpty ? [] : [PortraitRhythmMetalDraw(vertices:vertices,texture:feedback["spriteUrl"] as? String)]
    }

    private func targetSprite(_ track: PortraitRhythmTrackProjection, width: Double, height: Double,
                              definition: JSON, tint: SIMD4<Float>? = nil) -> PortraitRhythmMetalDraw {
        guard let rect = definition["rect"] as? [Double], rect.count == 2,
              let border = definition["border"] as? [Double], border.count == 4 else { return PortraitRhythmMetalDraw(vertices: []) }
        let ppu = 768 / track.fullWidth, p = track.perfectProgress
        let left = min(border[0] / ppu, width / 2), right = min(border[2] / ppu, width / 2)
        let bottom = min(border[1] / ppu, height / 2), top = min(border[3] / ppu, height / 2)
        let xs = [-width/2, -width/2+left, width/2-right, width/2]
        let ys = [p+height/2/track.length, p+(height/2-bottom)/track.length, p-(height/2-top)/track.length, p-height/2/track.length]
        let us = [0, border[0]/rect[0], 1-border[2]/rect[0], 1], vs = [0, border[1]/rect[1], 1-border[3]/rect[1], 1]
        let color = tint ?? PortraitRhythmAssetJSON.color(definition["tint"])
        var vertices: [PortraitRhythmMetalVertex] = []
        for y in 0..<3 { for x in 0..<3 where xs[x+1] > xs[x] && ys[y] > ys[y+1] {
            for (ix, iy) in [(x,y+1),(x,y),(x+1,y+1),(x+1,y+1),(x,y),(x+1,y)] {
                vertices.append(PortraitRhythmMetalVertex(position: track.clip(world: track.point(progress: ys[iy], across: xs[ix])),
                                                    uv: SIMD2(Float(us[ix]),Float(vs[iy])), color: color))
            }
        } }
        return PortraitRhythmMetalDraw(vertices: vertices, texture: definition["url"] as? String)
    }

    private func targetText(_ track: PortraitRhythmTrackProjection, color: SIMD4<Float>) -> PortraitRhythmMetalDraw {
        let face = Self.object(font["face"]), floats = Self.object(font["materialFloats"])
        let fontSize = Self.n(font,"fontSize",4.5) * Self.n(font,"defaultPixelsPerUnit",60) / (768/track.fullWidth)
        let scale = fontSize / Self.n(face,"m_PointSize",46) * 0.1, spacing = Self.n(font,"characterSpacing",85) * fontSize * 0.001
        let characters = font["characters"] as? [JSON] ?? [], allGlyphs = font["glyphs"] as? [JSON] ?? []
        let glyphs = (font["text"] as? String ?? "-PERFECT-").unicodeScalars.compactMap { character -> JSON? in
            guard let index = characters.first(where: { Self.n($0,"m_Unicode") == Double(character.value) })?["m_GlyphIndex"] as? NSNumber else { return nil }
            return allGlyphs.first { Self.n($0,"m_Index") == index.doubleValue }
        }
        let total = glyphs.reduce(0.0) { $0 + Self.n(Self.object($1["m_Metrics"]),"m_HorizontalAdvance") * scale + spacing } - spacing
        var cursor = -total/2
        let anchor = track.sample(track.perfectProgress), padding = Self.n(font,"padding",5)
        let baseline = -(Self.n(face,"m_AscentLine") + Self.n(face,"m_DescentLine"))/2*scale
        let atlasSize = font["atlasSize"] as? [Double] ?? [512,512]
        let q = 1 / tan(Self.n(camera,"fieldOfView",80) * .pi / 360), aspect = track.width/track.height
        var vertices: [PortraitRhythmMetalVertex] = []
        for glyph in glyphs {
            let m = Self.object(glyph["m_Metrics"]), r = Self.object(glyph["m_GlyphRect"])
            let left = cursor + (Self.n(m,"m_HorizontalBearingX")-padding)*scale
            let right = left + (Self.n(m,"m_Width")+padding*2)*scale
            let top = baseline + (Self.n(m,"m_HorizontalBearingY")+padding)*scale
            let bottom = top - (Self.n(m,"m_Height")+padding*2)*scale
            for (x,y,u,v) in [(left,bottom,0.0,0.0),(right,bottom,1.0,0.0),(left,top,0.0,1.0),
                               (left,top,0.0,1.0),(right,bottom,1.0,0.0),(right,top,1.0,1.0)] {
                let world = SIMD3(Float(x),Float(anchor.y-y*anchor.dy),Float(anchor.z-y*anchor.dz)), clip = track.clip(world: world)
                let rawSlope = abs(scale)*Self.n(floats,"_GradientScale",6)
                    / hypot(Double(clip.w)/(track.width*q/aspect),Double(clip.w)/(track.height*q))
                let view = SIMD3<Double>(-Double(world.x),-Double(world.y),-10-Double(world.z))
                let viewLength = sqrt(view.x*view.x+view.y*view.y+view.z*view.z)
                let cosine = abs(anchor.ny*view.y+anchor.nz*view.z)/max(viewLength,1e-9)
                let filter = Self.n(floats,"_PerspectiveFilter",0.875)
                let slope = rawSlope*(1-filter+filter*cosine)
                vertices.append(PortraitRhythmMetalVertex(position: clip,
                    uv: SIMD2(Float((Self.n(r,"m_X")-padding+u*(Self.n(r,"m_Width")+padding*2))/atlasSize[0]),
                              Float((Self.n(r,"m_Y")-padding+v*(Self.n(r,"m_Height")+padding*2))/atlasSize[1])),
                    color: color, normal: SIMD4(0,Float(anchor.ny),Float(anchor.nz),Float(slope))))
            }
            cursor += Self.n(m,"m_HorizontalAdvance")*scale+spacing
        }
        return PortraitRhythmMetalDraw(vertices: vertices, texture: font["atlas"] as? String, shader: .sdf, blend: .premultiplied)
    }

    private func interpolation(_ time: Double, _ from: Float, _ to: Float, _ start: Double, _ duration: Double) -> Float {
        let t = Float(min(1,max(0,(time-start)/max(0.0001,duration))))
        return from+(to-from)*t*t
    }
    private func updatePalette(_ frame: PortraitRhythmFrame) {
        let tier = tier(for:frame.combo)
        guard tier != lastTier else { return }
        // TuneTown supplies one album tint. Combo thresholds select its
        // configured intensity and palette transitions.
        colorFrom = interpolation(frame.time,colorFrom,colorTo,colorStart,Self.n(rules,"colorTweenSeconds",0.3))
        let bg = Self.object(rules["background"])
        let rows = Self.object(bg["streakVisuals"])["5"] as? [JSON] ?? []
        let colorIndex = rows.indices.contains(tier) ? Int(Self.n(rows[tier],"songColorIndex")) : 0
        colorTo = colorIndex > 1 ? 1 : 0; colorStart = frame.time
        let next: Float = visualIntensity(for:frame.combo) >= Int(Self.n(bg,"changeAtIntensity",3)) ? 1 : 0
        if next != backgroundTo {
            backgroundFrom = interpolation(frame.time,backgroundFrom,backgroundTo,backgroundStart,Self.n(bg,"transitionSeconds",0.5))
            backgroundTo = next; backgroundStart = frame.time
        }
        lastTier = tier
    }
    private static func hex(_ value: String) -> SIMD4<Float> {
        let stripped = value.trimmingCharacters(in: CharacterSet(charactersIn:"#"))
        guard stripped.count == 6, let number = UInt32(stripped,radix:16) else { return SIMD4(0.4627,0.4196,1,1) }
        return SIMD4(Float((number>>16)&255)/255,Float((number>>8)&255)/255,Float(number&255)/255,1)
    }
}
