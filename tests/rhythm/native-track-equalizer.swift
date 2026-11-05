import Foundation

@main struct NativeTrackEqualizerParity {
    static var checks = 0
    struct Failure: Error { let message: String }
    static func close(_ value: Double, _ expected: Double, _ label: String, tolerance: Double = 0.00001) throws {
        checks += 1
        guard value.isFinite, abs(value-expected) <= tolerance else { throw Failure(message:"\(label): native \(value), source \(expected)") }
    }
    static func main() {
        do { try run() }
        catch { FileHandle.standardError.write(Data("Track equalizer parity failed: \(error)\n".utf8)); exit(1) }
    }
    static func run() throws {
        typealias JSON = [String: Any]
        let fixture = try JSONSerialization.jsonObject(with: Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))) as! JSON
        let eq = try PortraitRhythmMetalTrackEqualizer(assetRoot:URL(fileURLWithPath:CommandLine.arguments[2]))
        func number(_ object: JSON, _ key: String) -> Double { (object[key] as! NSNumber).doubleValue }
        for item in fixture["transitions"] as! [JSON] {
            let state = eq.state(time:number(item,"time"),intensity:Int(number(item,"intensity")))
            try close(state.fraction,number(item,"fraction"),"interrupted length tween",tolerance:1e-10)
            try close(state.colorPercent,number(item,"colorPercent"),"interrupted color tween",tolerance:1e-10)
        }
        eq.reset()
        try close(eq.state(time:0,intensity:0).fraction,0,"reset length")
        try close(eq.state(time:0,intensity:0).colorPercent,1,"reset color")
        for item in fixture["meters"] as! [JSON] {
            let actual = eq.samples(item["input"] as! [Double]), expected = item["expected"] as! [Double]
            for i in expected.indices { try close(actual[i],expected[i],"source gain/sample mapping",tolerance:1e-10) }
        }
        for (caseIndex,item) in (fixture["cases"] as! [JSON]).enumerated() {
            let track = try PortraitRhythmTrackProjection(config:fixture["config"] as! JSON,camera:fixture["camera"] as! JSON,
                                                    width:number(item,"width"),height:number(item,"height"))
            let a = item["startColor"] as! [Double], b = item["endColor"] as! [Double]
            let draw = eq.mesh(track:track,samples:item["samples"] as! [Double],
                               startColor:SIMD4(Float(a[0]),Float(a[1]),Float(a[2]),Float(a[3])),
                               endColor:SIMD4(Float(b[0]),Float(b[1]),Float(b[2]),Float(b[3])),fraction:number(item,"fraction"))
            let expected = item["vertices"] as! [[Double]]
            guard draw.vertices.count == expected.count, draw.depthTest, !draw.depthWrite, draw.cullBack,
                  draw.frontFace == .counterClockwise, draw.blend == .alpha else { throw Failure(message:"source topology/render state differs") }
            for (index,pair) in zip(draw.vertices,expected).enumerated() {
                let (vertex,row) = pair
                for i in 0..<4 { try close(Double(vertex.position[i]),row[i],"case\(caseIndex) vertex\(index) clip[\(i)]") }
                for i in 0..<2 { try close(Double(vertex.uv[i]),row[i+4],"source cap UV") }
                for i in 0..<4 { try close(Double(vertex.color[i]),row[i+6],"source color/fade") }
            }
        }
        print("Native track equalizer parity passed: \(checks) source mesh, UV, local fade, sample mapping and interrupted tween checks.")
    }
}
