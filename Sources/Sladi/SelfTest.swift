import Foundation
import AppKit

/// Komentorivityökalut: fysiikan itsetesti ja ratojen renderöinti PNG:ksi.
enum Tools {
    struct FlatWorld: World {
        var surf = Surface.asphalt
        func surface(at p: V2) -> Surface { surf }
        func wallContact(_ p: V2) -> (normal: V2, depth: Double)? { nil }
    }

    static let dt = 1.0 / 120
    static let sub = 16

    static func tick(_ car: Car, _ inp: DriverInput, _ w: World) {
        car.prevPos = car.pos
        car.prevHeading = car.heading
        car.impact = 0
        car.updateControls(inp, dt: dt)
        for _ in 0..<sub { car.step(dt / Double(sub), world: w) }
    }

    static func selfTest() {
        print("== Sladi fysiikkatesti ==")
        for var spec in CarSpec.all {
            if let sl = ProcessInfo.processInfo.environment["SLIDE"], let v = Double(sl) { spec.tire.slide = v }
            print("\n## \(spec.name) (\(spec.drive.label), \(spec.horsepower) hv, \(Int(spec.mass)) kg)")
            let w = FlatWorld()

            // Kiihdytys
            let car = Car(spec: spec)
            car.assistLevel = 0
            var t = 0.0, t100: Double?, maxV = 0.0
            var inp = DriverInput(); inp.throttle = 1
            while t < 40 {
                tick(car, inp, w); t += dt
                let kmh = car.speed * 3.6
                if t100 == nil && kmh >= 100 { t100 = t }
                maxV = max(maxV, kmh)
                if !car.pos.x.isFinite { print("  NaN kiihdytyksessä!"); break }
            }
            print(String(format: "  0-100 km/h: %@   huippu 40 s: %.0f km/h   vaihde %d  rpm %.0f",
                         t100.map { String(format: "%.2f s", $0) } ?? "–", maxV, car.gear, car.rpm))

            // Jarrutus 100 -> 0
            let c2 = Car(spec: spec)
            c2.vel = V2(100 / 3.6, 0)
            for i in 0..<4 { c2.wheels[i].omega = c2.vel.x / spec.wheelRadius }
            c2.gear = 4
            var bi = DriverInput(); bi.brake = 1
            let x0 = c2.pos.x
            var bt = 0.0
            while c2.localVel.x > 0.3 && bt < 10 { tick(c2, bi, w); bt += dt }
            print(String(format: "  jarrutus 100-0: %.1f m (%.2f s)", c2.pos.x - x0, bt))

            // Tasainen ympyrä: 60 km/h, ohjaus vasemmalle pidossa
            for assist in [false, true] {
                let c3 = Car(spec: spec)
                c3.assistLevel = assist ? 2 : 0
                c3.vel = V2(16.7, 0)
                for i in 0..<4 { c3.wheels[i].omega = 16.7 / spec.wheelRadius }
                c3.gear = 2
                var ci = DriverInput(); ci.steer = 1; ci.throttle = 0.5
                var maxLat = 0.0, maxSlip = 0.0
                for _ in 0..<(120 * 6) {
                    tick(c3, ci, w)
                    maxLat = max(maxLat, abs(c3.accelLocal.y))
                    maxSlip = max(maxSlip, abs(c3.slipAngle))
                }
                print(String(format: "  ympyrä (avustin %@): sivu-g max %.2f, nopeus lopussa %.0f km/h, luistokulma max %.0f°, kierto %.2f rad/s",
                             assist ? "on" : "off", maxLat / 9.81, c3.speed * 3.6, maxSlip * 180 / .pi, c3.yawRate))
            }

            // Käsijarrukäännös ja kaasudrifti
            let c4 = Car(spec: spec)
            c4.vel = V2(70 / 3.6, 0)
            for i in 0..<4 { c4.wheels[i].omega = c4.vel.x / spec.wheelRadius }
            c4.gear = 2
            var maxAng = 0.0
            var hold = 0.0
            for k in 0..<(120 * 5) {
                var di = DriverInput()
                let tt = Double(k) * dt
                if tt < 0.5 { di.steer = 1; di.handbrake = true }
                else { di.steer = -0.0; di.throttle = 1 }
                tick(c4, di, w)
                let a = abs(c4.slipAngle)
                maxAng = max(maxAng, a)
                if tt > 1 && a > 0.25 && c4.speed > 6 { hold += dt }
            }
            print(String(format: "  käsijarrudrifti: max kulma %.0f°, drifti yli 15° kesti %.1f s, nopeus %.0f km/h",
                         maxAng * 180 / .pi, hold, c4.speed * 3.6))

            // "Ihmismäinen" drifti: päätökset 8 Hz, näppäimet vain päällä/pois, avustin päällä.
            // Tavoite: pidä 20–35° kulma ympyrällä kaasua naputtelemalla.
            for gearTry in [1, 2] {
                let c6 = Car(spec: spec)
                c6.vel = V2(60 / 3.6, 0)
                for i in 0..<4 { c6.wheels[i].omega = c6.vel.x / spec.wheelRadius }
                c6.gear = gearTry
                c6.autoGearbox = false
                var hi = DriverInput()
                var held = 0.0, spun = false, best = 0.0, run = 0.0
                for k in 0..<(120 * 12) {
                    let tt = Double(k) * dt
                    if k % 15 == 0 {
                        let a = -c6.slipAngle  // vasen kaarre: perä ulos oikealle -> slipAngle < 0
                        hi = DriverInput()
                        // Ohjaus pohjassa kaarteeseen, kulmaa säädetään kaasulla; hätätilassa ohjaus irti.
                        hi.steer = a > 0.9 ? 0 : 1
                        if tt < 0.25 { hi.handbrake = true }
                        else { hi.throttle = a < 0.4 ? 1 : 0 }
                    }
                    tick(c6, hi, w)
                    if ProcessInfo.processInfo.environment["DRIFTLOG"] != nil && k % 12 == 0 && gearTry == 2 {
                        print(String(format: "    t %.2f ang %5.1f v %5.1f thr %.1f st %5.1f yaw %5.2f rpm %4.0f rearSlip %.2f frontS %.2f rearS %.2f in(t%.0f s%.0f)",
                                     tt, -c6.slipAngle*57.3, c6.speed*3.6, c6.throttle, c6.steer*57.3, c6.yawRate, c6.rpm, c6.drivenSlip,
                                     c6.wheels[0].slipNorm, c6.wheels[2].slipNorm, hi.throttle, hi.steer))
                    }
                    let a = -c6.slipAngle
                    if a > 0.25 && c6.speed > 5 { held += dt; run += dt; best = max(best, run) } else { run = 0 }
                    if abs(c6.slipAngle) > 1.5 || c6.localVel.x < 0 { spun = true }
                }
                print(String(format: "  naputteludrifti %d. vaihteella: yli 15° yhteensä %.1f s / 12 s, pisin yhtäjaksoinen %.1f s, %@, nopeus %.0f km/h",
                             gearTry, held, best, spun ? "PYÖRI" : "ei pyörinyt", c6.speed * 3.6))
            }

            // Lepo: ei ryömintää
            let c5 = Car(spec: spec)
            for _ in 0..<(120 * 5) { tick(c5, DriverInput(), w) }
            print(String(format: "  lepo 5 s: siirtymä %.4f m", c5.pos.len))
        }

        print("\n== Säätöjen ääripäät (Kärppä, Kesäpuisto, tekoäly) ==")
        let summer = Track(TrackSpec.summer)
        let combos: [(String, [Int])] = [
            ("kaikki minimi", [0, 0, 0, 0, 0, 0, 0]),
            ("kaikki maksimi", [4, 4, 4, 4, 4, 4, 3]),
            ("liukas+yliohj.+hurja", [0, 4, 0, 4, 4, 2, 2]),
            ("tarrautuva+aliohj.", [4, 0, 4, 0, 0, 2, 2]),
        ]
        for (name, vals) in combos {
            for base in [CarSpec.karppa, CarSpec.ukkonen] {
                let car = Car(spec: Tuning.apply(base, values: vals))
                car.assistLevel = vals[Tuning.assist]
                let (p, h) = summer.startPose()
                car.reset(pos: p, heading: h)
                var t = 0.0, dist = 0.0, lastS = summer.query(car.pos)!.s, lap: Double?, bad = false
                let ai = AIDriver()
                while t < 240 && lap == nil {
                    tick(car, ai.input(car: car, track: summer), summer)
                    t += dt
                    guard car.pos.x.isFinite, let q = summer.query(car.pos) else { bad = true; break }
                    var dS = q.s - lastS
                    if dS > summer.length / 2 { dS -= summer.length } else if dS < -summer.length / 2 { dS += summer.length }
                    dist += dS; lastS = q.s
                    if dist >= summer.length { lap = t }
                }
                print("  \(name) / \(base.name): " + (bad ? "EPÄVAKAA" : (lap.map { formatTime($0) } ?? String(format: "ei valmis (edennyt %.0f m, nopeus %.0f km/h, kulma %.0f°)", dist, car.speed * 3.6, car.slipAngle * 57.3))))
            }
        }

        print("\n== Harjoittelukenttä ==")
        let pad = Track(TrackSpec.practice)
        var walls = 0
        var probe = RNG(5)
        for _ in 0..<20000 {
            let p = V2(probe.range(pad.wallMin.x, pad.wallMax.x), probe.range(pad.wallMin.y, pad.wallMax.y))
            if pad.wallContact(p) != nil || pad.surface(at: p) == .wall { walls += 1 }
        }
        let span = pad.wallMax - pad.wallMin
        let wrapOK = pad.wrapOffset(V2(pad.wallMax.x + 0.1, 0)) == V2(-span.x, 0)
            && pad.wrapOffset(V2(0, pad.wallMin.y - 0.1)) == V2(0, span.y)
            && pad.wrapOffset(.zero) == nil
        print(String(format: "  seinäosumia %d / 20000, keskellä %@, nurmella %@, reunan yli siirto %@", walls,
                     "\(pad.surface(at: .zero))", "\(pad.surface(at: V2(pad.wallMax.x - 5, 0)))", wrapOK ? "OK" : "VIRHE"))

        print("\n== Tekoälykierrokset ==")
        for ts in TrackSpec.all {
            let track = Track(ts)
            print(String(format: "\n## %@  pituus %.0f m, %d näytettä", ts.name, track.length, track.N))
            for spec in CarSpec.all {
                let car = Car(spec: spec)
                let (p, h) = track.startPose()
                car.reset(pos: p, heading: h)
                let ai = AIDriver()
                var t = 0.0
                var dist = 0.0
                var lastS = track.query(car.pos)!.s
                var hits = 0, firstLap: Double?, wallT = 0.0
                var lost = false
                while t < 240 && firstLap == nil {
                    let inp = ai.input(car: car, track: track)
                    tick(car, inp, track)
                    t += dt
                    if car.impact > 2 { hits += 1 }
                    guard let q = track.query(car.pos) else { lost = true; break }
                    var dS = q.s - lastS
                    if dS > track.length / 2 { dS -= track.length } else if dS < -track.length / 2 { dS += track.length }
                    dist += dS
                    lastS = q.s
                    if !track.isPad && q.dist > track.wallDist - 1.5 { wallT += dt }
                    if dist >= track.length { firstLap = t }
                }
                print(String(format: "  %@: kierros %@, osumia %d, aika seinällä %.1f s%@", spec.name,
                             firstLap.map { formatTime($0) } ?? "EI VALMIS", hits, wallT, lost ? "  (KARKASI RADALTA)" : ""))
            }
        }
    }

    static func debugAI(_ ti: Int, _ ci: Int) {
        let track = Track(TrackSpec.all[ti])
        let car = Car(spec: CarSpec.all[ci])
        let (p, h) = track.startPose()
        car.reset(pos: p, heading: h)
        let ai = AIDriver()
        var t = 0.0
        var k = 0
        while t < 60 {
            let inp = ai.input(car: car, track: track)
            tick(car, inp, track)
            t += dt; k += 1
            if k % 30 == 0, let q = track.query(car.pos) {
                print(String(format: "t %5.2f s %6.1f lat %5.1f v %5.1f slip %5.1f° yaw %5.2f thr %.2f brk %.2f steer %5.1f° tgt %5.1f° gear %d rpm %4.0f surf %d k %.4f impact %.1f",
                    t, q.s, q.lat, car.speed*3.6, car.slipAngle*180 / .pi, car.yawRate, car.throttle, car.brake, car.steer*180 / .pi, (inp.steerAngle ?? 0)*180 / .pi, car.gear, car.rpm, car.wheels[2].surface.rawValue, track.curvature(atS: q.s), car.impact))
            }
        }
    }

    static func renderTracks(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for ts in TrackSpec.all {
            let t0 = Date()
            let track = Track(ts)
            let t1 = Date()
            let img = TrackArt.render(track, ppm: 4)
            let t2 = Date()
            let path = (dir as NSString).appendingPathComponent("\(ts.id).png")
            writePNG(img.image, path)
            let mm = TrackArt.minimap(track, maxSize: 200)
            writePNG(mm.image, (dir as NSString).appendingPathComponent("\(ts.id)_mini.png"))
            print(String(format: "%@: rata %.0f ms, kuva %.0f ms (%dx%d) -> %@", ts.name,
                         t1.timeIntervalSince(t0) * 1000, t2.timeIntervalSince(t1) * 1000, img.image.width, img.image.height, path))
        }
        for c in CarSpec.all {
            writePNG(CarArt.render(c), (dir as NSString).appendingPathComponent("car_\(c.id).png"))
        }
    }

    static func writePNG(_ img: CGImage, _ path: String) {
        let rep = NSBitmapImageRep(cgImage: img)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
