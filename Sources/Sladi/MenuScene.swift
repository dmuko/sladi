import SpriteKit

final class MenuScene: SKScene {
    private var row = 0
    private let rowCount = 5
    private var trackIndex = Settings.trackIndex
    private var carIndex = Settings.carIndex
    private var autoGearbox = Settings.autoGearbox
    private let padLabel = ShadowLabel(font: Fonts.bold, size: 15, color: NSColor(srgbRed: 0.5, green: 1, blue: 0.5, alpha: 1), align: .center)

    private let title = ShadowLabel(font: Fonts.heading, size: 96, color: NSColor(srgbRed: 1, green: 0.78, blue: 0.2, alpha: 1), align: .center)
    private let tagline = ShadowLabel(font: Fonts.bold, size: 20, color: NSColor(white: 0.85, alpha: 1), align: .center)
    private var rowLabels: [ShadowLabel] = []
    private var valueLabels: [ShadowLabel] = []
    private let info = ShadowLabel(font: Fonts.bold, size: 17, color: NSColor(white: 0.8, alpha: 1), align: .center)
    private let bestLabel = ShadowLabel(font: Fonts.mono, size: 16, color: NSColor(srgbRed: 1, green: 0.85, blue: 0.3, alpha: 1), align: .center)
    private let hint = ShadowLabel(font: Fonts.monoRegular, size: 13, color: NSColor(white: 0.7, alpha: 1), align: .center)
    private let preview = SKSpriteNode()
    private let carSprite = SKSpriteNode()
    private let cursor = SKSpriteNode(color: NSColor(srgbRed: 1, green: 0.78, blue: 0.2, alpha: 0.18), size: CGSize(width: 520, height: 38))
    private var bgCars: [SKNode] = []
    private var spin = 0.0

    override init(size: CGSize) {
        super.init(size: size)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scaleMode = .resizeFill
        backgroundColor = NSColor(srgbRed: 0.09, green: 0.1, blue: 0.12, alpha: 1)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        Sound.shared.mute()
        // taustakuvio: vinoja raitoja
        let stripes = SKNode()
        for i in -20...20 {
            let s = SKSpriteNode(color: NSColor(white: 1, alpha: 0.025), size: CGSize(width: 40, height: 3000))
            s.position = CGPoint(x: Double(i) * 110, y: 0)
            s.zRotation = 0.5
            stripes.addChild(s)
        }
        stripes.zPosition = -10
        addChild(stripes)

        title.text = "SLADI"
        tagline.text = "ylhäältä kuvattua sivuluisua"
        addChild(title)
        addChild(tagline)
        addChild(cursor)
        let names = ["RATA", "AUTO", "VAIHTEISTO", "SÄÄDÖT", ""]
        for n in names {
            let l = ShadowLabel(font: Fonts.heading, size: 26, color: NSColor(white: 0.75, alpha: 1), align: .right, valign: .center)
            l.text = n
            addChild(l)
            rowLabels.append(l)
            let v = ShadowLabel(font: Fonts.heading, size: 26, align: .left, valign: .center)
            addChild(v)
            valueLabels.append(v)
        }
        valueLabels[4].main.horizontalAlignmentMode = .center
        valueLabels[4].back.horizontalAlignmentMode = .center
        addChild(info)
        addChild(bestLabel)
        hint.text = "↑↓ valitse   ←→ muuta   ENTER aja   ⌘Q lopeta   ⌃⌘F koko näyttö"
        addChild(hint)
        addChild(padLabel)
        addChild(preview)
        addChild(carSprite)
        layout()
        refresh()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        if title.parent != nil { layout() }
    }

    private func layout() {
        let h = size.height / 2
        title.position = CGPoint(x: 0, y: h - 120)
        tagline.position = CGPoint(x: 0, y: h - 152)
        let top = h - 230.0
        for i in 0..<rowCount {
            let y = top - Double(i) * 46
            rowLabels[i].position = CGPoint(x: -150, y: y)
            valueLabels[i].position = CGPoint(x: i == 4 ? 0 : -125, y: y)
        }
        info.position = CGPoint(x: 0, y: top - 5 * 46 - 4)
        bestLabel.position = CGPoint(x: 0, y: top - 5 * 46 - 30)
        hint.position = CGPoint(x: 0, y: -h + 30)
        padLabel.position = CGPoint(x: 0, y: -h + 54)
        let midY = (top - 5 * 46 - 30 + (-h + 50)) / 2
        preview.position = CGPoint(x: 230, y: midY)
        carSprite.position = CGPoint(x: -230, y: midY)
        cursor.position = CGPoint(x: 0, y: top - Double(row) * 46)
    }

    private func refresh() {
        let ts = TrackSpec.all[trackIndex]
        let cs = CarSpec.all[carIndex]
        valueLabels[0].text = "‹ \(ts.name) ›"
        valueLabels[1].text = "‹ \(cs.name) ›"
        valueLabels[2].text = "‹ \(autoGearbox ? "automaatti" : "manuaali") ›"
        valueLabels[3].text = Tuning.isDefault ? "oletukset ›" : "omat säädöt ›"
        valueLabels[4].text = "AJA!"
        valueLabels[4].color = row == 4 ? NSColor(srgbRed: 0.5, green: 1, blue: 0.5, alpha: 1) : .white
        for i in 0..<rowCount {
            rowLabels[i].color = i == row ? NSColor(srgbRed: 1, green: 0.78, blue: 0.2, alpha: 1) : NSColor(white: 0.7, alpha: 1)
        }
        switch row {
        case 0: info.text = ts.blurb
        case 1: info.text = "\(cs.blurb)  (\(cs.drive.label), \(cs.horsepower) hv, \(Int(cs.mass)) kg)"
        case 2: info.text = autoGearbox ? "Vaihteet vaihtuvat itsestään." : "E = vaihde ylös, Q = vaihde alas."
        case 3: info.text = "Pito, ali-/yliohjaus, luiston luonne, teho, jousitus, ohjaus ja ohjausapu. ENTER avaa."
        default: info.text = "\(ts.name) · \(cs.name)"
        }
        let d = UserDefaults.standard
        let key = "\(ts.id).\(cs.id)\(Tuning.recordSuffix)"
        let best = d.object(forKey: "best.\(key)") != nil ? formatTime(d.double(forKey: "best.\(key)")) : "–"
        let drift = d.integer(forKey: "drift.\(key)")
        let records = ts.pad != nil ? "Paras drifti: \(drift)" : "Ennätys: \(best)    Paras drifti: \(drift)"
        bestLabel.text = records + (Tuning.isDefault ? "" : "   (omat säädöt)")

        let mm = Assets.minimapOnly(trackIndex)
        preview.texture = SKTexture(cgImage: mm)
        let ps = min(1.0, (Double(size.height) / 2 - 150) / Double(max(mm.width, mm.height)) * 2) * 0.8
        preview.size = CGSize(width: Double(mm.width) * ps, height: Double(mm.height) * ps)
        let tex = Assets.carTexture(cs)
        carSprite.texture = tex
        carSprite.size = CGSize(width: cs.length * 58, height: cs.width * 58)
        cursor.position = CGPoint(x: 0, y: (size.height / 2 - 230) - Double(row) * 46)
        layout()
    }

    override func update(_ currentTime: TimeInterval) {
        spin += 1.0 / 60
        carSprite.zRotation = CGFloat(0.6 * sin(spin * 0.8) + .pi / 2)
        let p = Gamepad.shared.poll()
        padLabel.text = p.connected ? "🎮 \(p.name) – A valitse, B takaisin" : ""
        if p.navUp { move(-1) }
        else if p.navDown { move(1) }
        else if p.navLeft { change(-1); refresh() }
        else if p.navRight { change(1); refresh() }
        else if p.confirm { activate() }
    }

    private func move(_ d: Int) {
        row = (row + d + rowCount) % rowCount
        refresh()
    }

    private func activate() {
        if row == 3 {
            view?.presentScene(TuningScene(size: size), transition: .fade(withDuration: 0.3))
        } else {
            start()
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.isARepeat { return }
        switch event.keyCode {
        case Key.up, Key.w: move(-1)
        case Key.down, Key.s: move(1)
        case Key.left, Key.a: change(-1); refresh()
        case Key.right, Key.d: change(1); refresh()
        case Key.ret, Key.enter, Key.space: activate()
        case Key.t: row = 3; activate()
        default: return
        }
    }

    private func change(_ d: Int) {
        switch row {
        case 0: trackIndex = (trackIndex + d + TrackSpec.all.count) % TrackSpec.all.count
        case 1: carIndex = (carIndex + d + CarSpec.all.count) % CarSpec.all.count
        case 2: autoGearbox.toggle()
        case 3: if d > 0 { activate() }
        default: break
        }
        Settings.trackIndex = trackIndex
        Settings.carIndex = carIndex
        Settings.autoGearbox = autoGearbox
    }

    private func start() {
        var c = GameConfig()
        c.trackIndex = trackIndex
        c.carIndex = carIndex
        c.autoGearbox = autoGearbox
        view?.presentScene(GameScene(size: size, config: c), transition: .fade(withDuration: 0.35))
    }
}
