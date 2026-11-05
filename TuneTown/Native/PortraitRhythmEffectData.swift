import Foundation
import simd

// The serialized animation curves are data, never executable scripts. Shared by the
// native sprite, UI and particle samplers; all clocks are calibrated song time.
typealias BSEffectJSON = [String: Any]

enum BSEffectData {
    static func object(_ value: Any?) -> BSEffectJSON { value as? BSEffectJSON ?? [:] }
    static func objects(_ value: Any?) -> [BSEffectJSON] { value as? [BSEffectJSON] ?? [] }
    static func number(_ value: Any?, _ fallback: Double = 0) -> Double { (value as? NSNumber)?.doubleValue ?? fallback }
    static func integer(_ value: Any?, _ fallback: Int = 0) -> Int { (value as? NSNumber)?.intValue ?? fallback }
    static func flag(_ value: Any?, _ fallback: Bool = false) -> Bool { (value as? NSNumber)?.boolValue ?? fallback }
    static func string(_ value: Any?) -> String { value as? String ?? "" }
    static func array(_ value: Any?) -> [Double] { (value as? [NSNumber])?.map(\.doubleValue) ?? [] }
    static func vector(_ value: Any?, _ fallback: SIMD3<Double> = .zero) -> SIMD3<Double> {
        let a = array(value)
        if a.count >= 3 { return SIMD3(a[0], a[1], a[2]) }
        let o = object(value)
        return o.isEmpty ? fallback : SIMD3(number(o["x"]), number(o["y"]), number(o["z"]))
    }
    static func color(_ value: Any?, _ fallback: SIMD4<Double> = .one) -> SIMD4<Double> {
        let a = array(value)
        if a.count >= 3 { return SIMD4(a[0], a[1], a[2], a.count > 3 ? a[3] : 1) }
        let o = object(value)
        return o.isEmpty ? fallback : SIMD4(number(o["r"], 1), number(o["g"], 1), number(o["b"], 1), number(o["a"], 1))
    }
    static func hex(_ value: String) -> SIMD4<Double> {
        let h = value.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard h.count == 6, let n = UInt32(h, radix: 16) else { return .one }
        return SIMD4(Double((n >> 16) & 255) / 255, Double((n >> 8) & 255) / 255, Double(n & 255) / 255, 1)
    }
    static func load(_ root: URL, _ path: String) throws -> BSEffectJSON {
        let value = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent(path)))
        guard let object = value as? BSEffectJSON else { throw CocoaError(.fileReadCorruptFile) }
        return object
    }
    static func texture(_ sprite: BSEffectJSON) -> String { string(sprite["url"]).replacingOccurrences(of: ".webp", with: ".png") }
    static func component(_ node: BSEffectJSON, _ type: String) -> BSEffectJSON {
        object(objects(node["components"]).first { string($0["class"]) == type || string($0["type"]) == type }?["data"])
    }
    static func clamp(_ x: Double, _ lower: Double = 0, _ upper: Double = 1) -> Double { min(upper, max(lower, x)) }
    static func mix<T: SIMD>(_ a: T, _ b: T, _ t: T.Scalar) -> T where T.Scalar: BinaryFloatingPoint { a + (b - a) * t }
    static func curve(_ keys: [BSEffectJSON], _ time: Double, component: String? = nil) -> Double {
        guard let first = keys.first, let last = keys.last else { return 0 }
        func value(_ key: BSEffectJSON, _ name: String, _ fallback: Double = 0) -> Double {
            component.map { number(object(key[name])[$0], fallback) } ?? number(key[name], fallback)
        }
        if time <= number(first["time"]) { return value(first, "value") }
        if time >= number(last["time"]) { return value(last, "value") }
        guard let j = keys.firstIndex(where: { number($0["time"]) > time }), j > 0 else { return value(last, "value") }
        let a = keys[j - 1], b = keys[j], dt = number(b["time"]) - number(a["time"])
        let av = value(a, "value"), bv = value(b, "value"), slopeA = value(a, "outSlope", .infinity), slopeB = value(b, "inSlope", .infinity)
        guard slopeA.isFinite, slopeB.isFinite, dt > 0 else { return av }
        let t = (time - number(a["time"])) / dt
        if integer(a["weightedMode"]) & 2 != 0 || integer(b["weightedMode"]) & 1 != 0 {
            let wa = integer(a["weightedMode"]) & 2 != 0 ? value(a, "outWeight", 1 / 3) : 1 / 3
            let wb = integer(b["weightedMode"]) & 1 != 0 ? value(b, "inWeight", 1 / 3) : 1 / 3
            func bezier(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ t: Double) -> Double {
                let u = 1 - t
                return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
            }
            var lo = 0.0, hi = 1.0
            for _ in 0..<28 { let mid = (lo + hi) / 2; if bezier(0, wa, 1 - wb, 1, mid) < t { lo = mid } else { hi = mid } }
            return bezier(av, av + slopeA * dt * wa, bv - slopeB * dt * wb, bv, (lo + hi) / 2)
        }
        return (2*t*t*t - 3*t*t + 1)*av + (t*t*t - 2*t*t + t)*dt*slopeA + (-2*t*t*t + 3*t*t)*bv + (t*t*t - t*t)*dt*slopeB
    }
    static func minMax(_ value: Any?, _ time: Double = 0, _ random: Double = 0.5) -> Double {
        let c = object(value), scalar = number(c["scalar"])
        switch integer(c["minMaxState"]) {
        case 1: return number(c["scalar"], 1) * curve(objects(object(c["maxCurve"])["m_Curve"]), time)
        case 2:
            let a = curve(objects(object(c["minCurve"])["m_Curve"]), time), b = curve(objects(object(c["maxCurve"])["m_Curve"]), time)
            return number(c["scalar"], 1) * (a + (b - a) * random)
        case 3: let a = number(c["minScalar"]); return a + (scalar - a) * random
        default: return scalar
        }
    }
    static func gradient(_ value: Any?, _ time: Double = 0, _ random: Double = 0.5) -> SIMD4<Double> {
        let g = object(value)
        guard !g.isEmpty else { return .one }
        func evaluate(_ data: BSEffectJSON, _ time: Double) -> SIMD4<Double> {
            var result = SIMD4<Double>.one
            for channel in 0..<4 {
                let alpha = channel == 3, count = integer(data[alpha ? "m_NumAlphaKeys" : "m_NumColorKeys"])
                guard count > 0 else { continue }
                let keys = (0..<count).map { i in (number(data[(alpha ? "atime" : "ctime") + String(i)]) / 65535, color(data["key" + String(i)])[channel]) }.sorted { $0.0 < $1.0 }
                if time <= keys[0].0 { result[channel] = keys[0].1 }
                else if time >= keys[count-1].0 { result[channel] = keys[count-1].1 }
                else if let j = keys.firstIndex(where: { $0.0 > time }), j > 0 {
                    let a = keys[j-1], b = keys[j]
                    result[channel] = integer(data["m_Mode"]) == 1 ? a.1 : a.1 + (b.1-a.1)*(time-a.0)/(b.0-a.0)
                }
            }
            return result
        }
        switch integer(g["minMaxState"]) {
        case 1: return evaluate(object(g["maxGradient"]), time)
        case 2: return mix(color(g["minColor"]), color(g["maxColor"]), random)
        case 3: return mix(evaluate(object(g["minGradient"]), time), evaluate(object(g["maxGradient"]), time), random)
        case 4: return evaluate(object(g["maxGradient"]), random)
        default: return color(g["maxColor"])
        }
    }
    static func integral(_ value: Any?, _ time: Double, _ random: Double) -> Double {
        let c=object(value)
        guard !c.isEmpty,time>0 else{return 0}
        let state=integer(c["minMaxState"])
        if state==0||state==3{return minMax(c,0,random)*time}
        let minKeys=objects(object(c["minCurve"])["m_Curve"]),maxKeys=objects(object(c["maxCurve"])["m_Curve"])
        if (minKeys+maxKeys).contains(where:{integer($0["weightedMode"]) != 0}){
            let n=24,h=time/Double(n);var sum=minMax(c,0,random)+minMax(c,time,random)
            for i in 1..<n{sum+=Double(i%2==0 ? 2:4)*minMax(c,Double(i)*h,random)}
            return sum*h/3
        }
        func exact(_ keys:[BSEffectJSON])->Double{
            guard let first=keys.first,let last=keys.last else{return 0}
            var sum=number(first["value"])*min(time,max(0,number(first["time"])))
            for i in 1..<keys.count {
                let a=keys[i-1],b=keys[i],dt=number(b["time"])-number(a["time"])
                if time<=number(a["time"]){break}
                guard dt>0 else{continue}
                let u=clamp((time-number(a["time"]))/dt),av=number(a["value"]),bv=number(b["value"])
                if a["outSlope"] is NSNull || b["inSlope"] is NSNull{sum+=av*dt*u;continue}
                let aa=2*av-2*bv+dt*(number(a["outSlope"])+number(b["inSlope"])),bb = -3*av+3*bv-dt*(2*number(a["outSlope"])+number(b["inSlope"])),cc=dt*number(a["outSlope"])
                sum+=dt*(aa*pow(u,4)/4+bb*pow(u,3)/3+cc*u*u/2+av*u)
            }
            if time>number(last["time"]){sum+=number(last["value"])*(time-max(0,number(last["time"])))}
            return sum
        }
        let b=exact(maxKeys),a=exact(minKeys)
        return number(c["scalar"],1)*(state==2 ? a+(b-a)*random:b)
    }
    static func compose(_ position: SIMD3<Double>, _ rotation: SIMD4<Double>, _ scale: SIMD3<Double>) -> simd_double4x4 {
        let q = simd_quatd(vector: simd_length_squared(rotation) > 0 ? simd_normalize(rotation) : SIMD4(0,0,0,1))
        var m = simd_double4x4(q)
        m.columns.0 *= scale.x; m.columns.1 *= scale.y; m.columns.2 *= scale.z
        m.columns.3 = SIMD4(position, 1)
        return m
    }
    static func compose(_ node: BSEffectJSON) -> simd_double4x4 {
        compose(vector(node["position"]), color(node["rotation"], SIMD4(0,0,0,1)), vector(node["scale"], .one))
    }
    static func euler(_ v: SIMD3<Double>) -> SIMD4<Double> {
        let x=v.x/2, y=v.y/2, z=v.z/2
        return SIMD4(sin(x)*cos(y)*cos(z)+cos(x)*sin(y)*sin(z), cos(x)*sin(y)*cos(z)-sin(x)*cos(y)*sin(z), cos(x)*cos(y)*sin(z)-sin(x)*sin(y)*cos(z), cos(x)*cos(y)*cos(z)+sin(x)*sin(y)*sin(z))
    }
    static func point(_ matrix: simd_double4x4, _ point: SIMD3<Double>, w: Double = 1) -> SIMD3<Double> {
        let p = matrix * SIMD4(point, w); return SIMD3(p.x, p.y, p.z)
    }
    static func scales(_ matrix: simd_double4x4) -> SIMD3<Double> {
        SIMD3(simd_length(SIMD3(matrix.columns.0.x,matrix.columns.0.y,matrix.columns.0.z)), simd_length(SIMD3(matrix.columns.1.x,matrix.columns.1.y,matrix.columns.1.z)), simd_length(SIMD3(matrix.columns.2.x,matrix.columns.2.y,matrix.columns.2.z)))
    }
}
