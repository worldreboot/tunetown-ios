import Foundation

@main struct NativeMeshParity {
    static func main() throws {
        typealias JSON = [String: Any]
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let fixture = try JSONSerialization.jsonObject(with: data) as! JSON
        let geometry = try PortraitRhythmNativeGeometry(assetRoot: URL(fileURLWithPath: CommandLine.arguments[2]))
        func number(_ object: JSON, _ key: String) -> Double { (object[key] as! NSNumber).doubleValue }
        func optional(_ object: JSON, _ key: String) -> Double? { (object[key] as? NSNumber)?.doubleValue }
        let notes = (fixture["notes"] as! [JSON]).map { n in PortraitRhythmChartNote(id: Int(number(n,"id")), lane: Int(number(n,"lane")),
            time: number(n,"time"), end: number(n,"end"), kind: n["kind"] as! String) }
        var checked = 0
        func close(_ value: Double, _ expected: Double, _ label: String, tolerance: Double = 0.00006) {
            precondition(value.isFinite && abs(value-expected) <= tolerance, "\(label): native=\(value), reference=\(expected)")
            checked += 1
        }
        for (index, sample) in (fixture["cases"] as! [JSON]).enumerated() {
            try geometry.configure(PortraitRhythmConfiguration(generation:index, chart:PortraitRhythmChart(notes:notes,bpm:120,color:"#7390FF",title:"Mesh test",artist:"",duration:5)))
            let track = try geometry.projection(width:number(sample,"width"),height:number(sample,"height"))
            let states = (sample["states"] as! [JSON]).map { n in PortraitRhythmNoteState(id:Int(number(n,"id")),state:n["state"] as! String,
                hitTime:optional(n,"hitTime"),completedAt:optional(n,"completedAt"),result:n["result"] as? String) }
            let frame = PortraitRhythmFrame(generation:index,sequence:1,time:number(sample,"time"),state:"running",countdownText:nil,
                score:0,combo:0,maxCombo:0,accuracy:100,notes:states,judgments:[],held:[],eq:Array(repeating:0,count:8))
            let bodies = geometry.noteDraws(frame:frame,track:track).filter { $0.shader == .matcap }
            let expected = sample["expected"] as! [JSON]
            precondition(bodies.count == expected.count, "case \(index): body count differs")
            for (body, reference) in zip(bodies,expected) {
                let vertices = reference["vertices"] as! [JSON]
                precondition(body.vertices.count == vertices.count, "Source topology changed")
                close(Double(body.material.y),number(reference,"solid"),"Solid override")
                for (vertex, values) in zip(body.vertices,vertices) {
                    let clip = values["clip"] as! [Double], uv = values["uv"] as! [Double], normal = values["normal"] as! [Double]
                    for i in 0..<4 { close(Double(vertex.position[i]),clip[i],"case \(index) clip[\(i)]") }
                    for i in 0..<2 { close(Double(vertex.uv[i]),uv[i],"Source UV") }
                    for i in 0..<3 { close(Double(vertex.normal[i]),normal[i],"Spline normal") }
                    close(Double(vertex.color.w),number(reference,"alpha"),"Configured hit fade")
                }
            }
        }
        print("Native Swift note meshes: \(checked) source deformation/material scalar checks passed across 12 tap/hold frames.")
    }
}
