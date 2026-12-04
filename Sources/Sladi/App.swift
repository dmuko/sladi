import AppKit
import SpriteKit

struct LaunchOptions {
    var snapshotPath: String?
    var trackIndex = 0
    var carIndex = 0
    var snapshotTime = 8.0
    var overview = false
    var menuSnapshot: String?
}

enum Settings {
    private static let d = UserDefaults.standard
    static var trackIndex: Int {
        get { clamp(d.integer(forKey: "set.track"), 0, TrackSpec.all.count - 1) }
        set { d.set(newValue, forKey: "set.track") }
    }
    static var carIndex: Int {
        get { clamp(d.integer(forKey: "set.car"), 0, CarSpec.all.count - 1) }
        set { d.set(newValue, forKey: "set.car") }
    }
    static var autoGearbox: Bool {
        get { d.object(forKey: "set.auto") == nil ? true : d.bool(forKey: "set.auto") }
        set { d.set(newValue, forKey: "set.auto") }
    }
}

final class TrackAssets {
    let track: Track
    let image: TrackImage
    let texture: SKTexture
    let minimap: CGImage
    let miniOrigin: V2
    let miniScale: Double

    init(_ spec: TrackSpec) {
        track = Track(spec)
        image = TrackArt.render(track, ppm: 12)
        texture = SKTexture(cgImage: image.image)
        texture.filteringMode = .linear
        let mm = TrackArt.minimap(track, maxSize: 400)
        minimap = mm.image
        miniOrigin = mm.origin
        miniScale = mm.scale
    }
}

/// Välimuisti: radan tekstuurin luonti vie hetken, joten se tehdään kerran.
enum Assets {
    private static var tracks: [Int: TrackAssets] = [:]
    private static var minis: [Int: CGImage] = [:]
    private static var cars: [String: SKTexture] = [:]

    static func track(_ i: Int) -> TrackAssets {
        if let t = tracks[i] { return t }
        let t = TrackAssets(TrackSpec.all[i])
        tracks[i] = t
        return t
    }

    static func minimapOnly(_ i: Int) -> CGImage {
        if let t = tracks[i] { return t.minimap }
        if let m = minis[i] { return m }
        let m = TrackArt.minimap(Track(TrackSpec.all[i]), maxSize: 400).image
        minis[i] = m
        return m
    }

    static func carTexture(_ s: CarSpec) -> SKTexture {
        if let t = cars[s.id] { return t }
        let t = SKTexture(cgImage: CarArt.render(s))
        t.filteringMode = .linear
        cars[s.id] = t
        return t
    }

    static let soft: SKTexture = {
        let t = SKTexture(cgImage: CarArt.softDot())
        t.filteringMode = .linear
        return t
    }()
}

/// SKView, joka ottaa näppäimistön vastaan ja välittää sen suoraan kohtaukselle.
final class GameView: SKView {
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command) { super.keyDown(with: event); return }
        scene?.keyDown(with: event)
    }
    override func keyUp(with event: NSEvent) { scene?.keyUp(with: event) }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let options: LaunchOptions
    var window: NSWindow!
    var skView: GameView!

    init(options: LaunchOptions) {
        self.options = options
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Sladi"
        window.minSize = NSSize(width: 800, height: 520)
        window.collectionBehavior = [.fullScreenPrimary]
        window.center()
        window.setFrameAutosaveName("SladiMain")

        skView = GameView(frame: frame)
        skView.ignoresSiblingOrder = true
        skView.preferredFramesPerSecond = 120
        skView.autoresizingMask = [.width, .height]
        window.contentView = skView
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(skView)

        _ = Sound.shared
        _ = Gamepad.shared
        let size = skView.bounds.size
        if let path = options.snapshotPath {
            var c = GameConfig()
            c.trackIndex = clamp(options.trackIndex, 0, TrackSpec.all.count - 1)
            c.carIndex = clamp(options.carIndex, 0, CarSpec.all.count - 1)
            c.autopilot = true
            c.snapshotPath = path
            c.snapshotTime = options.snapshotTime
            c.overview = options.overview
            skView.presentScene(GameScene(size: size, config: c))
        } else {
            if options.menuSnapshot != nil && CommandLine.arguments.contains("--tuning") {
                skView.presentScene(TuningScene(size: size))
            } else {
                skView.presentScene(MenuScene(size: size))
            }
            if let mp = options.menuSnapshot {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    guard let v = self?.skView, let sc = v.scene else { return }
                    let crop = CGRect(x: -sc.size.width / 2, y: -sc.size.height / 2, width: sc.size.width, height: sc.size.height)
                    if let tex = v.texture(from: sc, crop: crop) { Tools.writePNG(tex.cgImage(), mp) }
                    NSApp.terminate(nil)
                }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Tietoja Sladista", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Kätke Sladi", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Lopeta Sladi", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: "Näytä")
        let fs = NSMenuItem(title: "Koko näyttö", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.command, .control]
        viewMenu.addItem(fs)
        viewItem.submenu = viewMenu

        let winItem = NSMenuItem()
        main.addItem(winItem)
        let winMenu = NSMenu(title: "Ikkuna")
        winMenu.addItem(withTitle: "Pienennä", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: "Sulje", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = winMenu
        NSApp.mainMenu = main
    }
}

// MARK: - Ikoni

enum IconArt {
    static func render(size: Int) -> CGImage {
        let ctx = makeContext(size, size)
        let s = Double(size)
        ctx.scaleBy(x: s / 1024, y: s / 1024)
        let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
        let bg = CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil)
        ctx.addPath(bg)
        ctx.clip()
        let g = CGGradient(colorsSpace: sRGB, colors: [cgColor(rgb(66, 140, 58)), cgColor(rgb(34, 86, 34))] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
        // rata-kaari
        let arc = CGMutablePath()
        arc.addArc(center: CGPoint(x: 512, y: 300), radius: 330, startAngle: .pi * 0.98, endAngle: .pi * 0.02, clockwise: true)
        ctx.setLineCap(.butt)
        ctx.addPath(arc); ctx.setStrokeColor(cgColor(rgb(210, 40, 34))); ctx.setLineWidth(250); ctx.strokePath()
        ctx.addPath(arc); ctx.setStrokeColor(cgColor(rgb(242, 242, 238))); ctx.setLineDash(phase: 0, lengths: [60, 60]); ctx.setLineWidth(250); ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])
        ctx.addPath(arc); ctx.setStrokeColor(cgColor(rgb(84, 86, 90))); ctx.setLineWidth(210); ctx.strokePath()
        // renkaanjäljet
        ctx.setStrokeColor(CGColor(gray: 0.05, alpha: 0.55))
        ctx.setLineWidth(16)
        for r in [300.0, 360.0] {
            let m = CGMutablePath()
            m.addArc(center: CGPoint(x: 512, y: 300), radius: r, startAngle: .pi * 0.85, endAngle: .pi * 0.52, clockwise: true)
            ctx.addPath(m); ctx.strokePath()
        }
        // auto sladissa
        let car = CarArt.render(CarSpec.karppa, ppm: 64)
        ctx.saveGState()
        ctx.translateBy(x: 560, y: 610)
        ctx.rotate(by: -0.55)
        ctx.setShadow(offset: CGSize(width: 18, height: -22), blur: 18, color: CGColor(gray: 0, alpha: 0.5))
        ctx.draw(car, in: CGRect(x: -230, y: -100, width: 460, height: 196))
        ctx.restoreGState()
        // savu
        for (x, y, r) in [(330.0, 560.0, 70.0), (280.0, 610.0, 90.0), (250.0, 520.0, 60.0)] {
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.35))
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
        }
        return ctx.makeImage()!
    }
}
