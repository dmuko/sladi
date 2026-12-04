import SpriteKit

enum Key {
    static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
    static let a: UInt16 = 0, s: UInt16 = 1, d: UInt16 = 2, w: UInt16 = 13
    static let space: UInt16 = 49, ret: UInt16 = 36, enter: UInt16 = 76, esc: UInt16 = 53
    static let r: UInt16 = 15, c: UInt16 = 8, g: UInt16 = 5, p: UInt16 = 35, h: UInt16 = 4
    static let m: UInt16 = 46, q: UInt16 = 12, e: UInt16 = 14
    static let minus: UInt16 = 27, plus: UInt16 = 24, kpMinus: UInt16 = 78, kpPlus: UInt16 = 69
    static let t: UInt16 = 17
}

struct GameConfig {
    var trackIndex = 0
    var carIndex = 0
    var autoGearbox = true
    var autopilot = false
    var snapshotPath: String?
    var snapshotTime = 8.0
    var overview = false
}

final class GameScene: SKScene {
    let config: GameConfig
    let assets: TrackAssets
    let track: Track
    let car: Car
    let session: Session
    let world = SKNode()
    var carView: CarView!
    var ghostView: CarView!
    var skid: SkidLayer!
    var smoke: SmokeSystem!
    var hud: HUD!

    private var keys = Set<UInt16>()
    private var shiftUpPressed = false
    private var shiftDownPressed = false
    private var lastTime: TimeInterval = 0
    private var accumulator = 0.0
    private let tickDT = 1.0 / 120
    private let substeps = 16
    private var camPos = V2.zero
    private var zoom = 10.0
    private var userZoom = 1.0
    private var overview = false
    private var countdown = 3.0
    private var lastCountShown = 4
    private var gamePaused = false
    private var showGhost = true
    private var showHelp = true
    private var helpTimer = 10.0
    private var lastMarks: [V2?] = [nil, nil, nil, nil]
    private var shake = 0.0
    private var gameTime = 0.0
    private var offTrackTime = 0.0
    private var rng = RNG(7)
    private let ai = AIDriver()
    private var snapshotDone = false
    private var resignObserver: NSObjectProtocol?
    private var pad = PadState()
    private let tuned = !Tuning.isDefault

    init(size: CGSize, config: GameConfig) {
        self.config = config
        assets = Assets.track(config.trackIndex)
        track = assets.track
        let base = CarSpec.all[config.carIndex]
        let spec = config.autopilot ? base : Tuning.apply(base)
        car = Car(spec: spec)
        car.autoGearbox = config.autoGearbox
        car.assistLevel = config.autopilot ? 2 : Tuning.assistLevel
        let (p, h) = track.startPose(offset: 5)
        car.reset(pos: p, heading: h)
        session = Session(track: track, carId: spec.id + (config.autopilot ? "" : Tuning.recordSuffix), startS: 5)
        overview = config.overview
        super.init(size: size)
        if track.isPad {
            // Harjoittelukentällä ei lähtölaskentaa eikä kierroksia: ajo alkaa heti.
            countdown = 0
            session.start()
        }
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scaleMode = .resizeFill
        backgroundColor = nsColor(TrackArt.palette(TrackSpec.all[config.trackIndex].theme).outside * 0.8)
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let o = resignObserver { NotificationCenter.default.removeObserver(o) }
    }

    override func didMove(to view: SKView) {
        addChild(world)
        let ts = SKSpriteNode(texture: assets.texture, size: CGSize(width: assets.image.size.x, height: assets.image.size.y))
        ts.anchorPoint = .zero
        ts.position = assets.image.origin.cg
        ts.zPosition = 0
        world.addChild(ts)

        skid = SkidLayer(origin: assets.image.origin, size: assets.image.size, ppm: 12)
        skid.node.zPosition = 1
        world.addChild(skid.node)

        let soft = Assets.soft
        ghostView = CarView(spec: car.spec, texture: Assets.carTexture(car.spec), soft: soft, ghost: true)
        ghostView.add(to: world, z: 4)
        ghostView.root.isHidden = true
        carView = CarView(spec: car.spec, texture: Assets.carTexture(car.spec), soft: soft, ghost: false)
        carView.add(to: world, z: 6)

        smoke = SmokeSystem(texture: soft)
        smoke.node.zPosition = 8
        world.addChild(smoke.node)

        hud = HUD(minimap: assets.minimap, origin: assets.miniOrigin, scale: assets.miniScale)
        hud.node.zPosition = 100
        addChild(hud.node)
        hud.layout(size)

        camPos = car.pos
        zoom = targetZoom()
        updateCamera(0)

        resignObserver = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.keys.removeAll()
        }
        if config.snapshotPath != nil { showHelp = false }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        hud?.layout(size)
    }

    override func willMove(from view: SKView) {
        Sound.shared.mute()
    }

    // MARK: Näppäimistö

    override func keyDown(with event: NSEvent) {
        if event.isARepeat { return }
        let k = event.keyCode
        keys.insert(k)
        switch k {
        case Key.esc:
            goToMenu()
        case Key.r:
            restart()
        case Key.t:
            openTuning()
        case Key.c:
            overview.toggle()
        case Key.g:
            showGhost.toggle()
        case Key.p:
            togglePause()
        case Key.h:
            showHelp.toggle(); helpTimer = 1e9
        case Key.m:
            car.autoGearbox.toggle()
            session.showFlash(car.autoGearbox ? "AUTOMAATTI" : "MANUAALI", "", time: 1.0)
            Settings.autoGearbox = car.autoGearbox
        case Key.e:
            shiftUpPressed = true
        case Key.q:
            shiftDownPressed = true
        case Key.plus, Key.kpPlus:
            userZoom = min(2.5, userZoom * 1.15)
        case Key.minus, Key.kpMinus:
            userZoom = max(0.35, userZoom / 1.15)
        default:
            break
        }
    }

    override func keyUp(with event: NSEvent) {
        keys.remove(event.keyCode)
    }

    private func down(_ a: UInt16, _ b: UInt16) -> Bool { keys.contains(a) || keys.contains(b) }

    /// Näppäimistö ja peliohjain yhdistettynä: näppäin voittaa, muuten analogiarvot.
    private func playerInput() -> DriverInput {
        var i = DriverInput()
        i.throttle = max(down(Key.up, Key.w) ? 1 : 0, pad.throttle)
        i.brake = max(down(Key.down, Key.s) ? 1 : 0, pad.brake)
        let keySteer = (down(Key.left, Key.a) ? 1.0 : 0) - (down(Key.right, Key.d) ? 1.0 : 0)
        i.steer = keySteer != 0 ? keySteer : pad.steer
        i.handbrake = keys.contains(Key.space) || pad.handbrake
        i.shiftUp = shiftUpPressed
        i.shiftDown = shiftDownPressed
        shiftUpPressed = false
        shiftDownPressed = false
        return i
    }

    private func togglePause() {
        gamePaused.toggle()
        if gamePaused { Sound.shared.mute() }
    }

    private func openTuning() {
        var c = config
        c.autoGearbox = car.autoGearbox
        view?.presentScene(TuningScene(size: size, returnTo: c), transition: .fade(withDuration: 0.3))
    }

    private func goToMenu() {
        Sound.shared.mute()
        view?.presentScene(MenuScene(size: size), transition: .fade(withDuration: 0.3))
    }

    private func restart() {
        var c = config
        c.autoGearbox = car.autoGearbox
        let s = GameScene(size: size, config: c)
        s.userZoom = userZoom
        s.overview = overview
        s.showGhost = showGhost
        s.showHelp = false
        view?.presentScene(s)
    }

    // MARK: Simulaatio

    private func tick(_ dt: Double) {
        gameTime += dt
        car.prevPos = car.pos
        car.prevHeading = car.heading
        if countdown > 0 {
            countdown -= dt
            let inp = config.autopilot ? DriverInput() : playerInput()
            car.freeRev(throttleInput: inp.throttle, dt: dt)
            if countdown <= 0 {
                session.start()
                session.showFlash("AJA!", "", color: RGB(0.4, 1, 0.4), time: 0.8)
            }
            return
        }
        let inp = config.autopilot ? ai.input(car: car, track: track) : playerInput()
        car.impact = 0
        car.updateControls(inp, dt: dt)
        let h = dt / Double(substeps)
        for _ in 0..<substeps { car.step(h, world: track) }

        // Turvaverkko: NaN tai radan ulkopuolelle karkaaminen
        if !car.pos.x.isFinite || !car.pos.y.isFinite || (!track.isPad && track.query(car.pos) == nil) {
            offTrackTime += 1
        }
        if offTrackTime > 0 { resetToTrack(); offTrackTime = 0 }
        // Harjoittelukentällä ei ole seiniä: reunan yli ajava auto tulee takaisin vastakkaiselta puolelta.
        if let off = track.wrapOffset(car.pos) {
            car.translate(by: off)
            camPos += off
            for i in 0..<lastMarks.count { lastMarks[i] = nil }
        }

        session.update(dt, car: car)
        emitEffects(dt)

        if car.impact > 2.5 {
            shake = min(1, shake + car.impact / 14)
            Sound.shared.impact(car.impact / 12)
        }
    }

    private func resetToTrack() {
        if track.isPad {
            let (p, h) = track.startPose(offset: 5)
            car.reset(pos: p, heading: h)
            session.showFlash("PALAUTUS", "", time: 1)
            return
        }
        let s = session.lastS
        let p = track.point(atS: s)
        let h = track.tangent(atS: s).angle
        let gear = car.gear
        car.reset(pos: p, heading: h)
        car.gear = max(1, gear)
        session.showFlash("PALAUTUS", "", time: 1)
    }

    private func emitEffects(_ dt: Double) {
        let v = car.speed
        for i in 0..<4 {
            let w = car.wheels[i]
            var alpha = 0.0
            var col = RGB(0.05, 0.05, 0.06)
            var smokeAmt = 0.0
            var kind = SmokeSystem.Kind.tire
            switch w.surface {
            case .asphalt, .curb, .concrete:
                alpha = smoothstep(2.5, 7.5, w.slipSpeed) * 0.30
                smokeAmt = smoothstep(4, 11, w.slipSpeed)
            case .grass:
                alpha = (v > 1.5 ? 0.07 : 0) + smoothstep(2, 6, w.slipSpeed) * 0.22
                col = RGB(0.26, 0.24, 0.10)
                smokeAmt = smoothstep(4, 14, v) * 0.35 + smoothstep(3, 8, w.slipSpeed) * 0.6
                kind = .dust
            case .packedSnow, .deepSnow:
                alpha = (v > 1 ? 0.10 : 0) + smoothstep(2, 6, w.slipSpeed) * 0.14
                col = RGB(0.52, 0.60, 0.72)
                smokeAmt = smoothstep(3, 9, w.slipSpeed) * 0.8 + smoothstep(8, 25, v) * (w.surface == .deepSnow ? 0.8 : 0.2)
                kind = .snow
            case .oil, .wall:
                break
            }
            if alpha > 0.02 {
                if let last = lastMarks[i], (last - w.worldPos).lenSq < 4 {
                    skid.stroke(from: last, to: w.worldPos, width: 0.24, color: col, alpha: alpha)
                }
                lastMarks[i] = w.worldPos
            } else {
                lastMarks[i] = nil
            }
            if smokeAmt > 0.01 && rng.unit() < smokeAmt * dt * 32 {
                smoke.emit(at: w.worldPos, vel: car.vel * 0.25, kind: kind)
            }
        }
    }

    // MARK: Piirto

    override func update(_ currentTime: TimeInterval) {
        pad = Gamepad.shared.poll()
        if !config.autopilot {
            if pad.menu { goToMenu(); return }
            if pad.restart { restart(); return }
            if pad.pause { togglePause() }
            if pad.camera { overview.toggle() }
            if pad.shiftUp { shiftUpPressed = true }
            if pad.shiftDown { shiftDownPressed = true }
            if let e = Gamepad.shared.takeEvent() { session.showFlash(e, "", time: 1.5) }
        }
        if lastTime == 0 { lastTime = currentTime }
        let frame = min(currentTime - lastTime, 0.1)
        lastTime = currentTime

        if !gamePaused {
            accumulator += frame
            var n = 0
            while accumulator >= tickDT && n < 12 {
                tick(tickDT)
                accumulator -= tickDT
                n += 1
            }
            if n == 12 { accumulator = 0 }
        }
        let a = clamp(accumulator / tickDT, 0.0, 1.0)
        let rp = car.prevPos + (car.pos - car.prevPos) * a
        let rh = car.prevHeading + wrapAngle(car.heading - car.prevHeading) * a
        carView.update(pos: rp, heading: rh, steer: car.steer, brake: car.brake)

        var ghostPos: V2?
        if showGhost, let (gp, gh) = session.ghostPose() {
            ghostView.root.isHidden = false
            ghostView.update(pos: gp, heading: gh, steer: 0, brake: 0)
            ghostPos = gp
        } else {
            ghostView.root.isHidden = true
        }

        if !gamePaused { smoke.update(frame) }
        skid.flush()
        updateCamera(frame, focus: rp)
        updateHUD(frame, ghost: ghostPos)
        updateSound()

        if let path = config.snapshotPath, !snapshotDone, gameTime >= config.snapshotTime {
            snapshotDone = true
            let crop = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
            if let tex = view?.texture(from: self, crop: crop) {
                Tools.writePNG(tex.cgImage(), path)
            }
            NSApp.terminate(nil)
        }
    }

    private func targetZoom() -> Double {
        if overview {
            let span = track.wallMax - track.wallMin
            return min(Double(size.width) / span.x, Double(size.height) / span.y) * 0.96
        }
        let base = Double(size.height) / 56
        return base / (1 + car.speed / 45) * userZoom
    }

    private func updateCamera(_ dt: Double, focus: V2? = nil) {
        let f = focus ?? car.pos
        var target: V2
        if overview {
            target = track.center
        } else {
            var look = car.vel * 0.4
            if look.len > 18 { look = look.normalized * 18 }
            target = f + look
        }
        let k = dt > 0 ? 1 - exp(-dt * 5) : 1
        camPos += (target - camPos) * k
        let zt = targetZoom()
        zoom += (zt - zoom) * (dt > 0 ? 1 - exp(-dt * 2.5) : 1)
        shake *= exp(-dt * 6)
        var sp = camPos
        if shake > 0.01 {
            sp += V2(rng.range(-1, 1), rng.range(-1, 1)) * shake * 0.5
        }
        // Pidä näkymä radan kuvan sisällä (ei mustia reunoja)
        let half = V2(Double(size.width), Double(size.height)) / (2 * zoom)
        let lo = assets.image.origin + half, hi = assets.image.origin + assets.image.size - half
        sp.x = lo.x <= hi.x ? clamp(sp.x, lo.x, hi.x) : (lo.x + hi.x) / 2
        sp.y = lo.y <= hi.y ? clamp(sp.y, lo.y, hi.y) : (lo.y + hi.y) / 2
        world.setScale(CGFloat(zoom))
        world.position = CGPoint(x: -sp.x * zoom, y: -sp.y * zoom)
    }

    private func updateHUD(_ dt: Double, ghost: V2?) {
        let s = session
        if track.isPad {
            hud.lap.text = "HARJOITTELU" + (tuned ? "  · omat säädöt" : "")
            hud.time.text = formatTime(s.raceTime)
            hud.last.text = "PISTEET \(s.driftTotal)"
            hud.best.text = "PARAS DRIFTI \(s.bestDrift)"
        } else {
            hud.lap.text = "KIERROS \(s.lap)" + (tuned ? "  · omat säädöt" : "")
            hud.time.text = formatTime(s.running ? s.currentLapTime : 0)
            hud.last.text = "EDELL. " + formatTime(s.lastLap)
            hud.best.text = "PARAS  " + formatTime(s.bestLap)
        }

        let kmh = Int((car.speed * 3.6).rounded())
        hud.speed.text = "\(kmh)"
        hud.gear.text = car.gear < 0 ? "R" : (car.gear == 0 ? "N" : "\(car.gear)")
        hud.gearMode.text = car.autoGearbox ? "AUTO" : "MAN"
        hud.setRPM(car.rpm / (car.spec.redlineRPM * 1.05), redFrom: 0.9 / 1.05)
        hud.setMini(car: car.pos, ghost: ghost)

        if s.driftActive {
            hud.drift.isHidden = false
            hud.drift.text = "DRIFTI \(Int(s.driftPoints))  ×\(s.multiplier)"
        } else {
            hud.drift.isHidden = true
        }
        hud.driftTotal.text = track.isPad ? "" : s.driftTotal > 0 || s.bestDrift > 0 ? "PISTEET \(s.driftTotal)   PARAS DRIFTI \(s.bestDrift)" : ""

        if gamePaused {
            hud.center.text = "TAUKO"
            hud.center.color = .white
            hud.sub.text = "P / ≡ jatkaa   T säädöt   ESC valikko"
        } else if countdown > 0 {
            let n = Int(ceil(countdown))
            hud.center.text = "\(n)"
            hud.center.color = n == 1 ? NSColor(srgbRed: 1, green: 0.8, blue: 0.2, alpha: 1) : .white
            hud.sub.text = "\(track.spec.name) · \(car.spec.name)"
        } else if let f = s.flash, s.raceTime < f.until {
            hud.center.text = f.text
            hud.center.color = nsColor(f.color)
            hud.sub.text = f.sub
        } else if s.wrongWay > 1 {
            hud.center.text = "VÄÄRÄ SUUNTA"
            hud.center.color = NSColor(srgbRed: 1, green: 0.3, blue: 0.2, alpha: 1)
            hud.sub.text = ""
        } else {
            hud.center.text = ""
            hud.sub.text = ""
        }

        helpTimer -= dt
        hud.help.isHidden = !(showHelp && helpTimer > 0)
    }

    private func updateSound() {
        if gamePaused || config.snapshotPath != nil { Sound.shared.mute(); return }
        var screech = 0.0, gravel = 0.0, rumble = 0.0
        for w in car.wheels {
            if w.surface.props.hard {
                screech += smoothstep(2.5, 9, w.slipSpeed) * 0.5
            } else if w.surface != .oil {
                gravel += smoothstep(1, 20, car.speed) * 0.3 + smoothstep(2, 8, w.slipSpeed) * 0.2
            }
            if w.surface == .curb { rumble += smoothstep(2, 15, car.speed) * 0.5 }
        }
        Sound.shared.set(rpm: car.rpm, throttle: car.throttle, screech: screech, gravel: gravel, rumble: rumble,
                         cylinders: car.spec.cylinders, master: 1)
    }
}
