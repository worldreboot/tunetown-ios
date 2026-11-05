import Foundation

@main
struct NativeWaveParity {
    static func main() throws {
        let root = URL(fileURLWithPath:CommandLine.arguments[2])
        let fixture = try JSONSerialization.jsonObject(with:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))) as! [String:Any]
        let waves = try PortraitRhythmMetalWaves(assetRoot:root)
        var checks = 0
        func assertEqual(_ actual: Double, _ expected: Double, _ label: String) {
            checks += 1
            precondition(actual.isFinite && abs(actual-expected) <= 0.00004*max(1,abs(expected)), "\(label): \(actual) != \(expected)")
        }
        precondition(MemoryLayout<PortraitRhythmMetalVertex>.stride == 64)
        precondition(MemoryLayout<PortraitRhythmMetalWaveUniforms>.stride == 192)
        precondition(MemoryLayout<PortraitRhythmMetalWaveUniforms>.offset(of:\.scroll) == 128)
        precondition(MemoryLayout<PortraitRhythmMetalWaveUniforms>.offset(of:\.camera) == 176)
        for item in fixture["cases"] as! [[String:Any]] {
            let width = item["width"] as! Double, height = item["height"] as! Double, time = item["time"] as! Double
            let draw = waves.draw(time:time,viewport:CGSize(width:width,height:height))
            precondition(draw.shader == .waves && draw.blend == .addOne && draw.depthWrite && draw.depthTest && draw.cullBack)
            precondition(draw.frontFace == .counterClockwise)
            let expected = item["vertices"] as! [[String:[Double]]]
            precondition(expected.count == draw.vertices.count)
            for (i,vertex) in draw.vertices.enumerated() {
                for j in 0..<4 {
                    assertEqual(Double(vertex.position[j]),expected[i]["clip"]![j],"clip")
                    assertEqual(Double(vertex.normal[j]),expected[i]["neighbors"]![j],"neighbor UV")
                    assertEqual(Double(vertex.color[j]),expected[i]["original"]![j],"object coordinate")
                }
                for j in 0..<2 { assertEqual(Double(vertex.uv[j]),expected[i]["uv"]![j],"UV0") }
            }
            let uniforms=item["uniforms"] as! [String:[Double]]
            let object=[draw.wave.object0,draw.wave.object1,draw.wave.object2,draw.wave.object3]
            let inverse=[draw.wave.inverse0,draw.wave.inverse1,draw.wave.inverse2,draw.wave.inverse3]
            for i in 0..<16 {
                assertEqual(Double(object[i/4][i%4]),uniforms["objectToWorld"]![i],"object matrix")
                assertEqual(Double(inverse[i/4][i%4]),uniforms["worldToObject"]![i],"inverse matrix")
            }
            for j in 0..<4 {
                assertEqual(Double(draw.material[j]),uniforms["material"]![j],"material")
                assertEqual(Double(draw.wave.scroll[j]),uniforms["scroll"]![j],"scroll")
                assertEqual(Double(draw.wave.fresnel[j]),uniforms["fresnel"]![j],"fresnel")
                assertEqual(Double(draw.wave.albedo[j]),uniforms["albedo"]![j],"albedo")
                assertEqual(Double(draw.wave.camera[j]),uniforms["camera"]![j],"camera")
            }
        }
        print("Native Swift LowPolyWaves: \(checks) original mesh, camera, neighbor UV, material and ABI checks passed.")
    }
}
