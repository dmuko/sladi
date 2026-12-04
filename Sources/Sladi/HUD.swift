import SpriteKit

enum Fonts {
    static let heading = "AvenirNextCondensed-HeavyItalic"
    static let bold = "AvenirNextCondensed-Bold"
    static let mono = "Menlo-Bold"
    static let monoRegular = "Menlo-Regular"
}

/// Teksti varjolla, jotta se erottuu kaikilla taustoilla.
final class ShadowLabel: SKNode {
    let main: SKLabelNode
    let back: SKLabelNode

    init(font: String, size: CGFloat, color: NSColor = .white, align: SKLabelHorizontalAlignmentMode = .left,
         valign: SKLabelVerticalAlignmentMode = .baseline) {
        main = SKLabelNode(fontNamed: font)
        back = SKLabelNode(fontNamed: font)
        super.init()
        for l in [back, main] {
            l.fontSize = size
            l.horizontalAlignmentMode = align
            l.verticalAlignmentMode = valign
        }
        main.fontColor = color
        back.fontColor = NSColor(white: 0, alpha: 0.6)
        back.position = CGPoint(x: 2, y: -2)
        addChild(back)
        addChild(main)
    }

    required init?(coder: NSCoder) { fatalError() }

    var text: String = "" {
        didSet {
            if text != oldValue { main.text = text; back.text = text }
        }
    }

    var color: NSColor {
        get { main.fontColor ?? .white }
        set { main.fontColor = newValue }
    }

    func multiline(_ width: CGFloat) {
        for l in [main, back] {
            l.numberOfLines = 0
            l.preferredMaxLayoutWidth = width
        }
    }
}

func nsColor(_ c: RGB, _ a: Double = 1) -> NSColor {
    NSColor(srgbRed: c.x, green: c.y, blue: c.z, alpha: a)
}

final class HUD {
    let node = SKNode()
    let lap = ShadowLabel(font: Fonts.heading, size: 22)
    let time = ShadowLabel(font: Fonts.mono, size: 34)
    let last = ShadowLabel(font: Fonts.mono, size: 17)
    let best = ShadowLabel(font: Fonts.mono, size: 17, color: NSColor(srgbRed: 1, green: 0.85, blue: 0.3, alpha: 1))
    let speed = ShadowLabel(font: Fonts.mono, size: 46, align: .right)
    let unit = ShadowLabel(font: Fonts.bold, size: 16, align: .right)
    let gear = ShadowLabel(font: Fonts.heading, size: 60, align: .center)
    let gearMode = ShadowLabel(font: Fonts.bold, size: 13, align: .center)
    let drift = ShadowLabel(font: Fonts.heading, size: 34, color: NSColor(srgbRed: 1, green: 0.72, blue: 0.2, alpha: 1), align: .center)
    let driftTotal = ShadowLabel(font: Fonts.mono, size: 15, align: .center)
    let center = ShadowLabel(font: Fonts.heading, size: 84, align: .center, valign: .center)
    let sub = ShadowLabel(font: Fonts.heading, size: 30, align: .center, valign: .center)
    let help = ShadowLabel(font: Fonts.monoRegular, size: 13)
    let rpmBack = SKSpriteNode(color: NSColor(white: 0, alpha: 0.45), size: CGSize(width: 230, height: 12))
    let rpmFill = SKSpriteNode(color: .white, size: CGSize(width: 226, height: 8))
    let rpmRed = SKSpriteNode(color: NSColor(srgbRed: 0.9, green: 0.15, blue: 0.1, alpha: 0.7), size: CGSize(width: 10, height: 12))
    let mini: SKSpriteNode
    let panelTL = HUD.panel(CGSize(width: 250, height: 122))
    let panelBR = HUD.panel(CGSize(width: 262, height: 128))

    static func panel(_ size: CGSize) -> SKShapeNode {
        let p = SKShapeNode(rectOf: size, cornerRadius: 12)
        p.fillColor = NSColor(white: 0, alpha: 0.32)
        p.strokeColor = .clear
        p.zPosition = -1
        return p
    }
    let miniDot = SKShapeNode(circleOfRadius: 4)
    let miniGhost = SKShapeNode(circleOfRadius: 3)
    let miniOrigin: V2
    let miniScale: Double

    init(minimap: CGImage, origin: V2, scale: Double) {
        let tex = SKTexture(cgImage: minimap)
        mini = SKSpriteNode(texture: tex, size: CGSize(width: Double(minimap.width) / 2, height: Double(minimap.height) / 2))
        mini.anchorPoint = .zero
        mini.alpha = 0.85
        miniOrigin = origin
        miniScale = scale / 2
        miniDot.fillColor = NSColor(srgbRed: 1, green: 0.3, blue: 0.2, alpha: 1)
        miniDot.strokeColor = .black
        miniDot.lineWidth = 1.5
        miniGhost.fillColor = NSColor(white: 1, alpha: 0.6)
        miniGhost.strokeColor = .clear
        mini.addChild(miniGhost)
        mini.addChild(miniDot)

        rpmBack.anchorPoint = CGPoint(x: 1, y: 0.5)
        rpmFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        rpmRed.anchorPoint = CGPoint(x: 0, y: 0.5)
        for n in [lap, time, last, best, speed, unit, gear, gearMode, drift, driftTotal, center, sub, help] as [SKNode] {
            node.addChild(n)
        }
        node.addChild(panelTL)
        node.addChild(panelBR)
        node.addChild(rpmBack)
        rpmBack.addChild(rpmRed)
        rpmBack.addChild(rpmFill)
        rpmFill.zPosition = 1
        node.addChild(mini)
        help.multiline(560)
        help.text = """
        ↑/W kaasu   ↓/S jarru & pakki   ←→/A D ohjaus   VÄLI käsijarru
        C kamera   +/- zoom   G haamu   M vaihteisto   E/Q vaihteet (man.)
        R alusta   P tauko   T säädöt   H ohjeet   ESC valikko
        🎮 tikku ohjaus · RT kaasu · LT jarru · A käsijarru · RB/LB vaihteet
           X kamera · Y alusta · ≡ tauko · ⧉ valikko
        """
        unit.text = "km/h"
    }

    func layout(_ size: CGSize) {
        let w = size.width / 2, h = size.height / 2
        let m: CGFloat = 22
        lap.position = CGPoint(x: -w + m, y: h - m - 20)
        time.position = CGPoint(x: -w + m, y: h - m - 56)
        last.position = CGPoint(x: -w + m, y: h - m - 82)
        best.position = CGPoint(x: -w + m, y: h - m - 104)
        drift.position = CGPoint(x: 0, y: h - m - 34)
        driftTotal.position = CGPoint(x: 0, y: h - m - 56)
        center.position = CGPoint(x: 0, y: 60)
        sub.position = CGPoint(x: 0, y: 0)
        speed.position = CGPoint(x: w - m - 90, y: -h + m + 8)
        unit.position = CGPoint(x: w - m - 92, y: -h + m + 54)
        gear.position = CGPoint(x: w - m - 38, y: -h + m + 8)
        gearMode.position = CGPoint(x: w - m - 38, y: -h + m + 70)
        rpmBack.position = CGPoint(x: w - m, y: -h + m + 96)
        rpmFill.position = CGPoint(x: -228, y: 0)
        help.position = CGPoint(x: -w + m, y: -h + m + 4)
        mini.position = CGPoint(x: w - m - mini.size.width, y: h - m - mini.size.height)
        panelTL.position = CGPoint(x: -w + m - 10 + 125, y: h - m - 52)
        panelBR.position = CGPoint(x: w - m + 10 - 131, y: -h + m + 54)
    }

    func setRPM(_ fraction: Double, redFrom: Double) {
        let f = clamp(fraction, 0, 1)
        rpmFill.xScale = CGFloat(max(0.001, f))
        rpmFill.color = f > redFrom ? NSColor(srgbRed: 1, green: 0.35, blue: 0.2, alpha: 1) : NSColor(white: 0.95, alpha: 1)
        rpmRed.position = CGPoint(x: -228 + 226 * redFrom, y: 0)
        rpmRed.size = CGSize(width: 226 * (1 - redFrom) + 2, height: 12)
    }

    func setMini(car: V2, ghost: V2?) {
        miniDot.position = ((car - miniOrigin) * miniScale).cg
        if let ghost {
            miniGhost.isHidden = false
            miniGhost.position = ((ghost - miniOrigin) * miniScale).cg
        } else {
            miniGhost.isHidden = true
        }
    }
}
