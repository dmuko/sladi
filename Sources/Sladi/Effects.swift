import SpriteKit

/// Pysyvät renkaanjäljet: piirretään CoreGraphicsillä laattoihin ja päivitetään vain muuttuneet laatat.
final class SkidLayer {
    let node = SKNode()
    let origin: V2
    let ppm: Double
    let tilePx = 256
    let tileM: Double
    let cols: Int
    let rows: Int
    private var ctxs: [CGContext?]
    private var sprites: [SKSpriteNode?]
    private var dirty = Set<Int>()

    init(origin: V2, size: V2, ppm: Double) {
        self.origin = origin
        self.ppm = ppm
        tileM = Double(tilePx) / ppm
        cols = Int(ceil(size.x / tileM))
        rows = Int(ceil(size.y / tileM))
        ctxs = Array(repeating: nil, count: cols * rows)
        sprites = Array(repeating: nil, count: cols * rows)
    }

    func stroke(from a: V2, to b: V2, width: Double, color: RGB, alpha: Double) {
        let pad = V2(width, width)
        let lo = pointwiseMin(a, b) - pad, hi = pointwiseMax(a, b) + pad
        let c0 = max(0, Int(floor((lo.x - origin.x) / tileM))), c1 = min(cols - 1, Int(floor((hi.x - origin.x) / tileM)))
        let r0 = max(0, Int(floor((lo.y - origin.y) / tileM))), r1 = min(rows - 1, Int(floor((hi.y - origin.y) / tileM)))
        guard c0 <= c1, r0 <= r1 else { return }
        let col = cgColor(color, alpha)
        for r in r0...r1 {
            for c in c0...c1 {
                let idx = r * cols + c
                let ctx: CGContext
                if let existing = ctxs[idx] { ctx = existing } else {
                    ctx = makeContext(tilePx, tilePx)
                    ctxs[idx] = ctx
                }
                let to = origin + V2(Double(c), Double(r)) * tileM
                ctx.saveGState()
                ctx.scaleBy(x: ppm, y: ppm)
                ctx.translateBy(x: -to.x, y: -to.y)
                ctx.setStrokeColor(col)
                ctx.setLineWidth(width)
                ctx.setLineCap(.butt)
                ctx.move(to: a.cg)
                ctx.addLine(to: b.cg)
                ctx.strokePath()
                ctx.restoreGState()
                dirty.insert(idx)
            }
        }
    }

    func flush() {
        for idx in dirty {
            guard let img = ctxs[idx]?.makeImage() else { continue }
            let tex = SKTexture(cgImage: img)
            tex.filteringMode = .linear
            if let s = sprites[idx] {
                s.texture = tex
            } else {
                let s = SKSpriteNode(texture: tex, size: CGSize(width: tileM, height: tileM))
                s.anchorPoint = .zero
                let c = idx % cols, r = idx / cols
                s.position = (origin + V2(Double(c), Double(r)) * tileM).cg
                node.addChild(s)
                sprites[idx] = s
            }
        }
        dirty.removeAll()
    }
}

/// Savu, pöly ja lumipöly – yksinkertainen spritepooli.
final class SmokeSystem {
    enum Kind { case tire, dust, snow }

    private struct P {
        var pos = V2.zero
        var vel = V2.zero
        var age = 0.0
        var life = 1.0
        var s0 = 0.5
        var s1 = 3.0
        var a0 = 0.4
        var alive = false
    }

    let node = SKNode()
    private var sprites: [SKSpriteNode] = []
    private var ps: [P]
    private var next = 0
    private var rng = RNG(42)

    init(texture: SKTexture, count: Int = 360) {
        ps = Array(repeating: P(), count: count)
        for _ in 0..<count {
            let s = SKSpriteNode(texture: texture, size: CGSize(width: 1, height: 1))
            s.isHidden = true
            s.colorBlendFactor = 1
            node.addChild(s)
            sprites.append(s)
        }
    }

    func emit(at pos: V2, vel: V2, kind: Kind) {
        let i = next
        next = (next + 1) % ps.count
        var p = P()
        p.pos = pos + V2(rng.range(-0.2, 0.2), rng.range(-0.2, 0.2))
        p.vel = vel + V2(rng.range(-1, 1), rng.range(-1, 1))
        p.alive = true
        let s = sprites[i]
        switch kind {
        case .tire:
            p.life = rng.range(1.2, 2.0); p.s0 = 0.8; p.s1 = rng.range(3.5, 5.5); p.a0 = 0.42
            s.color = NSColor(white: 0.93, alpha: 1)
        case .dust:
            p.life = rng.range(0.8, 1.4); p.s0 = 0.6; p.s1 = rng.range(2.5, 3.8); p.a0 = 0.38
            s.color = NSColor(srgbRed: 0.55, green: 0.46, blue: 0.30, alpha: 1)
        case .snow:
            p.life = rng.range(0.9, 1.5); p.s0 = 0.6; p.s1 = rng.range(2.5, 4.0); p.a0 = 0.6
            s.color = NSColor(srgbRed: 0.97, green: 0.98, blue: 1.0, alpha: 1)
        }
        ps[i] = p
        s.zRotation = CGFloat(rng.range(0, 6.28))
        s.isHidden = false
    }

    func update(_ dt: Double) {
        let damp = exp(-1.6 * dt)
        for i in 0..<ps.count where ps[i].alive {
            ps[i].age += dt
            if ps[i].age >= ps[i].life {
                ps[i].alive = false
                sprites[i].isHidden = true
                continue
            }
            ps[i].pos += ps[i].vel * dt
            ps[i].vel *= damp
            let u = ps[i].age / ps[i].life
            let size = ps[i].s0 + (ps[i].s1 - ps[i].s0) * u.squareRoot()
            let s = sprites[i]
            s.position = ps[i].pos.cg
            s.size = CGSize(width: size, height: size)
            s.alpha = CGFloat(ps[i].a0 * pow(1 - u, 1.5))
        }
    }
}

/// Auton visuaalinen esitys (kori, pyörät, varjo, jarruvalot).
final class CarView {
    let root = SKNode()
    let shadow: SKSpriteNode
    let body: SKSpriteNode
    var wheelNodes: [SKSpriteNode] = []
    var glows: [SKSpriteNode] = []
    let spec: CarSpec
    let ghost: Bool

    init(spec: CarSpec, texture: SKTexture, soft: SKTexture, ghost: Bool) {
        self.spec = spec
        self.ghost = ghost
        let off = (spec.cgToFront - spec.cgToRear) * 0.5
        let size = CGSize(width: spec.length, height: spec.width)
        body = SKSpriteNode(texture: texture, size: size)
        body.position = CGPoint(x: off, y: 0)
        body.zPosition = 0.2
        shadow = SKSpriteNode(texture: texture, size: CGSize(width: spec.length * 1.04, height: spec.width * 1.06))
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.38
        let tv = spec.width / 2 - 0.12
        for p in [V2(spec.cgToFront, tv), V2(spec.cgToFront, -tv), V2(-spec.cgToRear, tv), V2(-spec.cgToRear, -tv)] {
            let w = SKSpriteNode(color: NSColor(white: 0.07, alpha: 1), size: CGSize(width: 0.66, height: 0.26))
            w.position = p.cg
            w.zPosition = 0.1
            root.addChild(w)
            wheelNodes.append(w)
        }
        root.addChild(body)
        if !ghost {
            for side in [1.0, -1.0] {
                let g = SKSpriteNode(texture: soft, size: CGSize(width: 0.9, height: 0.9))
                g.color = NSColor(srgbRed: 1, green: 0.1, blue: 0.05, alpha: 1)
                g.colorBlendFactor = 1
                g.blendMode = .add
                g.alpha = 0
                g.position = CGPoint(x: off - spec.length / 2 + 0.12, y: side * (spec.width / 2 - 0.33))
                g.zPosition = 0.3
                root.addChild(g)
                glows.append(g)
            }
        } else {
            root.alpha = 0.38
        }
    }

    func add(to parent: SKNode, z: CGFloat) {
        root.zPosition = z
        parent.addChild(root)
        if !ghost {
            shadow.zPosition = z - 0.5
            parent.addChild(shadow)
        }
    }

    func update(pos: V2, heading: Double, steer: Double, brake: Double) {
        root.position = pos.cg
        root.zRotation = CGFloat(heading)
        let off = V2((spec.cgToFront - spec.cgToRear) * 0.5, 0).rotated(heading)
        shadow.position = CGPoint(x: pos.x + off.x + 0.25, y: pos.y + off.y - 0.32)
        shadow.zRotation = CGFloat(heading)
        wheelNodes[0].zRotation = CGFloat(steer)
        wheelNodes[1].zRotation = CGFloat(steer)
        for g in glows { g.alpha = CGFloat(0.25 + 0.75 * brake) * (brake > 0.05 ? 1 : 0.0) }
    }
}
