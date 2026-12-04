import Foundation

enum ThemeKind: Int {
    case summer, harbor, ice
}

struct OilSpec {
    var fraction: Double  // sijainti kierroksella 0...1
    var lat: Double       // sivuttaissiirto keskilinjasta (+ = vasen)
    var radius: Double
}

struct TrackSpec {
    var id: String
    var name: String
    var blurb: String
    var theme: ThemeKind
    var points: [V2]
    var width: Double = 12
    var runoff: Double = 8
    var oil: [OilSpec] = []
    /// Harjoittelukenttä: asfalttialueen puolikkaat mitat (keskipiste origossa). Seiniä ei ole;
    /// `points` on silloin vain maalattu ohjauslenkki tekoälyä ja lähtöpaikkaa varten.
    var pad: V2? = nil
}

struct OilSpot {
    var pos: V2
    var radius: Double
    var phase: Double

    /// < 1 lammikon sisällä. Reuna on epäsäännöllinen.
    @inline(__always) func factor(_ p: V2) -> Double {
        let d = p - pos
        let dl2 = d.lenSq
        if dl2 > radius * radius * 2.2 { return 9 }
        let a = atan2(d.y, d.x)
        let r = radius * (1 + 0.22 * sin(3 * a + phase) + 0.12 * sin(5 * a + phase * 1.7))
        return dl2.squareRoot() / r
    }
}

struct TrackHit {
    var seg: Int
    var s: Double
    var lat: Double
    var dist: Double
    var closest: V2
}

/// Rata: keskilinja tasavälein (≈1 m), sekä hakuruudukko lähimmän segmentin löytämiseen.
/// Kaikki pinta- ja seinäkyselyt perustuvat etäisyyteen keskilinjasta.
final class Track: World {
    let spec: TrackSpec
    let pts: [V2]
    let tans: [V2]
    let curv: [Double]
    let curbL: [Bool]
    let curbR: [Bool]
    let N: Int
    let ds: Double
    let length: Double
    let halfWidth: Double
    let wallDist: Double
    let barrierWidth = 1.3
    let curbWidth = 1.1
    let road: Surface
    let runoffSurface: Surface
    let oil: [OilSpot]

    let gridOrigin: V2
    let cell = 0.5
    let gw: Int
    let gh: Int
    let grid: [Int32]
    let coverR: Double
    let wallMin: V2
    let wallMax: V2

    /// Harjoittelukentän asfaltin puolikkaat mitat, kulmapyöristys ja ympäröivä alue.
    /// Kentällä `wallMin…wallMax` on maailman raja, jonka yli auto siirtyy vastakkaiselle reunalle.
    let pad: V2?
    static let padCorner = 18.0
    static let padEdge = 1.2
    static let padMargin = 30.0
    var isPad: Bool { pad != nil }

    init(_ spec: TrackSpec) {
        self.spec = spec
        halfWidth = spec.width / 2
        wallDist = halfWidth + spec.runoff
        switch spec.theme {
        case .summer: road = .asphalt; runoffSurface = .grass
        case .harbor: road = .asphalt; runoffSurface = .concrete
        case .ice: road = .packedSnow; runoffSurface = .deepSnow
        }

        // 1) Catmull–Rom (centripetaalinen) tiheänä näytteenä
        let P = spec.points
        let n = P.count
        var dense: [V2] = []
        for i in 0..<n {
            let p0 = P[(i - 1 + n) % n], p1 = P[i], p2 = P[(i + 1) % n], p3 = P[(i + 2) % n]
            for k in 0..<60 { dense.append(Track.catmullRom(p0, p1, p2, p3, Double(k) / 60)) }
        }
        // 2) Uudelleennäytteistys tasaisin kaarenpituuksin
        var cum = [0.0]
        for i in 1...dense.count {
            cum.append(cum[i - 1] + (dense[i % dense.count] - dense[i - 1]).len)
        }
        let total = cum[cum.count - 1]
        let N = max(16, Int(total.rounded()))
        let ds = total / Double(N)
        var pts: [V2] = []
        pts.reserveCapacity(N)
        var j = 0
        for k in 0..<N {
            let target = Double(k) * ds
            while cum[j + 1] < target { j += 1 }
            let t = (target - cum[j]) / max(1e-9, cum[j + 1] - cum[j])
            pts.append(dense[j] + (dense[(j + 1) % dense.count] - dense[j]) * t)
        }
        self.N = N
        self.ds = ds
        self.length = total
        self.pts = pts

        var tans = [V2](repeating: .zero, count: N)
        for i in 0..<N { tans[i] = (pts[(i + 1) % N] - pts[(i - 1 + N) % N]).normalized }
        self.tans = tans

        var raw = [Double](repeating: 0, count: N)
        for i in 0..<N {
            raw[i] = vcross(tans[(i - 1 + N) % N], tans[(i + 1) % N]) / (2 * ds)
        }
        var curv = [Double](repeating: 0, count: N)
        for i in 0..<N {
            var sum = 0.0
            for o in -4...4 { sum += raw[(i + o + N) % N] }
            curv[i] = sum / 9
        }
        self.curv = curv

        // Reunakivet: kaarteen sisäreunalle tiukoissa, molemmille hyvin tiukoissa
        var cl = [Bool](repeating: false, count: N), cr = cl
        for i in 0..<N {
            let k = curv[i]
            if k > 1 / 55 || k < -1 / 32 { cl[i] = true }
            if k < -1 / 55 || k > 1 / 32 { cr[i] = true }
        }
        var dl = cl, dr = cr
        for i in 0..<N where cl[i] || cr[i] {
            for o in -6...6 {
                let q = (i + o + N) % N
                if cl[i] { dl[q] = true }
                if cr[i] { dr[q] = true }
            }
        }
        curbL = dl
        curbR = dr

        // Hakuruudukko
        let coverR = wallDist + barrierWidth + 7
        self.coverR = coverR
        var mn = V2(Double.infinity, Double.infinity), mx = -mn
        for p in pts { mn = pointwiseMin(mn, p); mx = pointwiseMax(mx, p) }
        pad = spec.pad
        if let pad = spec.pad {
            let e = pad + V2(Track.padMargin, Track.padMargin)
            wallMin = -e
            wallMax = e
        } else {
            wallMin = mn - V2(wallDist + barrierWidth, wallDist + barrierWidth)
            wallMax = mx + V2(wallDist + barrierWidth, wallDist + barrierWidth)
        }
        let gOrigin = mn - V2(coverR + 1, coverR + 1)
        let gw = Int(ceil((mx.x - mn.x + 2 * coverR + 2) / cell))
        let gh = Int(ceil((mx.y - mn.y + 2 * coverR + 2) / cell))
        var grid = [Int32](repeating: -1, count: gw * gh)
        var best = [Float](repeating: .infinity, count: gw * gh)
        let r2 = coverR * coverR
        for i in 0..<N {
            let a = pts[i], b = pts[(i + 1) % N]
            let lo = pointwiseMin(a, b) - V2(coverR, coverR)
            let hi = pointwiseMax(a, b) + V2(coverR, coverR)
            let x0 = max(0, Int((lo.x - gOrigin.x) / cell)), x1 = min(gw - 1, Int((hi.x - gOrigin.x) / cell))
            let y0 = max(0, Int((lo.y - gOrigin.y) / cell)), y1 = min(gh - 1, Int((hi.y - gOrigin.y) / cell))
            if x0 > x1 || y0 > y1 { continue }
            let ab = b - a
            let abl2 = max(ab.lenSq, 1e-9)
            for cy in y0...y1 {
                let py = gOrigin.y + (Double(cy) + 0.5) * cell
                for cx in x0...x1 {
                    let p = V2(gOrigin.x + (Double(cx) + 0.5) * cell, py)
                    let t = clamp(vdot(p - a, ab) / abl2, 0.0, 1.0)
                    let d2 = (p - (a + ab * t)).lenSq
                    if d2 < r2 {
                        let idx = cy * gw + cx
                        if Float(d2) < best[idx] { best[idx] = Float(d2); grid[idx] = Int32(i) }
                    }
                }
            }
        }
        self.gridOrigin = gOrigin
        self.gw = gw
        self.gh = gh
        self.grid = grid

        // Öljylammikot
        var spots: [OilSpot] = []
        for (k, o) in spec.oil.enumerated() {
            let s = o.fraction * total
            let i = Int(s / ds) % N
            let p = pts[i] + tans[i].perp * o.lat
            spots.append(OilSpot(pos: p, radius: o.radius, phase: Double(k) * 1.9 + 0.4))
        }
        oil = spots
    }

    static func catmullRom(_ p0: V2, _ p1: V2, _ p2: V2, _ p3: V2, _ u: Double) -> V2 {
        let t0 = 0.0
        let t1 = t0 + max(1e-4, (p1 - p0).len.squareRoot())
        let t2 = t1 + max(1e-4, (p2 - p1).len.squareRoot())
        let t3 = t2 + max(1e-4, (p3 - p2).len.squareRoot())
        let t = t1 + (t2 - t1) * u
        let a1 = p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
        let a2 = p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
        let a3 = p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
        let b1 = a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
        let b2 = a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
        return b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1))
    }

    // MARK: Kyselyt

    @inline(__always) func query(_ p: V2) -> TrackHit? {
        let cx = Int(floor((p.x - gridOrigin.x) / cell))
        let cy = Int(floor((p.y - gridOrigin.y) / cell))
        guard cx >= 0, cy >= 0, cx < gw, cy < gh else { return nil }
        let k = Int(grid[cy * gw + cx])
        guard k >= 0 else { return nil }
        var bestD2 = Double.infinity
        var bj = k, bt = 0.0
        var bc = V2.zero
        for o in -3...3 {
            let j = (k + o + N) % N
            let a = pts[j]
            let ab = pts[(j + 1) % N] - a
            let t = clamp(vdot(p - a, ab) / max(ab.lenSq, 1e-9), 0.0, 1.0)
            let c = a + ab * t
            let d2 = (p - c).lenSq
            if d2 < bestD2 { bestD2 = d2; bj = j; bt = t; bc = c }
        }
        let a = pts[bj]
        let ab = pts[(bj + 1) % N] - a
        let d = bestD2.squareRoot()
        let side: Double = vcross(ab, p - a) >= 0 ? 1 : -1
        return TrackHit(seg: bj, s: (Double(bj) + bt) * ds, lat: side * d, dist: d, closest: bc)
    }

    @inline(__always) func curbAt(_ h: TrackHit) -> Bool {
        h.lat > 0 ? curbL[h.seg] : curbR[h.seg]
    }

    @inline(__always) func oilFactor(_ p: V2) -> Double {
        var f = 9.0
        for o in oil { f = min(f, o.factor(p)) }
        return f
    }

    func surface(at p: V2) -> Surface {
        if isPad {
            let e = padEdgeDist(p)
            if e <= 0 { return road }
            return e <= Track.padEdge ? .concrete : runoffSurface
        }
        guard let h = query(p) else { return .wall }
        if h.dist <= halfWidth {
            if !oil.isEmpty && oilFactor(p) < 1 { return .oil }
            return road
        }
        if h.dist <= halfWidth + curbWidth && curbAt(h) { return .curb }
        if h.dist <= wallDist + 0.5 { return runoffSurface }
        return .wall
    }

    func wallContact(_ p: V2) -> (normal: V2, depth: Double)? {
        if isPad { return nil }
        guard let h = query(p) else { return nil }
        let pen = h.dist - wallDist
        guard pen > 0, h.dist > 1e-6 else { return nil }
        return ((h.closest - p) / h.dist, pen)
    }

    // MARK: Harjoittelukenttä

    /// Etumerkillinen etäisyys asfaltin reunasta (negatiivinen kentän sisällä).
    func padEdgeDist(_ p: V2) -> Double {
        guard let pad else { return 0 }
        let r = Track.padCorner
        let qx = abs(p.x) - (pad.x - r), qy = abs(p.y) - (pad.y - r)
        let outside = V2(max(qx, 0), max(qy, 0)).len
        return outside + min(max(qx, qy), 0) - r
    }

    /// Kentän pinnalla (asfaltti tai reunabetoni) – driftipisteet kertyvät vain täällä.
    func onPad(_ p: V2) -> Bool { padEdgeDist(p) <= Track.padEdge }

    /// Siirtymä, joka tuo maailman rajan ylittäneen pisteen vastakkaiselta reunalta takaisin.
    func wrapOffset(_ p: V2) -> V2? {
        guard isPad else { return nil }
        let span = wallMax - wallMin
        var o = V2.zero
        if p.x < wallMin.x { o.x = span.x } else if p.x > wallMax.x { o.x = -span.x }
        if p.y < wallMin.y { o.y = span.y } else if p.y > wallMax.y { o.y = -span.y }
        return o.x == 0 && o.y == 0 ? nil : o
    }

    // MARK: Keskilinjan apufunktiot

    private func idx(_ s: Double) -> (Int, Double) {
        var u = (s / ds).truncatingRemainder(dividingBy: Double(N))
        if u < 0 { u += Double(N) }
        let i = Int(u) % N
        return (i, u - floor(u))
    }

    func point(atS s: Double) -> V2 {
        let (i, t) = idx(s)
        return pts[i] + (pts[(i + 1) % N] - pts[i]) * t
    }

    func tangent(atS s: Double) -> V2 {
        let (i, t) = idx(s)
        return (tans[i] * (1 - t) + tans[(i + 1) % N] * t).normalized
    }

    func curvature(atS s: Double) -> Double {
        let (i, t) = idx(s)
        return lerp(curv[i], curv[(i + 1) % N], t)
    }

    func startPose(offset: Double = 5) -> (V2, Double) {
        (point(atS: offset), tangent(atS: offset).angle)
    }

    var center: V2 { (wallMin + wallMax) * 0.5 }
}
