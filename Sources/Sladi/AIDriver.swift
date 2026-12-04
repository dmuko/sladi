import Foundation

/// Yksinkertainen tekoälykuski: "pure pursuit" -ohjaus keskilinjalle ja nopeus kaarevuuden mukaan.
/// Käytetään testeissä, kuvakaappauksissa ja tulevien vastustajien pohjana.
final class AIDriver {
    var gripFactor = 0.82
    var lineOffset = 0.0
    private var stuckTime = 0.0
    private var reverseTime = 0.0
    private let dt = 1.0 / 120

    func input(car: Car, track: Track) -> DriverInput {
        var inp = DriverInput()
        guard let h = track.query(car.pos) else { return inp }
        let v = car.speed

        // Jumissa (esim. pyörähdyksen jälkeen seinää vasten): peruuta kääntäen
        let facing = vdot(car.forward, track.tangent(atS: h.s))
        if reverseTime > 0 {
            reverseTime -= dt
            inp.brake = 1
            let side: Double = h.lat > 0 ? 1 : -1
            inp.steerAngle = (facing > 0 ? side : -side) * car.spec.maxSteer
            return inp
        }
        if v < 1.0 && car.gear >= 0 { stuckTime += dt } else { stuckTime = 0 }
        if stuckTime > 1.5 {
            stuckTime = 0
            reverseTime = 1.6
        }
        let Ld = 7 + v * 0.45
        let target = track.point(atS: h.s + Ld) + track.tangent(atS: h.s + Ld).perp * lineOffset
        let toT = target - car.pos
        let alpha = wrapAngle(toT.angle - car.heading)
        let wb = car.spec.cgToFront + car.spec.cgToRear
        let delta = atan(2 * wb * sin(alpha) / max(Ld, 1))
        // Vastaohjaus: lisätään etuakselin luistokulma (kuten ohjausavustin)
        let lv = car.localVel
        let beta = lv.x > 2 ? atan2(lv.y + car.yawRate * car.spec.cgToFront, lv.x) : 0
        inp.steerAngle = clamp(delta + beta, -car.spec.maxSteer, car.spec.maxSteer)

        let muEff = car.spec.tire.mu * track.road.props.mu
        let g = 9.81
        var vmax = 90.0
        var d = 0.0
        while d < 140 {
            let k = abs(track.curvature(atS: h.s + d))
            let vc = (gripFactor * muEff * g / max(k, 1e-4)).squareRoot()
            vmax = min(vmax, (vc * vc + 2 * 0.7 * muEff * g * d).squareRoot())
            d += 3
        }
        // Luistonesto: kaasu pois, jos vetopyörät sutivat tai perä lähtee
        let slipping = car.drivenSlip > 0.25 || abs(car.slipAngle) > 0.14
        if v < vmax - 0.5 {
            inp.throttle = slipping ? 0.2 : 1
        } else if v > vmax + 1.5 {
            inp.brake = clamp((v - vmax) / 4, 0.3, 1)
        } else {
            inp.throttle = 0.35
        }
        return inp
    }
}
