import Foundation
import CoreGraphics

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func makeContext(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
              space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func cgColor(_ c: RGB, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: c.x, green: c.y, blue: c.z, alpha: a)
}

// MARK: - Rata

struct TrackImage {
    let image: CGImage
    let origin: V2   // maailmakoordinaatti kuvan vasemmalle alakulmalle
    let size: V2     // metreinä
}

enum TrackArt {
    struct Palette {
        var road: RGB
        var line: RGB
        var curbA: RGB
        var curbB: RGB
        var runoff: RGB
        var barrierA: RGB
        var barrierB: RGB
        var outside: RGB
        var oil = rgb(18, 16, 20)
    }

    static func palette(_ t: ThemeKind) -> Palette {
        switch t {
        case .summer:
            return Palette(road: rgb(84, 86, 90), line: rgb(236, 236, 228), curbA: rgb(205, 40, 34), curbB: rgb(242, 242, 238),
                           runoff: rgb(82, 146, 60), barrierA: rgb(38, 38, 40), barrierB: rgb(214, 44, 40), outside: rgb(58, 112, 46))
        case .harbor:
            return Palette(road: rgb(70, 72, 78), line: rgb(240, 214, 60), curbA: rgb(232, 190, 40), curbB: rgb(34, 34, 36),
                           runoff: rgb(152, 152, 146), barrierA: rgb(182, 182, 176), barrierB: rgb(150, 150, 146), outside: rgb(118, 118, 114))
        case .ice:
            return Palette(road: rgb(206, 216, 228), line: rgb(160, 180, 210), curbA: rgb(60, 120, 210), curbB: rgb(244, 246, 252),
                           runoff: rgb(238, 243, 250), barrierA: rgb(250, 252, 255), barrierB: rgb(222, 232, 246), outside: rgb(232, 238, 246))
        }
    }

    static func render(_ t: Track, ppm: Double) -> TrackImage {
        if t.isPad { return renderPad(t, ppm: ppm) }
        let margin = 32.0
        let bmin = t.wallMin - V2(margin, margin)
        let bmax = t.wallMax + V2(margin, margin)
        let W = Int(ceil((bmax.x - bmin.x) * ppm))
        let H = Int(ceil((bmax.y - bmin.y) * ppm))
        let ctx = makeContext(W, H)
        let buf = ctx.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
        let pal = palette(t.spec.theme)
        let theme = t.spec.theme
        let hw = t.halfWidth, wd = t.wallDist, bw = t.barrierWidth

        func outside(_ p: V2, _ h: TrackHit?) -> RGB {
            let n = fbm(p.x * 0.06, p.y * 0.06, octaves: 3, seed: 7)
            let g = hash2(Int(p.x * ppm), Int(p.y * ppm), 3)
            switch theme {
            case .summer:
                return pal.outside * (0.80 + 0.32 * n + 0.05 * g)
            case .harbor:
                if let h, h.dist < t.coverR - 0.6 {
                    var c = pal.outside * (0.9 + 0.12 * n + 0.05 * g)
                    if h.dist > t.coverR - 1.6 { c = rgb(80, 80, 78) * (0.95 + 0.05 * g) }  // laiturin reuna
                    let jx = abs(p.x.truncatingRemainder(dividingBy: 7)), jy = abs(p.y.truncatingRemainder(dividingBy: 7))
                    if jx < 0.06 || jy < 0.06 { c *= 0.85 }
                    return c
                }
                let w = fbm(p.x * 0.15 + 3, p.y * 0.4, octaves: 3, seed: 11)
                return rgb(28, 74, 112) * (0.85 + 0.3 * w + 0.03 * g)
            case .ice:
                return pal.outside * (0.95 + 0.07 * n + 0.02 * g)
            }
        }

        func shade(_ p: V2) -> RGB {
            guard let h = t.query(p) else { return outside(p, nil) }
            let d = h.dist
            let grain = hash2(Int(floor(p.x * ppm)), Int(floor(p.y * ppm)), 1)
            if d <= hw {
                let n = fbm(p.x * 0.25, p.y * 0.25, octaves: 3, seed: 2)
                var c = pal.road * (0.92 + 0.14 * n + 0.06 * (grain - 0.5))
                if theme == .ice {
                    // kovettuneet ajourat
                    let rut = exp(-pow((abs(h.lat) - 2.2) / 0.9, 2)) * 0.07
                    c *= 1 - rut
                } else if d > hw - 0.55 && d < hw - 0.25 {
                    c = pal.line * (0.95 + 0.05 * grain)
                }
                // lähtö/maaliviiva (ruudukko)
                if h.s < 1.6 && h.seg < 3 {
                    let cell = (Int(floor(h.s / 0.4)) + Int(floor((h.lat + 100) / 0.4))) % 2
                    c = cell == 0 ? rgb(245, 245, 245) : rgb(25, 25, 25)
                }
                // lähtöruudut
                let gs = t.length - h.s
                if gs > 4 && gs < 30 {
                    let row = (gs - 4).truncatingRemainder(dividingBy: 9)
                    if row < 0.25 && abs(h.lat) > 0.8 && abs(h.lat) < 3.6 { c = pal.line }
                }
                if !t.oil.isEmpty {
                    let f = t.oilFactor(p)
                    if f < 1.08 {
                        let k = smoothstep(1.08, 0.94, f)
                        var o = pal.oil * (0.9 + 0.2 * grain)
                        let sheen = 0.5 + 0.5 * sin(f * 14 + p.x * 0.7)
                        o += RGB(0.10, 0.05, 0.14) * sheen * smoothstep(0.55, 0.95, f)
                        c = mixRGB(c, o, k * 0.92)
                    }
                }
                return c
            }
            if d <= hw + t.curbWidth && t.curbAt(h) {
                let stripe = Int(floor(h.s / 1.6)) % 2
                var c = stripe == 0 ? pal.curbA : pal.curbB
                c *= 0.92 + 0.08 * grain
                if d > hw + t.curbWidth - 0.15 { c *= 0.75 }
                return c
            }
            if d <= wd {
                let n = fbm(p.x * 0.12, p.y * 0.12, octaves: 3, seed: 5)
                var c = pal.runoff * (0.88 + 0.2 * n + 0.06 * (grain - 0.5))
                if theme == .summer {
                    // leikkuuraidat
                    if Int(floor(h.s / 7)) % 2 == 0 { c *= 1.06 }
                } else if theme == .harbor {
                    let jx = abs(p.x.truncatingRemainder(dividingBy: 6)), jy = abs(p.y.truncatingRemainder(dividingBy: 6))
                    if jx < 0.05 || jy < 0.05 { c *= 0.82 }
                }
                if d > wd - 1.3 { c *= lerp(1, 0.75, (d - (wd - 1.3)) / 1.3) }  // seinän varjo
                return c
            }
            if d <= wd + bw {
                let u = (d - wd) / bw
                switch theme {
                case .summer:
                    // pohja; renkaat piirretään päälle CoreGraphicsillä
                    return rgb(52, 58, 44) * (0.85 + 0.2 * grain) * (1 - 0.25 * u)
                case .harbor:
                    let blk = Int(floor(h.s / 3))
                    var c = blk % 2 == 0 ? pal.barrierA : pal.barrierB
                    if abs(h.s.truncatingRemainder(dividingBy: 3)) < 0.12 { c = rgb(60, 60, 58) }
                    // keltamusta varoitusraita päällä
                    if u > 0.35 && u < 0.65 {
                        let hz = Int(floor((h.s + u * 1.2) / 0.6)) % 2
                        c = hz == 0 ? rgb(230, 186, 36) : rgb(32, 32, 34)
                    }
                    return c * (0.85 + 0.25 * (1 - abs(u - 0.4)) * 0.6)
                case .ice:
                    let n = fbm(p.x * 0.4, p.y * 0.4, octaves: 2, seed: 9)
                    let shadeU = 1 - pow(u - 0.3, 2) * 0.6
                    return mixRGB(pal.barrierB, pal.barrierA, n) * shadeU
                }
            }
            return outside(p, h)
        }

        DispatchQueue.concurrentPerform(iterations: H) { row in
            let wy = bmax.y - (Double(row) + 0.5) / ppm
            var o = row * W * 4
            for col in 0..<W {
                let wx = bmin.x + (Double(col) + 0.5) / ppm
                let c = shade(V2(wx, wy))
                buf[o] = UInt8(clamp(c.x, 0, 1) * 255)
                buf[o + 1] = UInt8(clamp(c.y, 0, 1) * 255)
                buf[o + 2] = UInt8(clamp(c.z, 0, 1) * 255)
                buf[o + 3] = 255
                o += 4
            }
        }

        // Koristeet CoreGraphicsillä
        ctx.saveGState()
        ctx.scaleBy(x: ppm, y: ppm)
        ctx.translateBy(x: -bmin.x, y: -bmin.y)
        if theme == .summer { drawTireWall(ctx, t) }
        if theme != .harbor { drawTrees(ctx, t, bmin: bmin, bmax: bmax) } else { drawBollards(ctx, t) }
        drawGrandstand(ctx, t)
        ctx.restoreGState()

        return TrackImage(image: ctx.makeImage()!, origin: bmin, size: bmax - bmin)
    }

    private static func isClear(_ t: Track, _ p: V2, extra: Double) -> Bool {
        if t.isPad {
            // Kentällä koristeet vain maailman rajan ulkopuolelle, jonne autolla ei pääse.
            let out = max(t.wallMin.x - p.x, p.x - t.wallMax.x, t.wallMin.y - p.y, p.y - t.wallMax.y)
            return out > extra - 1.5
        }
        guard let h = t.query(p) else { return true }
        return h.dist > t.wallDist + t.barrierWidth + extra
    }

    private static func drawTrees(_ ctx: CGContext, _ t: Track, bmin: V2, bmax: V2) {
        var rng = RNG(1234 + UInt64(t.spec.points.count))
        let area = (bmax.x - bmin.x) * (bmax.y - bmin.y)
        let count = Int(area / 260)
        let ice = t.spec.theme == .ice
        var trees: [(V2, Double)] = []
        for _ in 0..<count {
            let p = V2(rng.range(bmin.x, bmax.x), rng.range(bmin.y, bmax.y))
            let r = rng.range(1.6, 3.6)
            if isClear(t, p, extra: r + 1.5) { trees.append((p, r)) }
        }
        // varjot ensin
        for (p, r) in trees {
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.28))
            ctx.fillEllipse(in: CGRect(x: p.x - r + 0.9, y: p.y - r - 0.9, width: 2 * r, height: 2 * r))
        }
        for (i, (p, r)) in trees.enumerated() {
            var c: RGB = ice ? rgb(34, 72, 56) : rgb(40, 96, 36)
            c *= 0.8 + 0.4 * hash2(i, 7)
            if ice {
                // kuusi: tähtimäinen latvus
                let spikes = 7
                let path = CGMutablePath()
                for k in 0..<(spikes * 2) {
                    let a = Double(k) * .pi / Double(spikes) + Double(i)
                    let rr = k % 2 == 0 ? r : r * 0.62
                    let q = p + V2.dir(a) * rr
                    if k == 0 { path.move(to: q.cg) } else { path.addLine(to: q.cg) }
                }
                path.closeSubpath()
                ctx.setFillColor(cgColor(c))
                ctx.addPath(path); ctx.fillPath()
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.55))
                ctx.fillEllipse(in: CGRect(x: p.x - r * 0.55, y: p.y - r * 0.1, width: r * 0.8, height: r * 0.6))
            } else {
                ctx.setFillColor(cgColor(c))
                ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.setFillColor(cgColor(c * 1.3, 0.6))
                ctx.fillEllipse(in: CGRect(x: p.x - r * 0.7, y: p.y - r * 0.1, width: r * 1.1, height: r * 0.95))
            }
        }
    }

    /// Rengasvalli: renkaat seinälinjalla tasavälein (mitattuna seinän omaa kaarta pitkin).
    private static func drawTireWall(_ ctx: CGContext, _ t: Track) {
        let off = t.wallDist + t.barrierWidth * 0.5
        let r = t.barrierWidth * 0.42
        for side in [-1.0, 1.0] {
            var prev: V2?
            var acc = 0.0
            var n = 0
            var s = 0.0
            while s < t.length {
                let p = t.point(atS: s) + t.tangent(atS: s).perp * side * off
                if let q = prev { acc += (p - q).len }
                prev = p
                s += 0.1
                guard acc >= r * 2 else { continue }
                acc = 0
                n += 1
                // ohitetaan kohdat, joissa toinen radan osa on lähempänä (yhdistyneet alueet)
                guard let h = t.query(p), abs(h.dist - off) < 0.3 else { continue }
                ctx.setFillColor(CGColor(gray: 0, alpha: 0.35))
                ctx.fillEllipse(in: CGRect(x: p.x - r + 0.15, y: p.y - r - 0.2, width: 2 * r, height: 2 * r))
                let band = (n / 5) % 2 == 0
                ctx.setFillColor(band ? cgColor(rgb(214, 44, 40)) : cgColor(rgb(236, 236, 232)))
                ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.setFillColor(CGColor(gray: 0.1, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: p.x - r * 0.62, y: p.y - r * 0.62, width: r * 1.24, height: r * 1.24))
                ctx.setFillColor(CGColor(gray: 0.03, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: p.x - r * 0.3, y: p.y - r * 0.3, width: r * 0.6, height: r * 0.6))
            }
        }
    }

    private static func drawBollards(_ ctx: CGContext, _ t: Track) {
        var s = 0.0
        while s < t.length {
            for side in [-1.0, 1.0] {
                let p = t.point(atS: s) + t.tangent(atS: s).perp * side * (t.coverR - 1.1)
                if let h = t.query(p), abs(h.dist - (t.coverR - 1.1)) < 0.6 {
                    ctx.setFillColor(CGColor(gray: 0.12, alpha: 1))
                    ctx.fillEllipse(in: CGRect(x: p.x - 0.35, y: p.y - 0.35, width: 0.7, height: 0.7))
                }
            }
            s += 14
        }
    }

    private static func drawGrandstand(_ ctx: CGContext, _ t: Track) {
        let s0 = 26.0
        let tan = t.tangent(atS: s0)
        let nrm = tan.perp
        let depth = 9.0, len = 46.0
        for side in [1.0, -1.0] {
            let off = t.wallDist + t.barrierWidth + 2 + depth / 2
            let c = t.point(atS: s0) + nrm * side * off
            var ok = true
            for u in stride(from: -0.5, through: 0.5, by: 0.125) {
                for v in [-0.5, 0.0, 0.5] {
                    let p = c + tan * (u * len) + nrm * (v * depth)
                    if !isClear(t, p, extra: 0.8) { ok = false }
                }
            }
            guard ok else { continue }
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y)
            ctx.rotate(by: tan.angle + (side < 0 ? .pi : 0))
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.3))
            ctx.fill(CGRect(x: -len / 2 + 0.8, y: -depth / 2 - 0.8, width: len, height: depth))
            ctx.setFillColor(CGColor(srgbRed: 0.42, green: 0.42, blue: 0.46, alpha: 1))
            ctx.fill(CGRect(x: -len / 2, y: -depth / 2, width: len, height: depth))
            var rng = RNG(77)
            // katsomorivit ja yleisö
            var y = -depth / 2 + 0.6
            var row = 0
            while y < depth / 2 - 0.8 {
                ctx.setFillColor(CGColor(gray: row % 2 == 0 ? 0.55 : 0.5, alpha: 1))
                ctx.fill(CGRect(x: -len / 2 + 0.3, y: y, width: len - 0.6, height: 0.9))
                var x = -len / 2 + 0.7
                while x < len / 2 - 0.7 {
                    if rng.unit() < 0.8 {
                        let hue = rng.unit()
                        let col = RGB(0.5 + 0.5 * sin(hue * 6.28), 0.5 + 0.5 * sin(hue * 6.28 + 2.1), 0.5 + 0.5 * sin(hue * 6.28 + 4.2))
                        ctx.setFillColor(cgColor(col * 0.9))
                        ctx.fillEllipse(in: CGRect(x: x - 0.3, y: y + 0.12, width: 0.6, height: 0.6))
                    }
                    x += 0.75
                }
                y += 1.15
                row += 1
            }
            // katto-osa
            ctx.setFillColor(CGColor(srgbRed: 0.75, green: 0.18, blue: 0.16, alpha: 1))
            ctx.fill(CGRect(x: -len / 2, y: depth / 2 - 1.2, width: len, height: 1.2))
            ctx.restoreGState()
            break
        }
    }

    // MARK: Harjoittelukenttä

    /// Kentän maalaukset: rinkulat (keskipiste, säde) ja pujottelumerkit. Pelkkää maalia, ei esteitä.
    static let padRings: [(V2, Double)] = [(V2(-21, 0), 21), (V2(21, 0), 21), (V2(-118, 80), 20), (V2(118, 80), 20)]
    static let padCones: [V2] = padRings.map { $0.0 } + stride(from: -96.0, through: 96, by: 16).map { V2($0, -85) }

    static func renderPad(_ t: Track, ppm: Double) -> TrackImage {
        let margin = 32.0
        let bmin = t.wallMin - V2(margin, margin)
        let bmax = t.wallMax + V2(margin, margin)
        let W = Int(ceil((bmax.x - bmin.x) * ppm))
        let H = Int(ceil((bmax.y - bmin.y) * ppm))
        let ctx = makeContext(W, H)
        let buf = ctx.data!.bindMemory(to: UInt8.self, capacity: W * H * 4)
        let pal = palette(t.spec.theme)
        let paintWhite = rgb(232, 232, 226)
        let paintYellow = rgb(236, 196, 52)
        let paintOrange = rgb(238, 110, 30)

        func paint(_ c: RGB, _ col: RGB, _ p: V2, _ amount: Double) -> RGB {
            let wear = fbm(p.x * 0.9, p.y * 0.9, octaves: 2, seed: 21)
            return mixRGB(c, col, amount * (0.95 - 0.35 * smoothstep(0.45, 0.8, wear)))
        }

        func shade(_ p: V2) -> RGB {
            let grain = hash2(Int(floor(p.x * ppm)), Int(floor(p.y * ppm)), 1)
            let e = t.padEdgeDist(p)
            if e <= 0 {
                let n = fbm(p.x * 0.25, p.y * 0.25, octaves: 3, seed: 2)
                let big = fbm(p.x * 0.018, p.y * 0.018, octaves: 3, seed: 17)
                var c = pal.road * (0.9 + 0.14 * n + 0.08 * (big - 0.5) + 0.06 * (grain - 0.5))
                // paikkauslaikut
                if fbm(p.x * 0.035 + 40, p.y * 0.035, octaves: 2, seed: 13) > 0.72 { c *= 0.94 }
                // saumat 25 m välein
                let jx = abs(p.x.truncatingRemainder(dividingBy: 25)), jy = abs(p.y.truncatingRemainder(dividingBy: 25))
                if jx < 0.07 || jy < 0.07 { c *= 0.78 }
                // vanhat kumijäljet rinkuloiden kohdalla
                for (cp, r) in padRings {
                    let d = (p - cp).len
                    guard abs(d - r) < 8 else { continue }
                    let rub = exp(-pow((d - r) / 2.6, 2)) * (0.5 + 0.5 * fbm(p.x * 0.3, p.y * 0.3, octaves: 2, seed: 29))
                    c *= 1 - 0.16 * rub
                }
                // reunaviiva
                if e > -0.95 && e < -0.65 { c = paint(c, paintWhite, p, 1) }
                // rinkulat
                for (cp, r) in padRings where abs((p - cp).len - r) < 0.16 { c = paint(c, paintYellow, p, 1) }
                // kartiomerkit
                for q in padCones {
                    let d = (p - q).len
                    if d < 0.45 { c = paint(c, paintOrange, p, 1) } else if d < 0.6 { c = paint(c, paintWhite, p, 1) }
                }
                // katkoviivainen ohjauslenkki ja lähtöviiva
                if let h = t.query(p) {
                    if h.dist < 0.14 && Int(floor(h.s / 3)) % 2 == 0 { c = paint(c, paintWhite, p, 0.9) }
                    if (h.s < 0.35 || h.s > t.length - 0.05) && h.dist < 3.5 { c = paint(c, paintWhite, p, 1) }
                }
                return c
            }
            if e <= Track.padEdge {
                var c = rgb(150, 150, 146) * (0.92 + 0.08 * grain)
                if e > Track.padEdge - 0.2 { c *= 0.8 }
                return c
            }
            let n = fbm(p.x * 0.12, p.y * 0.12, octaves: 3, seed: 5)
            let inside = p.x >= t.wallMin.x && p.x <= t.wallMax.x && p.y >= t.wallMin.y && p.y <= t.wallMax.y
            if !inside {
                let m = fbm(p.x * 0.06, p.y * 0.06, octaves: 3, seed: 7)
                return pal.outside * (0.80 + 0.32 * m + 0.05 * grain)
            }
            var c = pal.runoff * (0.88 + 0.2 * n + 0.06 * (grain - 0.5))
            if Int(floor(p.x / 7)) % 2 == 0 { c *= 1.06 }  // leikkuuraidat
            if e < Track.padEdge + 1 { c *= 0.85 + 0.15 * (e - Track.padEdge) }  // reunan varjo
            return c
        }

        DispatchQueue.concurrentPerform(iterations: H) { row in
            let wy = bmax.y - (Double(row) + 0.5) / ppm
            var o = row * W * 4
            for col in 0..<W {
                let wx = bmin.x + (Double(col) + 0.5) / ppm
                let c = shade(V2(wx, wy))
                buf[o] = UInt8(clamp(c.x, 0, 1) * 255)
                buf[o + 1] = UInt8(clamp(c.y, 0, 1) * 255)
                buf[o + 2] = UInt8(clamp(c.z, 0, 1) * 255)
                buf[o + 3] = 255
                o += 4
            }
        }

        ctx.saveGState()
        ctx.scaleBy(x: ppm, y: ppm)
        ctx.translateBy(x: -bmin.x, y: -bmin.y)
        drawTrees(ctx, t, bmin: bmin, bmax: bmax)
        ctx.restoreGState()
        return TrackImage(image: ctx.makeImage()!, origin: bmin, size: bmax - bmin)
    }

    private static func padMinimap(_ t: Track, maxSize: Double) -> (image: CGImage, origin: V2, scale: Double) {
        let mn = t.wallMin, mx = t.wallMax
        let sc = maxSize / max(mx.x - mn.x, mx.y - mn.y)
        let pad = 6.0
        let W = Int((mx.x - mn.x) * sc + 2 * pad), H = Int((mx.y - mn.y) * sc + 2 * pad)
        let ctx = makeContext(W, H)
        let origin = mn - V2(pad / sc, pad / sc)
        func q(_ p: V2) -> CGPoint { ((p - origin) * sc).cg }
        let half = t.pad ?? .zero
        let lo = q(-half), hi = q(half)
        let r = Track.padCorner * sc
        let rect = CGPath(roundedRect: CGRect(x: lo.x, y: lo.y, width: hi.x - lo.x, height: hi.y - lo.y),
                          cornerWidth: r, cornerHeight: r, transform: nil)
        ctx.addPath(rect)
        ctx.setFillColor(CGColor(gray: 0.95, alpha: 0.85))
        ctx.fillPath()
        ctx.addPath(rect)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.55))
        ctx.setLineWidth(3)
        ctx.strokePath()
        ctx.setStrokeColor(CGColor(gray: 0.35, alpha: 0.7))
        ctx.setLineWidth(1.5)
        for (i, p) in t.pts.enumerated() {
            if i == 0 { ctx.move(to: q(p)) } else { ctx.addLine(to: q(p)) }
        }
        ctx.closePath()
        ctx.strokePath()
        ctx.setStrokeColor(CGColor(srgbRed: 0.85, green: 0.65, blue: 0.1, alpha: 0.9))
        for (c, rr) in padRings {
            let a = q(c)
            ctx.strokeEllipse(in: CGRect(x: a.x - rr * sc, y: a.y - rr * sc, width: 2 * rr * sc, height: 2 * rr * sc))
        }
        ctx.setFillColor(CGColor(srgbRed: 0.9, green: 0.42, blue: 0.1, alpha: 1))
        for c in padCones {
            let a = q(c)
            ctx.fillEllipse(in: CGRect(x: a.x - 1.5, y: a.y - 1.5, width: 3, height: 3))
        }
        return (ctx.makeImage()!, origin, sc)
    }

    // MARK: Minikartta

    static func minimap(_ t: Track, maxSize: Double) -> (image: CGImage, origin: V2, scale: Double) {
        if t.isPad { return padMinimap(t, maxSize: maxSize) }
        let mn = t.wallMin, mx = t.wallMax
        let sc = maxSize / max(mx.x - mn.x, mx.y - mn.y)
        let pad = 6.0
        let W = Int((mx.x - mn.x) * sc + 2 * pad), H = Int((mx.y - mn.y) * sc + 2 * pad)
        let ctx = makeContext(W, H)
        let origin = mn - V2(pad / sc, pad / sc)
        let path = CGMutablePath()
        for (i, p) in t.pts.enumerated() {
            let q = (p - origin) * sc
            if i == 0 { path.move(to: q.cg) } else { path.addLine(to: q.cg) }
        }
        path.closeSubpath()
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        let w = max(3.0, t.halfWidth * 2 * sc)
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.55))
        ctx.setLineWidth(w + 3)
        ctx.strokePath()
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(gray: 0.95, alpha: 0.9))
        ctx.setLineWidth(w)
        ctx.strokePath()
        // maaliviiva
        let p0 = (t.pts[0] - origin) * sc
        let n0 = t.tans[0].perp
        ctx.setStrokeColor(CGColor(srgbRed: 0.9, green: 0.15, blue: 0.1, alpha: 1))
        ctx.setLineWidth(2)
        ctx.move(to: (p0 + n0 * (w * 0.7)).cg)
        ctx.addLine(to: (p0 - n0 * (w * 0.7)).cg)
        ctx.strokePath()
        return (ctx.makeImage()!, origin, sc)
    }
}

// MARK: - Auto

enum CarArt {
    static func render(_ s: CarSpec, ppm: Double = 64) -> CGImage {
        let L = s.length, Wd = s.width
        let W = Int(ceil(L * ppm)), H = Int(ceil(Wd * ppm))
        let ctx = makeContext(W, H)
        ctx.scaleBy(x: ppm, y: ppm)
        ctx.setShouldAntialias(true)

        let body = CGPath(roundedRect: CGRect(x: 0.04, y: 0.04, width: L - 0.08, height: Wd - 0.08),
                          cornerWidth: 0.34, cornerHeight: 0.34, transform: nil)
        ctx.addPath(body)
        ctx.setFillColor(cgColor(s.color))
        ctx.fillPath()

        ctx.saveGState()
        ctx.addPath(body)
        ctx.clip()
        // sivujen varjostus
        let grad = CGGradient(colorsSpace: sRGB, colors: [
            CGColor(gray: 0, alpha: 0.35), CGColor(gray: 0, alpha: 0.0),
            CGColor(gray: 1, alpha: 0.10), CGColor(gray: 0, alpha: 0.0), CGColor(gray: 0, alpha: 0.35),
        ] as CFArray, locations: [0, 0.22, 0.5, 0.78, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: Wd), options: [])
        // raidat
        ctx.setFillColor(cgColor(s.stripe))
        ctx.fill(CGRect(x: 0, y: Wd / 2 + 0.07, width: L, height: 0.15))
        ctx.fill(CGRect(x: 0, y: Wd / 2 - 0.22, width: L, height: 0.15))
        ctx.restoreGState()

        let glass = rgb(26, 34, 46)
        // tuulilasi
        let wsx0 = L * 0.56, wsx1 = L * 0.70
        poly(ctx, [V2(wsx0, 0.2), V2(wsx1, 0.3), V2(wsx1, Wd - 0.3), V2(wsx0, Wd - 0.2)], glass)
        // katto
        let roof = CGPath(roundedRect: CGRect(x: L * 0.33, y: 0.2, width: wsx0 - L * 0.33, height: Wd - 0.4),
                          cornerWidth: 0.12, cornerHeight: 0.12, transform: nil)
        ctx.addPath(roof)
        ctx.setFillColor(cgColor(mixRGB(s.color, RGB(1, 1, 1), 0.12)))
        ctx.fillPath()
        ctx.setFillColor(cgColor(s.stripe))
        ctx.fill(CGRect(x: L * 0.33, y: Wd / 2 + 0.07, width: wsx0 - L * 0.33, height: 0.15))
        ctx.fill(CGRect(x: L * 0.33, y: Wd / 2 - 0.22, width: wsx0 - L * 0.33, height: 0.15))
        // takalasi
        poly(ctx, [V2(L * 0.24, 0.3), V2(L * 0.33, 0.22), V2(L * 0.33, Wd - 0.22), V2(L * 0.24, Wd - 0.3)], glass)
        // sivuikkunat
        ctx.setFillColor(cgColor(glass))
        ctx.fill(CGRect(x: L * 0.34, y: 0.11, width: wsx0 - L * 0.34, height: 0.08))
        ctx.fill(CGRect(x: L * 0.34, y: Wd - 0.19, width: wsx0 - L * 0.34, height: 0.08))
        // heijastus tuulilasissa
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.18))
        poly(ctx, [V2(wsx0 + 0.05, 0.35), V2(wsx0 + 0.2, 0.4), V2(wsx0 + 0.2, 0.7), V2(wsx0 + 0.05, 0.6)], nil)
        // valot
        ctx.setFillColor(cgColor(rgb(255, 248, 215)))
        ctx.fill(CGRect(x: L - 0.2, y: 0.16, width: 0.13, height: 0.32))
        ctx.fill(CGRect(x: L - 0.2, y: Wd - 0.48, width: 0.13, height: 0.32))
        ctx.setFillColor(cgColor(rgb(150, 20, 20)))
        ctx.fill(CGRect(x: 0.07, y: 0.16, width: 0.1, height: 0.34))
        ctx.fill(CGRect(x: 0.07, y: Wd - 0.5, width: 0.1, height: 0.34))
        // ääriviiva
        ctx.addPath(body)
        ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.6))
        ctx.setLineWidth(0.045)
        ctx.strokePath()
        return ctx.makeImage()!
    }

    private static func poly(_ ctx: CGContext, _ pts: [V2], _ c: RGB?) {
        ctx.beginPath()
        ctx.move(to: pts[0].cg)
        for p in pts.dropFirst() { ctx.addLine(to: p.cg) }
        ctx.closePath()
        if let c { ctx.setFillColor(cgColor(c)) }
        ctx.fillPath()
    }

    static func softDot(size: Int = 64) -> CGImage {
        let ctx = makeContext(size, size)
        let g = CGGradient(colorsSpace: sRGB, colors: [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0.5), CGColor(gray: 1, alpha: 0)] as CFArray,
                           locations: [0, 0.45, 1])!
        let c = CGPoint(x: Double(size) / 2, y: Double(size) / 2)
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: Double(size) / 2, options: [])
        return ctx.makeImage()!
    }
}
