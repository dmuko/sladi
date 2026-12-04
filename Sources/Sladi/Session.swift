import Foundation

struct GhostSample {
    var t: Float
    var x: Float
    var y: Float
    var h: Float
}

/// Ajanotto, kierrokset, haamu ja driftipisteet.
final class Session {
    let track: Track
    let carId: String
    var running = false
    var raceTime = 0.0
    var lapStartTime = 0.0
    var lap = 1
    var lapDistance = 0.0
    var lastS: Double
    var lastLap: Double?
    var bestLap: Double?
    var sessionBest: Double?
    var wrongWay = 0.0

    // Drifti
    var driftActive = false
    var driftPoints = 0.0
    var driftTime = 0.0
    var driftGrace = 0.0
    var driftTotal = 0
    var bestDrift: Int

    // Haamu
    var ghostRec: [GhostSample] = []
    var ghostBest: [GhostSample] = []
    private var recTimer = 0.0

    // Ilmoitukset HUDille
    var flash: (text: String, sub: String, color: RGB, until: Double)?

    private var keyBase: String { "\(track.spec.id).\(carId)" }

    init(track: Track, carId: String, startS: Double) {
        self.track = track
        self.carId = carId
        lastS = startS
        let d = UserDefaults.standard
        if d.object(forKey: "best.\(track.spec.id).\(carId)") != nil {
            bestLap = d.double(forKey: "best.\(track.spec.id).\(carId)")
        }
        bestDrift = d.integer(forKey: "drift.\(track.spec.id).\(carId)")
        if let data = d.data(forKey: "ghost.\(track.spec.id).\(carId)") {
            let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            var g: [GhostSample] = []
            var i = 0
            while i + 3 < floats.count {
                g.append(GhostSample(t: floats[i], x: floats[i + 1], y: floats[i + 2], h: floats[i + 3]))
                i += 4
            }
            ghostBest = g
        }
    }

    var multiplier: Int { min(5, 1 + Int(driftTime / 2.5)) }
    var currentLapTime: Double { running ? raceTime - lapStartTime : 0 }

    func start() {
        running = true
        raceTime = 0
        lapStartTime = 0
    }

    func showFlash(_ text: String, _ sub: String = "", color: RGB = RGB(1, 1, 1), time: Double = 1.8) {
        flash = (text, sub, color, raceTime + time)
    }

    func update(_ dt: Double, car: Car) {
        guard running else { return }
        raceTime += dt
        if track.isPad {
            // Kentällä ei kierroksia, suuntaa eikä haamua – vain driftipisteet.
            updateDrift(dt, car: car, onTrack: track.onPad(car.pos))
            return
        }
        guard let h = track.query(car.pos) else { return }
        let L = track.length
        var dS = h.s - lastS
        if dS > L / 2 { dS -= L } else if dS < -L / 2 { dS += L }
        if abs(dS) < 15 { lapDistance += dS }
        let crossed = lastS > L - 40 && h.s < 40 && dS > 0
        lastS = h.s
        if crossed && lapDistance > 0.8 * L {
            completeLap()
            lapDistance = h.s
        }

        // Väärä suunta
        let along = vdot(car.vel, track.tangent(atS: h.s))
        if along < -3 { wrongWay += dt } else { wrongWay = max(0, wrongWay - dt * 2) }

        // Haamun tallennus 30 Hz
        recTimer += dt
        if recTimer >= 1.0 / 30 {
            recTimer -= 1.0 / 30
            ghostRec.append(GhostSample(t: Float(raceTime - lapStartTime), x: Float(car.pos.x), y: Float(car.pos.y), h: Float(car.heading)))
        }

        updateDrift(dt, car: car, onTrack: h.dist <= track.halfWidth + track.curbWidth)
    }

    /// Driftipisteet: kulma × nopeus, kerroin kasvaa pitkissä ketjuissa.
    private func updateDrift(_ dt: Double, car: Car, onTrack: Bool) {
        let ang = abs(car.slipAngle)
        if car.impact > 3 && driftActive {
            driftActive = false
            if driftPoints * Double(multiplier) > 100 {
                showFlash("KOLARI!", "\(Int(driftPoints) * multiplier) pistettä meni", color: RGB(1, 0.3, 0.25), time: 1.2)
            }
            driftPoints = 0
        } else if car.speed > 8 && ang > 0.2 && ang < 1.6 && onTrack {
            if !driftActive { driftActive = true; driftPoints = 0; driftTime = 0 }
            driftTime += dt
            driftPoints += dt * car.speed * min(ang, 1.0) * 10
            driftGrace = 0.9
        } else if driftActive {
            driftGrace -= dt
            if !onTrack {
                driftActive = false
                if driftPoints * Double(multiplier) > 100 {
                    showFlash("ULOS RADALTA", "\(Int(driftPoints) * multiplier) pistettä meni", color: RGB(1, 0.5, 0.25), time: 1.2)
                }
                driftPoints = 0
            } else if driftGrace <= 0 {
                bankDrift()
            }
        }
    }

    private func bankDrift() {
        driftActive = false
        let pts = Int(driftPoints * Double(multiplier))
        guard pts > 20 else { return }
        driftTotal += pts
        if pts > bestDrift {
            bestDrift = pts
            UserDefaults.standard.set(pts, forKey: "drift.\(keyBase)")
            showFlash("+\(pts)", "PARAS DRIFTI!", color: RGB(1, 0.75, 0.2), time: 1.6)
        } else {
            showFlash("+\(pts)", "", color: RGB(1, 0.75, 0.2), time: 1.0)
        }
    }

    private func completeLap() {
        let t = raceTime - lapStartTime
        lastLap = t
        if sessionBest == nil || t < sessionBest! { sessionBest = t }
        if bestLap == nil || t < bestLap! {
            bestLap = t
            ghostBest = ghostRec
            let d = UserDefaults.standard
            d.set(t, forKey: "best.\(keyBase)")
            var floats: [Float] = []
            floats.reserveCapacity(ghostRec.count * 4)
            for g in ghostRec { floats += [g.t, g.x, g.y, g.h] }
            d.set(floats.withUnsafeBufferPointer { Data(buffer: $0) }, forKey: "ghost.\(keyBase)")
            showFlash(formatTime(t), "UUSI ENNÄTYS!", color: RGB(0.4, 1, 0.5), time: 2.5)
        } else {
            let diff = t - bestLap!
            showFlash(formatTime(t), String(format: "+%.3f", diff), color: RGB(1, 1, 1), time: 2.0)
        }
        ghostRec = []
        recTimer = 0
        lapStartTime = raceTime
        lap += 1
    }

    /// Haamun sijainti nykyisellä kierrosajalla.
    func ghostPose() -> (V2, Double)? {
        guard running, ghostBest.count > 2 else { return nil }
        let t = Float(raceTime - lapStartTime)
        let i = Int(t * 30)
        guard i >= 0, i + 1 < ghostBest.count else { return nil }
        var a = ghostBest[i], b = ghostBest[i + 1]
        // hae oikea väli, jos näytteet eivät ole tasan 30 Hz
        var j = i
        while j + 1 < ghostBest.count - 1 && ghostBest[j + 1].t < t { j += 1 }
        while j > 0 && ghostBest[j].t > t { j -= 1 }
        a = ghostBest[j]; b = ghostBest[min(j + 1, ghostBest.count - 1)]
        let span = max(1e-4, b.t - a.t)
        let u = Double(clamp((t - a.t) / span, 0, 1))
        let p = V2(Double(a.x), Double(a.y)) + (V2(Double(b.x), Double(b.y)) - V2(Double(a.x), Double(a.y))) * u
        let h = Double(a.h) + wrapAngle(Double(b.h - a.h)) * u
        return (p, h)
    }
}
