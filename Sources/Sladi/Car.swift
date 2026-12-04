import Foundation

// MARK: - Pinnat ja maailma

enum Surface: Int {
    case asphalt, curb, grass, concrete, oil, packedSnow, deepSnow, wall

    struct Props {
        let mu: Double      // kitkakerroin suhteessa asfalttiin
        let roll: Double    // vierintävastuksen kerroin
        let hard: Bool      // jättää kumijäljen / savuaa
    }

    var props: Props {
        switch self {
        case .asphalt: return Props(mu: 1.00, roll: 1.0, hard: true)
        case .curb: return Props(mu: 0.92, roll: 1.6, hard: true)
        case .grass: return Props(mu: 0.58, roll: 6.0, hard: false)
        case .concrete: return Props(mu: 0.93, roll: 1.0, hard: true)
        case .oil: return Props(mu: 0.22, roll: 1.0, hard: false)
        case .packedSnow: return Props(mu: 0.46, roll: 1.6, hard: false)
        case .deepSnow: return Props(mu: 0.36, roll: 9.0, hard: false)
        case .wall: return Props(mu: 0.50, roll: 3.0, hard: false)
        }
    }
}

protocol World {
    func surface(at p: V2) -> Surface
    /// Palauttaa törmäysnormaalin (osoittaa sallitulle alueelle) ja tunkeuman, jos piste on seinän sisällä.
    func wallContact(_ p: V2) -> (normal: V2, depth: Double)?
}

// MARK: - Rengasmalli

/// Yksinkertaistettu "normalisoidun yhdistetyn luiston" rengasmalli.
/// Pitkittäis- ja sivuluisto skaalataan huippuarvoillaan, ja voima jaetaan kitkaympyrän mukaan.
/// Huipun jälkeen pito laskee liukukitkaan (slide) – tästä syntyy driftauksen luonne.
struct TireModel {
    var mu = 1.05
    var slide = 0.80
    var peakSlip = 0.11
    var peakAngle = 7.5 * Double.pi / 180

    @inline(__always) func curve(_ s: Double) -> Double {
        if s <= 1 { return s * (1.5 - 0.5 * s * s) }
        return slide + (1 - slide) * exp(-(s - 1) * 1.3)
    }
}

enum DriveLayout {
    case rwd, fwd, awd(Double)

    var frontShare: Double {
        switch self {
        case .rwd: return 0
        case .fwd: return 1
        case .awd(let f): return f
        }
    }

    var label: String {
        switch self {
        case .rwd: return "takaveto"
        case .fwd: return "etuveto"
        case .awd: return "neliveto"
        }
    }
}

// MARK: - Auton tekniset tiedot

struct CarSpec {
    var id = "car"
    var name = "Auto"
    var blurb = ""
    var mass = 1000.0
    var length = 4.0
    var width = 1.75
    var cgToFront = 1.2
    var cgToRear = 1.3
    var trackWidth = 1.5
    var cgHeight = 0.5
    var wheelRadius = 0.30
    var wheelInertia = 1.2
    var tire = TireModel()
    var drive = DriveLayout.rwd
    var torqueCurve: [V2] = [V2(1000, 120), V2(4000, 180), V2(7000, 150)]  // (rpm, Nm)
    var idleRPM = 900.0
    var launchRPM = 3500.0
    var redlineRPM = 7000.0
    var engineInertia = 0.15
    var engineBrake = 45.0
    var gears: [Double] = [3.5, 2.2, 1.5, 1.15, 0.92]
    var reverseGear = 3.4
    var finalDrive = 4.1
    var efficiency = 0.88
    var shiftTime = 0.15
    var brakeTorque = 3400.0
    var brakeBias = 0.65
    var handbrakeTorque = 2200.0
    var maxSteer = 34 * Double.pi / 180
    var steerSpeed = 3.2
    var dragCoef = 0.40
    var rollRes = 0.013
    var frontGrip = 1.0    // säätö: aliohjaus/yliohjaus
    var rearGrip = 1.0
    var loadLag = 0.08     // painonsiirron viive (jousitus)
    var cylinders = 4
    var color = RGB(0.85, 0.25, 0.15)
    var stripe = RGB(0.95, 0.95, 0.95)

    func torque(at rpm: Double) -> Double {
        let c = torqueCurve
        if rpm <= c[0].x { return c[0].y }
        for i in 1..<c.count where rpm <= c[i].x {
            let t = (rpm - c[i - 1].x) / (c[i].x - c[i - 1].x)
            return lerp(c[i - 1].y, c[i].y, t)
        }
        return c[c.count - 1].y
    }

    var horsepower: Int {
        var best = 0.0
        var r = idleRPM
        while r <= redlineRPM {
            best = max(best, torque(at: r) * r * 2 * .pi / 60 / 745.7)
            r += 50
        }
        return Int(best.rounded())
    }
}

struct DriverInput {
    var throttle = 0.0
    var brake = 0.0
    var steer = 0.0          // -1...1, positiivinen = vasemmalle
    var handbrake = false
    var shiftUp = false
    var shiftDown = false
    var steerAngle: Double?  // tekoälyn suora pyöränkulma
}

struct Wheel {
    var local: V2
    var omega = 0.0
    var load = 0.0
    var staticLoad = 0.0
    var tireTorque = 0.0
    var frictionTorque = 0.0
    var slipSpeed = 0.0
    var slipNorm = 0.0
    var surface = Surface.asphalt
    var worldPos = V2.zero
}

// MARK: - Auto

final class Car {
    let spec: CarSpec
    var pos = V2.zero
    var heading = 0.0
    var vel = V2.zero
    var yawRate = 0.0
    var prevPos = V2.zero
    var prevHeading = 0.0

    var steer = 0.0
    var wheels: [Wheel]
    var gear = 1
    var rpm: Double
    var engaged = false
    var shiftTimer = 0.0
    var shiftCooldown = 0.0
    var reverseHold = 0.0
    var accelLocal = V2.zero
    var throttle = 0.0
    var brake = 0.0
    var handbrake = 0.0
    var autoGearbox = true
    /// 0 = pois, 1 = kevyt, 2 = normaali, 3 = vahva
    var assistLevel = 2
    var impact = 0.0
    var drivenSlip = 0.0

    let Iz: Double
    let tanPeak: Double
    let bodyOffset: Double
    let collisionPoints: [V2]

    init(spec: CarSpec) {
        self.spec = spec
        rpm = spec.idleRPM
        Iz = spec.mass * (spec.length * spec.length + spec.width * spec.width) / 12 * 1.1
        tanPeak = tan(spec.tire.peakAngle)
        bodyOffset = (spec.cgToFront - spec.cgToRear) * 0.5
        let tw = spec.trackWidth / 2
        let L = spec.cgToFront + spec.cgToRear
        let fS = spec.mass * 9.81 * spec.cgToRear / L * 0.5
        let rS = spec.mass * 9.81 * spec.cgToFront / L * 0.5
        wheels = [
            Wheel(local: V2(spec.cgToFront, tw), staticLoad: fS),
            Wheel(local: V2(spec.cgToFront, -tw), staticLoad: fS),
            Wheel(local: V2(-spec.cgToRear, tw), staticLoad: rS),
            Wheel(local: V2(-spec.cgToRear, -tw), staticLoad: rS),
        ]
        let hl = spec.length * 0.5, hw = spec.width * 0.5
        let o = bodyOffset
        collisionPoints = [
            V2(o + hl * 0.97, hw * 0.86), V2(o + hl * 0.97, -hw * 0.86),
            V2(o - hl * 0.97, hw * 0.86), V2(o - hl * 0.97, -hw * 0.86),
            V2(o + hl, 0), V2(o - hl, 0),
            V2(o + hl * 0.55, hw), V2(o + hl * 0.55, -hw),
            V2(o - hl * 0.55, hw), V2(o - hl * 0.55, -hw),
            V2(o, hw), V2(o, -hw),
        ]
        for i in 0..<4 { wheels[i].load = wheels[i].staticLoad }
    }

    /// Siirtää autoa muuttamatta sen liiketilaa (harjoittelukentän reunan yli kulku).
    func translate(by d: V2) {
        pos += d
        prevPos += d
        for i in 0..<wheels.count { wheels[i].worldPos += d }
    }

    func reset(pos p: V2, heading h: Double) {
        pos = p; prevPos = p
        heading = h; prevHeading = h
        vel = .zero; yawRate = 0; steer = 0
        accelLocal = .zero
        throttle = 0; brake = 0; handbrake = 0
        gear = 1; rpm = spec.idleRPM
        for i in 0..<4 { wheels[i].omega = 0; wheels[i].load = wheels[i].staticLoad }
    }

    var speed: Double { vel.len }
    var forward: V2 { V2.dir(heading) }
    var localVel: V2 {
        let f = forward
        return V2(vdot(vel, f), vdot(vel, f.perp))
    }
    /// Kulma auton suunnan ja liikesuunnan välillä (positiivinen = perä liukuu oikealle).
    var slipAngle: Double {
        let lv = localVel
        guard lv.x > 1 else { return 0 }
        return atan2(lv.y, lv.x)
    }

    var gearRatio: Double {
        if gear > 0 { return spec.gears[gear - 1] * spec.finalDrive }
        if gear < 0 { return -spec.reverseGear * spec.finalDrive }
        return 0
    }

    var drivenOmega: Double {
        let fs = spec.drive.frontShare
        return fs * 0.5 * (wheels[0].omega + wheels[1].omega)
            + (1 - fs) * 0.5 * (wheels[2].omega + wheels[3].omega)
    }

    private func engineBrakeTorque(_ r: Double) -> Double {
        spec.engineBrake * (0.35 + 0.65 * r / spec.redlineRPM)
    }

    func setGear(_ g: Int) {
        guard g != gear else { return }
        gear = g
        shiftTimer = spec.shiftTime
        shiftCooldown = 0.45
    }

    /// Lähtölaskennan aikana: moottori kiertää vapaasti.
    func freeRev(throttleInput: Double, dt: Double) {
        throttle = approach(throttle, throttleInput, dt * 5)
        let target = spec.idleRPM + throttle * (spec.redlineRPM - spec.idleRPM)
        rpm += (target - rpm) * min(1, dt * (target > rpm ? 7 : 4))
    }

    // MARK: Ohjaimet (ajetaan kiinteällä 120 Hz tahdilla)

    func updateControls(_ inp: DriverInput, dt: Double) {
        let lv = localVel
        shiftTimer = max(0, shiftTimer - dt)
        shiftCooldown = max(0, shiftCooldown - dt)

        // Kaasu/jarru ja peruutus: pysähdyksissä jarrun pito vaihtaa peruutukselle.
        var wantT = 0.0, wantB = 0.0
        if gear >= 0 {
            wantT = inp.throttle; wantB = inp.brake
            if inp.brake > 0.5 && inp.throttle < 0.1 && lv.x < 0.4 {
                reverseHold += dt
                if reverseHold > 0.3 { setGear(-1); reverseHold = 0 }
            } else { reverseHold = 0 }
        } else {
            wantT = inp.brake; wantB = inp.throttle
            if inp.throttle > 0.5 && inp.brake < 0.1 && lv.x > -0.4 {
                reverseHold += dt
                if reverseHold > 0.3 { setGear(1); reverseHold = 0 }
            } else { reverseHold = 0 }
        }
        // Digitaalinen näppäin -> pehmeä ramppi
        throttle = approach(throttle, wantT, dt * (wantT > throttle ? 4.5 : 9))
        brake = approach(brake, wantB, dt * 7)
        handbrake = approach(handbrake, inp.handbrake ? 1 : 0, dt * 14)

        if gear >= 1 {
            if autoGearbox {
                autoShift()
            } else {
                if inp.shiftUp && gear < spec.gears.count { setGear(gear + 1) }
                if inp.shiftDown && gear > 1 { setGear(gear - 1) }
            }
        }

        // Ohjaus: nopeusherkkä raja. Avustin lisää ohjauskulmaan etuakselin liikesuunnan
        // (pyörät kääntyvät "itsestään" luiston suuntaan, kuten oikeassa autossa casterin ansiosta).
        let speed = vel.len
        var target: Double
        if let a = inp.steerAngle {
            target = a
        } else if assistLevel > 0 && lv.x > -1 {
            // Avustin: ohjauskulma mitataan etuakselin liikesuunnasta. Vauhdissa näppäin kääntää
            // pyörät vain renkaan pidon huippuun asti (ei kyntämistä), hitaasti täyteen lukkoon.
            let vfy = lv.y + yawRate * spec.cgToFront
            let w = smoothstep(1.0, 3.0, lv.x)
            let beta = clamp(atan2(vfy, max(lv.x, 0.1)), -spec.maxSteer, spec.maxSteer) * w
            var grip = spec.tire.peakAngle * [1.35, 1.6, 1.35, 1.2][assistLevel]
            // Driftissä (takapää liukuu) sisäänpäin ohjaava näppäin antaa etupäälle vain osittaisen pidon,
            // jolloin driftikulmaa säädetään kaasulla. Vastaohjaus saa aina täyden pidon.
            let rearSat = smoothstep(0.9, 1.8, 0.5 * (wheels[2].slipNorm + wheels[3].slipNorm))
            let driftGrip = [1.0, 1.0, 0.45, 0.3][assistLevel]
            if inp.steer * yawRate > 0 { grip *= lerp(1.0, driftGrip, rearSat) }
            let limit = lerp(spec.maxSteer, grip, smoothstep(2.5, 7, speed))
            target = clamp(beta + inp.steer * limit, -spec.maxSteer, spec.maxSteer)
        } else {
            let limit = spec.maxSteer * max(0.32, 1 / (1 + speed * speed / 500))
            target = inp.steer * (lv.x < -1 ? spec.maxSteer : limit)
        }
        let rate = (inp.steer != 0 && abs(target) > abs(steer)) ? spec.steerSpeed : spec.steerSpeed * 1.5
        steer = approach(steer, target, rate * dt)
    }

    private func autoShift() {
        guard shiftTimer <= 0, shiftCooldown <= 0, handbrake < 0.2 else { return }
        let perRatio = abs(drivenOmega) * spec.finalDrive * 60 / (2 * .pi)
        let rpmNow = perRatio * spec.gears[gear - 1]
        // Sutiessa (drifti) pidetään vaihde rajoittimelle asti, muuten vaihdetaan hieman ennen.
        let upAt = drivenSlip < 0.2 ? 0.94 : 0.985
        if gear < spec.gears.count && rpmNow > spec.redlineRPM * upAt && throttle > 0.3 {
            setGear(gear + 1)
        } else if gear > 1 {
            let lower = perRatio * spec.gears[gear - 2]
            if lower < spec.redlineRPM * 0.78 && rpmNow < spec.redlineRPM * 0.48 { setGear(gear - 1) }
        }
    }

    // MARK: Fysiikka-alivaihe

    func step(_ dt: Double, world: World) {
        let s = spec
        let L = s.cgToFront + s.cgToRear

        // Painonsiirto (suodatetusta kiihtyvyydestä – mallintaa jousituksen viiveen)
        let dLong = s.mass * accelLocal.x * s.cgHeight / L * 0.5
        let dLat = s.mass * accelLocal.y * s.cgHeight / s.trackWidth
        let rf = 0.55
        wheels[0].load = wheels[0].staticLoad - dLong - dLat * rf
        wheels[1].load = wheels[1].staticLoad - dLong + dLat * rf
        wheels[2].load = wheels[2].staticLoad + dLong - dLat * (1 - rf)
        wheels[3].load = wheels[3].staticLoad + dLong + dLat * (1 - rf)
        for i in 0..<4 { wheels[i].load = max(wheels[i].load, wheels[i].staticLoad * 0.05) }

        // Voimansiirto: kytkin luistaa lähdössä, muuten moottori on lukittu vetopyöriin.
        let fs = s.drive.frontShare, rs = 1 - fs
        let G = gearRatio
        let declutch = shiftTimer > 0 || gear == 0 || (handbrake > 0.3 && rs > 0)
        var axleTorque = 0.0, reflected = 0.0
        if declutch || G == 0 {
            let target = s.idleRPM + throttle * (s.redlineRPM * 1.02 - s.idleRPM)
            rpm += (target - rpm) * min(1, dt * (target > rpm ? 6 : 4))
            engaged = false
        } else {
            let signedRPM = drivenOmega * G * 60 / (2 * .pi)
            let engageRPM = s.idleRPM + throttle * (s.launchRPM - s.idleRPM)
            if signedRPM >= engageRPM {
                engaged = true
                rpm = signedRPM
                var te = throttle * s.torque(at: rpm) - (1 - throttle) * engineBrakeTorque(rpm)
                if rpm >= s.redlineRPM { te = -engineBrakeTorque(rpm) }  // kierrosrajoitin
                axleTorque = te * G * s.efficiency
                reflected = s.engineInertia * G * G
            } else {
                engaged = false
                rpm += (engageRPM - rpm) * min(1, dt * 8)
                axleTorque = throttle * s.torque(at: engageRPM) * G * s.efficiency
            }
        }

        // Renkaat
        var F = V2.zero
        var T = 0.0
        let R = s.wheelRadius
        var slipAcc = 0.0, slipW = 0.0
        for i in 0..<4 {
            let isFront = i < 2
            let r = wheels[i].local.rotated(heading)
            let wp = pos + r
            let vw = vel + V2(-r.y, r.x) * yawRate
            let ang = heading + (isFront ? steer : 0)
            let wf = V2.dir(ang), wl = wf.perp
            let vx = vdot(vw, wf), vy = vdot(vw, wl)
            let surf = world.surface(at: wp)
            let sp = surf.props
            let load = wheels[i].load

            let denom = max(abs(vx), 3.5)
            let kappa = (wheels[i].omega * R - vx) / denom
            let sx = kappa / s.tire.peakSlip
            let sy = (vy / denom) / tanPeak
            let sn = (sx * sx + sy * sy).squareRoot()
            // Kuormaherkkyys: kuormitettu rengas saa suhteessa vähemmän pitoa
            let loadSens = clamp(1 - 0.1 * (load / wheels[i].staticLoad - 1), 0.75, 1.1)
            let mu = s.tire.mu * sp.mu * loadSens * (isFront ? s.frontGrip : s.rearGrip)
            var fx = 0.0, fy = 0.0
            if sn > 1e-9 {
                let f = mu * load * s.tire.curve(sn)
                fx = f * sx / sn
                fy = -f * sy / sn
            }
            let fw = wf * fx + wl * fy
            F += fw
            T += vcross(r, fw)

            wheels[i].tireTorque = -fx * R
            var fr = s.rollRes * sp.roll * load * R
            fr += brake * s.brakeTorque * (isFront ? s.brakeBias : 1 - s.brakeBias) * 0.5
            if !isFront { fr += handbrake * s.handbrakeTorque * 0.5 }
            wheels[i].frictionTorque = fr
            wheels[i].surface = surf
            wheels[i].worldPos = wp
            wheels[i].slipSpeed = hypot(wheels[i].omega * R - vx, vy)
            wheels[i].slipNorm = sn

            let share = isFront ? fs : rs
            if share > 0 { slipAcc += kappa * share; slipW += share }
        }
        drivenSlip = slipW > 0 ? slipAcc / slipW : 0

        // Pyörien pyörimisnopeudet. Vetoakseli on lukittu (lukkotasauspyörästö).
        for axle in 0..<2 {
            let a = axle * 2, b = a + 1
            let share = axle == 0 ? fs : rs
            if share > 0 {
                let I = 2 * s.wheelInertia + reflected * share
                var om = 0.5 * (wheels[a].omega + wheels[b].omega)
                om += (wheels[a].tireTorque + wheels[b].tireTorque + axleTorque * share) / I * dt
                let fr = (wheels[a].frictionTorque + wheels[b].frictionTorque) / I * dt
                om = abs(om) <= fr ? 0 : om - (om > 0 ? fr : -fr)
                wheels[a].omega = om
                wheels[b].omega = om
            } else {
                integrateFreeWheel(a, dt)
                integrateFreeWheel(b, dt)
            }
        }

        // Kori
        F += -vel * (s.dragCoef * vel.len)
        let acc = F / s.mass
        vel += acc * dt
        yawRate += T / Iz * dt
        pos += vel * dt
        heading += yawRate * dt

        let f2 = V2.dir(heading)
        let al = V2(vdot(acc, f2), vdot(acc, f2.perp))
        accelLocal += (al - accelLocal) * min(1, dt / s.loadLag)

        resolveWalls(world)
    }

    @inline(__always) private func integrateFreeWheel(_ i: Int, _ dt: Double) {
        let I = spec.wheelInertia
        var om = wheels[i].omega + wheels[i].tireTorque / I * dt
        let fr = wheels[i].frictionTorque / I * dt
        om = abs(om) <= fr ? 0 : om - (om > 0 ? fr : -fr)
        wheels[i].omega = om
    }

    private func resolveWalls(_ world: World) {
        let invM = 1 / spec.mass, invI = 1 / Iz
        for lp in collisionPoints {
            let r = lp.rotated(heading)
            guard let c = world.wallContact(pos + r) else { continue }
            pos += c.normal * c.depth
            let vC = vel + V2(-r.y, r.x) * yawRate
            let vn = vdot(vC, c.normal)
            if vn < 0 {
                let rn = vcross(r, c.normal)
                let j = -(1 + 0.3) * vn / (invM + rn * rn * invI)
                let t = c.normal.perp
                let vt = vdot(vC, t)
                let rt = vcross(r, t)
                let jt = clamp(-vt / (invM + rt * rt * invI), -0.3 * j, 0.3 * j)
                let J = c.normal * j + t * jt
                vel += J * invM
                yawRate += vcross(r, J) * invI
                impact = max(impact, -vn)
            }
        }
    }
}
