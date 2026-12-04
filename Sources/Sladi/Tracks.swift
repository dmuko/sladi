import Foundation

extension TrackSpec {
    static let all: [TrackSpec] = [summer, harbor, ice, practice]

    static let summer = TrackSpec(
        id: "kesapuisto",
        name: "Kesäpuisto",
        blurb: "Nopea puistorata: nurmea, rengasvalleja ja pari öljyläikkää.",
        theme: .summer,
        points: [
            V2(-20, -80), V2(60, -80), V2(110, -70), V2(130, -35), V2(115, 0),
            V2(70, 10), V2(40, 30), V2(45, 65), V2(90, 80), V2(120, 100),
            V2(110, 130), V2(60, 140), V2(-40, 140), V2(-90, 125), V2(-110, 90),
            V2(-85, 55), V2(-40, 45), V2(-30, 15), V2(-70, 0), V2(-120, -20),
            V2(-135, -55), V2(-100, -80),
        ],
        width: 12,
        runoff: 8,
        oil: [
            OilSpec(fraction: 0.34, lat: 2.0, radius: 2.3),
            OilSpec(fraction: 0.72, lat: -3.0, radius: 2.7),
        ]
    )

    static let harbor = TrackSpec(
        id: "satama",
        name: "Satama",
        blurb: "Tekninen laiturirata. Betonia, jyrkkiä kulmia ja öljyä joka mutkassa.",
        theme: .harbor,
        points: [
            V2(0, 0), V2(140, 0), V2(160, 15), V2(160, 60), V2(145, 75),
            V2(100, 75), V2(85, 90), V2(85, 130), V2(70, 145), V2(20, 145),
            V2(5, 130), V2(5, 100), V2(-10, 85), V2(-60, 85), V2(-75, 100),
            V2(-75, 140), V2(-90, 155), V2(-140, 155), V2(-155, 140), V2(-155, 15),
            V2(-140, 0),
        ],
        width: 13,
        runoff: 5,
        oil: [
            OilSpec(fraction: 0.10, lat: -2.5, radius: 2.4),
            OilSpec(fraction: 0.27, lat: 3.0, radius: 3.0),
            OilSpec(fraction: 0.46, lat: 0.0, radius: 2.6),
            OilSpec(fraction: 0.63, lat: -3.5, radius: 2.8),
            OilSpec(fraction: 0.86, lat: 2.5, radius: 3.2),
        ]
    )

    static let ice = TrackSpec(
        id: "jaarata",
        name: "Jäärata",
        blurb: "Pitkiä pyyhkäiseviä kaarteita pakkaslumella. Sladi on ainoa tapa ajaa.",
        theme: .ice,
        points: [
            V2(0, 0), V2(80, -10), V2(140, 10), V2(170, 60), V2(150, 110),
            V2(100, 120), V2(60, 95), V2(20, 100), V2(-10, 140), V2(-60, 150),
            V2(-110, 120), V2(-130, 70), V2(-100, 30), V2(-60, 20),
        ],
        width: 14,
        runoff: 9
    )

    static let practice = TrackSpec(
        id: "harjoittelu",
        name: "Harjoittelukenttä",
        blurb: "Iso asfalttikenttä ilman seiniä: ympyrät, kahdeksikko ja pujottelu. Reunan yli ajaessa tulet toiselta puolelta takaisin.",
        theme: .summer,
        // Maalattu ohjauslenkki (ellipsi), jota tekoäly ja lähtöpaikka käyttävät.
        points: (0..<20).map { i in
            let a = -Double.pi / 2 + 2 * .pi * Double(i) / 20
            return V2(95 * cos(a), 55 * sin(a))
        },
        width: 12,
        runoff: 8,
        pad: V2(150, 110)
    )
}
