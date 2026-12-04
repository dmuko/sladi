import Foundation
import CoreGraphics

typealias V2 = SIMD2<Double>
typealias RGB = SIMD3<Double>

extension SIMD2 where Scalar == Double {
    @inline(__always) var len: Double { (x * x + y * y).squareRoot() }
    @inline(__always) var lenSq: Double { x * x + y * y }
    var normalized: V2 {
        let l = len
        return l > 1e-12 ? self / l : V2(0, 0)
    }
    /// 90° vastapäivään (auton koordinaatistossa "vasen").
    @inline(__always) var perp: V2 { V2(-y, x) }
    @inline(__always) func rotated(_ a: Double) -> V2 {
        let c = cos(a), s = sin(a)
        return V2(x * c - y * s, x * s + y * c)
    }
    @inline(__always) static func dir(_ a: Double) -> V2 { V2(cos(a), sin(a)) }
    var angle: Double { atan2(y, x) }
    var cg: CGPoint { CGPoint(x: x, y: y) }
}

@inline(__always) func vdot(_ a: V2, _ b: V2) -> Double { a.x * b.x + a.y * b.y }
@inline(__always) func vcross(_ a: V2, _ b: V2) -> Double { a.x * b.y - a.y * b.x }
@inline(__always) func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
@inline(__always) func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) func approach(_ v: Double, _ target: Double, _ step: Double) -> Double {
    v < target ? min(v + step, target) : max(v - step, target)
}

func wrapAngle(_ a: Double) -> Double {
    var x = a.truncatingRemainder(dividingBy: 2 * .pi)
    if x > .pi { x -= 2 * .pi } else if x < -.pi { x += 2 * .pi }
    return x
}

func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = clamp((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)
}

func mixRGB(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { a + (b - a) * t }
func rgb(_ r: Double, _ g: Double, _ b: Double) -> RGB { RGB(r / 255, g / 255, b / 255) }

// MARK: - Satunnaisuus ja kohina

struct RNG {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
}

@inline(__always) func hash2(_ x: Int, _ y: Int, _ seed: Int = 0) -> Double {
    var h = UInt64(bitPattern: Int64(x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 2_147_483_647))
    h = (h ^ (h >> 13)) &* 1_274_126_177
    h ^= h >> 16
    return Double(h & 0xFFFFFF) / Double(0xFFFFFF)
}

func valueNoise(_ x: Double, _ y: Double, seed: Int = 0) -> Double {
    let fx0 = floor(x), fy0 = floor(y)
    let xi = Int(fx0), yi = Int(fy0)
    let fx = x - fx0, fy = y - fy0
    let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
    let a = hash2(xi, yi, seed), b = hash2(xi + 1, yi, seed)
    let c = hash2(xi, yi + 1, seed), d = hash2(xi + 1, yi + 1, seed)
    return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
}

func fbm(_ x: Double, _ y: Double, octaves: Int = 3, seed: Int = 0) -> Double {
    var sum = 0.0, amp = 0.5, f = 1.0, norm = 0.0
    for o in 0..<octaves {
        sum += amp * valueNoise(x * f, y * f, seed: seed + o * 17)
        norm += amp
        amp *= 0.5
        f *= 2
    }
    return sum / norm
}

func formatTime(_ t: Double?) -> String {
    guard let t, t.isFinite else { return "–:––.–––" }
    let m = Int(t / 60)
    let s = t - Double(m) * 60
    return String(format: "%d:%06.3f", m, s)
}
