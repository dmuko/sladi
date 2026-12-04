import SpriteKit

/// Säädöt-näkymä: pelituntuman säätö pykälittäin. Toimii näppäimistöllä ja peliohjaimella.
final class TuningScene: SKScene {
    /// Jos säätöihin tultiin pelistä, palataan samaan peliin (uudella lähdöllä).
    private let returnConfig: GameConfig?
    private var row = 0
    private var rowCount: Int { Tuning.params.count + 2 }  // + palauta, takaisin
    private let yellow = NSColor(srgbRed: 1, green: 0.78, blue: 0.2, alpha: 1)

    private let title = ShadowLabel(font: Fonts.heading, size: 56, color: NSColor(srgbRed: 1, green: 0.78, blue: 0.2, alpha: 1), align: .center)
    private var names: [ShadowLabel] = []
    private var values: [ShadowLabel] = []
    private var pips: [[SKShapeNode]] = []
    private let help = ShadowLabel(font: Fonts.bold, size: 17, color: NSColor(white: 0.85, alpha: 1), align: .center)
    private let note = ShadowLabel(font: Fonts.mono, size: 14, color: NSColor(white: 0.65, alpha: 1), align: .center)
    private let hint = ShadowLabel(font: Fonts.monoRegular, size: 13, color: NSColor(white: 0.65, alpha: 1), align: .center)
    private let cursor = SKSpriteNode(color: NSColor(srgbRed: 1, green: 0.78, blue: 0.2, alpha: 0.16), size: CGSize(width: 760, height: 38))
    private let rowH = 44.0

    init(size: CGSize, returnTo: GameConfig? = nil) {
        returnConfig = returnTo
        super.init(size: size)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scaleMode = .resizeFill
        backgroundColor = NSColor(srgbRed: 0.09, green: 0.1, blue: 0.12, alpha: 1)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        Sound.shared.mute()
        title.text = "SÄÄDÖT"
        addChild(title)
        addChild(cursor)
        for (i, p) in Tuning.params.enumerated() {
            let n = ShadowLabel(font: Fonts.heading, size: 24, color: NSColor(white: 0.75, alpha: 1), align: .right, valign: .center)
            n.text = p.name
            addChild(n)
            names.append(n)
            let v = ShadowLabel(font: Fonts.heading, size: 24, align: .left, valign: .center)
            addChild(v)
            values.append(v)
            var row: [SKShapeNode] = []
            for _ in 0..<p.labels.count {
                let s = SKShapeNode(rectOf: CGSize(width: 26, height: 14), cornerRadius: 3)
                s.lineWidth = 1.5
                addChild(s)
                row.append(s)
            }
            pips.append(row)
            _ = i
        }
        for t in ["PALAUTA OLETUKSET", "TAKAISIN"] {
            let n = ShadowLabel(font: Fonts.heading, size: 24, align: .center, valign: .center)
            n.text = t
            addChild(n)
            names.append(n)
        }
        addChild(help)
        addChild(note)
        help.multiline(720)
        hint.text = "↑↓ valitse   ←→ muuta   ENTER valitse   ESC takaisin      🎮 ristiohjain · A · B"
        addChild(hint)
        layout()
        refresh()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        if title.parent != nil { layout() }
    }

    private func rowY(_ i: Int) -> Double {
        let top = Double(size.height) / 2 - 150
        let extra = i >= Tuning.params.count ? 16.0 : 0
        return top - Double(i) * rowH - extra
    }

    private func layout() {
        let h = Double(size.height) / 2
        title.position = CGPoint(x: 0, y: h - 90)
        for i in 0..<rowCount {
            let y = rowY(i)
            if i < Tuning.params.count {
                names[i].position = CGPoint(x: -120, y: y)
                for (k, p) in pips[i].enumerated() { p.position = CGPoint(x: -85 + Double(k) * 32, y: y) }
                values[i].position = CGPoint(x: -85 + 5 * 32 + 10, y: y)
            } else {
                names[i].position = CGPoint(x: 0, y: y)
            }
        }
        help.position = CGPoint(x: 0, y: rowY(rowCount - 1) - 60)
        note.position = CGPoint(x: 0, y: rowY(rowCount - 1) - 110)
        hint.position = CGPoint(x: 0, y: -h + 30)
        cursor.position = CGPoint(x: 0, y: rowY(row))
    }

    private func refresh() {
        for (i, p) in Tuning.params.enumerated() {
            let v = Tuning.value(i)
            values[i].text = p.labels[v] + (v == p.def ? "" : " •")
            names[i].color = i == row ? yellow : NSColor(white: 0.7, alpha: 1)
            for (k, s) in pips[i].enumerated() {
                let on = k == v
                s.fillColor = on ? yellow : (k == p.def ? NSColor(white: 1, alpha: 0.18) : NSColor(white: 1, alpha: 0.06))
                s.strokeColor = on ? yellow : NSColor(white: 1, alpha: 0.3)
            }
        }
        let n = Tuning.params.count
        names[n].color = row == n ? yellow : .white
        names[n + 1].color = row == n + 1 ? NSColor(srgbRed: 0.5, green: 1, blue: 0.5, alpha: 1) : .white
        if row < n {
            help.text = Tuning.params[row].help
        } else if row == n {
            help.text = "Palauttaa kaikki säädöt autojen omaan tuntumaan."
        } else {
            help.text = returnConfig != nil ? "Takaisin radalle (uusi lähtö)." : "Takaisin päävalikkoon."
        }
        note.text = Tuning.isDefault
            ? "Oletussäädöt – ennätykset kirjataan yhteiseen listaan."
            : "Omat säädöt (•) – ennätykset kirjataan erikseen näillä säädöillä."
        cursor.position = CGPoint(x: 0, y: rowY(row))
    }

    private func change(_ d: Int) {
        guard row < Tuning.params.count else { return }
        Tuning.set(row, Tuning.value(row) + d)
    }

    private func activate() {
        let n = Tuning.params.count
        if row == n { Tuning.resetAll() } else if row == n + 1 { leave() }
    }

    private func leave() {
        if let c = returnConfig {
            view?.presentScene(GameScene(size: size, config: c), transition: .fade(withDuration: 0.3))
        } else {
            view?.presentScene(MenuScene(size: size), transition: .fade(withDuration: 0.3))
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.isARepeat { return }
        switch event.keyCode {
        case Key.up, Key.w: row = (row + rowCount - 1) % rowCount
        case Key.down, Key.s: row = (row + 1) % rowCount
        case Key.left, Key.a: change(-1)
        case Key.right, Key.d: change(1)
        case Key.ret, Key.enter, Key.space: activate()
        case Key.esc, Key.t: leave(); return
        default: return
        }
        refresh()
    }

    override func update(_ currentTime: TimeInterval) {
        let p = Gamepad.shared.poll()
        var changed = true
        if p.navUp { row = (row + rowCount - 1) % rowCount }
        else if p.navDown { row = (row + 1) % rowCount }
        else if p.navLeft { change(-1) }
        else if p.navRight { change(1) }
        else if p.confirm { activate() }
        else if p.back || p.menu { leave(); return }
        else { changed = false }
        if changed { refresh() }
    }
}
