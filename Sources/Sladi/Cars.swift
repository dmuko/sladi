import Foundation

extension CarSpec {
    static let all: [CarSpec] = [karppa, sisu, ukkonen, routa]

    /// Kevyt takavetoinen coupe – helpoin sladiauto.
    static var karppa: CarSpec {
        var c = CarSpec()
        c.id = "karppa"; c.name = "Kärppä"
        c.blurb = "Kevyt takavetoinen kuppi. Paras sladiopettaja."
        c.mass = 980; c.length = 4.0; c.width = 1.70
        c.cgToFront = 1.15; c.cgToRear = 1.25; c.trackWidth = 1.42; c.cgHeight = 0.48
        c.wheelRadius = 0.29; c.wheelInertia = 1.0
        c.tire = TireModel(mu: 1.05, slide: 0.85, peakSlip: 0.11, peakAngle: 7.5 * .pi / 180)
        c.drive = .rwd
        c.torqueCurve = [V2(900, 115), V2(2500, 160), V2(4000, 185), V2(5500, 195), V2(6800, 178), V2(7600, 150)]
        c.idleRPM = 950; c.launchRPM = 4200; c.redlineRPM = 7600
        c.engineInertia = 0.12; c.engineBrake = 38
        c.gears = [3.45, 2.15, 1.50, 1.15, 0.92]; c.reverseGear = 3.4; c.finalDrive = 4.1
        c.brakeTorque = 3400; c.brakeBias = 0.64; c.handbrakeTorque = 2200
        c.maxSteer = 50 * .pi / 180; c.steerSpeed = 4.2
        c.dragCoef = 0.40
        c.cylinders = 4
        c.color = rgb(222, 72, 38); c.stripe = rgb(245, 240, 225)
        return c
    }

    /// Etuvetoinen kuumahatchi – pitävä, mutta perä irtoaa käsijarrulla ja kaasunnostolla.
    static var sisu: CarSpec {
        var c = CarSpec()
        c.id = "sisu"; c.name = "Sisu GTi"
        c.blurb = "Etuvetoinen kuumahatchi. Pito ensin, perä irti kaasua nostamalla."
        c.mass = 1120; c.length = 4.05; c.width = 1.76
        c.cgToFront = 1.0; c.cgToRear = 1.55; c.trackWidth = 1.50; c.cgHeight = 0.52
        c.wheelRadius = 0.30; c.wheelInertia = 1.1
        c.tire = TireModel(mu: 1.08, slide: 0.82, peakSlip: 0.11, peakAngle: 7.5 * .pi / 180)
        c.drive = .fwd
        c.torqueCurve = [V2(900, 150), V2(2000, 235), V2(3500, 280), V2(5000, 280), V2(6200, 250), V2(6900, 215)]
        c.idleRPM = 900; c.launchRPM = 3800; c.redlineRPM = 6900
        c.engineInertia = 0.14; c.engineBrake = 45
        c.gears = [3.3, 2.1, 1.5, 1.18, 0.95]; c.reverseGear = 3.3; c.finalDrive = 3.9
        c.brakeTorque = 3900; c.brakeBias = 0.70; c.handbrakeTorque = 2600
        c.maxSteer = 38 * .pi / 180; c.steerSpeed = 3.6
        c.dragCoef = 0.42
        c.cylinders = 4
        c.color = rgb(38, 104, 205); c.stripe = rgb(240, 240, 245)
        return c
    }

    /// Raskas V8-takaveto – paljon savua, vähän armoa.
    static var ukkonen: CarSpec {
        var c = CarSpec()
        c.id = "ukkonen"; c.name = "Ukkonen V8"
        c.blurb = "Raskas V8-takaveto. Kaasu on sladikytkin."
        c.mass = 1420; c.length = 4.6; c.width = 1.86
        c.cgToFront = 1.30; c.cgToRear = 1.42; c.trackWidth = 1.56; c.cgHeight = 0.52
        c.wheelRadius = 0.32; c.wheelInertia = 1.4
        c.tire = TireModel(mu: 1.04, slide: 0.85, peakSlip: 0.12, peakAngle: 8 * .pi / 180)
        c.drive = .rwd
        c.torqueCurve = [V2(800, 320), V2(2000, 440), V2(3500, 520), V2(4800, 510), V2(6000, 440), V2(6500, 400)]
        c.idleRPM = 800; c.launchRPM = 3000; c.redlineRPM = 6500
        c.engineInertia = 0.22; c.engineBrake = 70
        c.gears = [2.95, 1.95, 1.38, 1.0, 0.80]; c.reverseGear = 3.0; c.finalDrive = 3.55
        c.brakeTorque = 4800; c.brakeBias = 0.63; c.handbrakeTorque = 3000
        c.maxSteer = 45 * .pi / 180; c.steerSpeed = 3.8
        c.dragCoef = 0.46
        c.cylinders = 8
        c.color = rgb(245, 195, 30); c.stripe = rgb(25, 25, 25)
        return c
    }

    /// Nelivetoinen turbo – jäärata-ase.
    static var routa: CarSpec {
        var c = CarSpec()
        c.id = "routa"; c.name = "Routa 4x4"
        c.blurb = "Nelivetoinen turbo. Kotonaan lumella ja jäällä."
        c.mass = 1260; c.length = 4.3; c.width = 1.78
        c.cgToFront = 1.15; c.cgToRear = 1.45; c.trackWidth = 1.52; c.cgHeight = 0.50
        c.wheelRadius = 0.31; c.wheelInertia = 1.2
        c.tire = TireModel(mu: 1.06, slide: 0.83, peakSlip: 0.11, peakAngle: 7.5 * .pi / 180)
        c.drive = .awd(0.4)
        c.torqueCurve = [V2(900, 170), V2(2500, 330), V2(4000, 370), V2(5500, 350), V2(6500, 300), V2(7000, 270)]
        c.idleRPM = 900; c.launchRPM = 4000; c.redlineRPM = 7000
        c.engineInertia = 0.14; c.engineBrake = 50
        c.gears = [3.2, 2.05, 1.45, 1.12, 0.90]; c.reverseGear = 3.2; c.finalDrive = 4.0
        c.brakeTorque = 4200; c.brakeBias = 0.62; c.handbrakeTorque = 2600
        c.maxSteer = 42 * .pi / 180; c.steerSpeed = 3.9
        c.dragCoef = 0.43
        c.cylinders = 4
        c.color = rgb(232, 236, 238); c.stripe = rgb(30, 160, 90)
        return c
    }
}
