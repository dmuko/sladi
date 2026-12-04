import Foundation

/// Pelituntuman säädöt. Jokaisessa on muutama pykälä; keskimmäinen (oletus) on auton oma tuntuma.
/// Säädöt koskevat kaikkia autoja ja tallentuvat UserDefaultsiin.
struct TuningParam {
    let key: String
    let name: String
    let help: String
    let labels: [String]
    let def: Int
}

enum Tuning {
    static let grip = 0, balance = 1, slide = 2, power = 3, weight = 4, steering = 5, assist = 6

    static let params: [TuningParam] = [
        TuningParam(key: "grip", name: "PITO",
                    help: "Renkaiden kokonaispito. Vähemmällä pidolla auto sladaa jo pienemmillä nopeuksilla.",
                    labels: ["liukas", "vähäinen", "normaali", "hyvä", "tarrautuva"], def: 2),
        TuningParam(key: "balance", name: "TASAPAINO",
                    help: "Etu- ja takarenkaiden pidon suhde. Aliohjaava auto puskee keulalla, yliohjaava kääntyy perä edellä.",
                    labels: ["paljon aliohjaava", "aliohjaava", "neutraali", "yliohjaava", "paljon yliohjaava"], def: 2),
        TuningParam(key: "slide", name: "LUISTON LUONNE",
                    help: "Kuinka paljon pito putoaa, kun rengas ylittää rajansa. Pehmeä drifti on helpompi pitää ja korjata.",
                    labels: ["terävä", "napakka", "normaali", "pehmeä", "kelluva"], def: 2),
        TuningParam(key: "power", name: "TEHO",
                    help: "Moottorin vääntö. Enemmän tehoa = takapää irtoaa kaasulla helpommin.",
                    labels: ["laimea", "kevyt", "normaali", "vahva", "hurja"], def: 2),
        TuningParam(key: "weight", name: "PAINONSIIRTO",
                    help: "Jousituksen tuntu. Pehmeä siirtää painoa enemmän: perä kevenee jarrutuksessa ja kaasua nostaessa.",
                    labels: ["jäykkä", "kireä", "normaali", "pehmeä", "keinuva"], def: 2),
        TuningParam(key: "steering", name: "OHJAUSNOPEUS",
                    help: "Kuinka nopeasti pyörät kääntyvät näppäintä painettaessa.",
                    labels: ["hidas", "rauhallinen", "normaali", "nopea", "terävä"], def: 2),
        TuningParam(key: "assist", name: "OHJAUSAPU",
                    help: "Pois: suora ohjaus. Kevyt: pyörät hakeutuvat luiston suuntaan. Normaali: + drifti hallitaan kaasulla. Vahva: + vielä vakaampi drifti.",
                    labels: ["pois", "kevyt", "normaali", "vahva"], def: 2),
    ]

    private static let d = UserDefaults.standard

    static func value(_ i: Int) -> Int {
        let p = params[i]
        guard d.object(forKey: "tune.\(p.key)") != nil else { return p.def }
        return clamp(d.integer(forKey: "tune.\(p.key)"), 0, p.labels.count - 1)
    }

    static func set(_ i: Int, _ v: Int) {
        d.set(clamp(v, 0, params[i].labels.count - 1), forKey: "tune.\(params[i].key)")
    }

    static func resetAll() {
        for p in params { d.removeObject(forKey: "tune.\(p.key)") }
    }

    static var isDefault: Bool { params.indices.allSatisfy { value($0) == params[$0].def } }

    /// Ennätykset pidetään erillään, jos säädöt poikkeavat oletuksista.
    static var recordSuffix: String {
        isDefault ? "" : ".t" + params.indices.map { String(value($0)) }.joined()
    }

    static var assistLevel: Int { value(assist) }

    /// Palauttaa auton tiedot säädöillä muokattuna.
    static func apply(_ base: CarSpec, values: [Int]? = nil) -> CarSpec {
        let value: (Int) -> Int = { i in values?[i] ?? Tuning.value(i) }
        var s = base
        let gripMul = [0.80, 0.90, 1.0, 1.10, 1.22][value(grip)]
        s.tire.mu *= gripMul

        let (f, r) = [(0.84, 1.08), (0.92, 1.04), (1.0, 1.0), (1.04, 0.93), (1.08, 0.86)][value(balance)]
        s.frontGrip = f
        s.rearGrip = r

        s.tire.slide = min(0.97, s.tire.slide + [-0.12, -0.06, 0, 0.05, 0.09][value(slide)])

        let powerMul = [0.70, 0.85, 1.0, 1.20, 1.45][value(power)]
        s.torqueCurve = s.torqueCurve.map { V2($0.x, $0.y * powerMul) }

        let w = value(weight)
        s.cgHeight *= [0.5, 0.75, 1.0, 1.25, 1.5][w]
        s.loadLag = [0.04, 0.06, 0.08, 0.11, 0.14][w]

        s.steerSpeed *= [0.6, 0.8, 1.0, 1.25, 1.55][value(steering)]
        return s
    }
}
