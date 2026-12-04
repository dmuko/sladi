import Foundation
import GameController

/// Peliohjaimen tila yhdellä ruudunpäivityksellä. Napinpainallukset ovat reunoja (true vain painohetkellä).
struct PadState {
    var connected = false
    var name = ""
    // jatkuvat
    var steer = 0.0        // -1...1, positiivinen = vasemmalle
    var throttle = 0.0
    var brake = 0.0
    var handbrake = false
    // pelin reunat
    var shiftUp = false
    var shiftDown = false
    var camera = false
    var restart = false
    var pause = false
    var menu = false
    // valikkojen reunat
    var confirm = false
    var back = false
    var navUp = false
    var navDown = false
    var navLeft = false
    var navRight = false
}

/// Xbox-, PlayStation- ym. ohjaimet GameController-kehyksen kautta.
///
/// Pelissä: vasen tikku / ristiohjain ohjaa, RT kaasu, LT jarru, A käsijarru,
/// RB/LB vaihteet, X kamera, Y alusta, ≡ tauko, ⧉ valikkoon.
final class Gamepad {
    static let shared = Gamepad()

    private var prev: [String: Bool] = [:]
    private var observers: [NSObjectProtocol] = []
    private(set) var lastEvent: String?

    private init() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] n in
            let c = n.object as? GCController
            self?.lastEvent = "\(c?.vendorName ?? "Peliohjain") yhdistetty"
        })
        observers.append(nc.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.lastEvent = "Peliohjain irrotettu"
        })
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
    }

    /// Lukee ja tyhjentää viimeisimmän yhdistämisilmoituksen.
    func takeEvent() -> String? {
        defer { lastEvent = nil }
        return lastEvent
    }

    private var controller: GCController? {
        if let c = GCController.current, c.extendedGamepad != nil { return c }
        return GCController.controllers().first { $0.extendedGamepad != nil }
    }

    private func edge(_ key: String, _ pressed: Bool) -> Bool {
        let was = prev[key] ?? false
        prev[key] = pressed
        return pressed && !was
    }

    /// Kutsutaan kerran ruudunpäivityksessä.
    func poll() -> PadState {
        var s = PadState()
        guard let c = controller, let g = c.extendedGamepad else {
            prev.removeAll()
            return s
        }
        s.connected = true
        s.name = c.vendorName ?? "Peliohjain"

        // Ohjaus: kuollut alue ja loiva käyrä tarkkuuden vuoksi
        let lx = Double(g.leftThumbstick.xAxis.value)
        let dz = 0.10
        let ax = max(0, (abs(lx) - dz) / (1 - dz))
        var steer = -(lx < 0 ? -1.0 : 1.0) * pow(ax, 1.35)
        if g.dpad.left.isPressed { steer = 1 }
        if g.dpad.right.isPressed { steer = -1 }
        s.steer = clamp(steer, -1, 1)

        s.throttle = Double(g.rightTrigger.value)
        s.brake = Double(g.leftTrigger.value)
        s.handbrake = g.buttonA.isPressed

        s.shiftUp = edge("rb", g.rightShoulder.isPressed)
        s.shiftDown = edge("lb", g.leftShoulder.isPressed)
        s.camera = edge("x", g.buttonX.isPressed)
        s.restart = edge("y", g.buttonY.isPressed)
        s.pause = edge("menu", g.buttonMenu.isPressed)
        s.menu = edge("options", g.buttonOptions?.isPressed ?? false)

        // Valikot: A valitsee, B takaisin, ristiohjain tai tikku liikkuu
        s.confirm = edge("a", g.buttonA.isPressed)
        s.back = edge("b", g.buttonB.isPressed)
        let ly = Double(g.leftThumbstick.yAxis.value)
        s.navUp = edge("up", g.dpad.up.isPressed || ly > 0.6)
        s.navDown = edge("down", g.dpad.down.isPressed || ly < -0.6)
        s.navLeft = edge("left", g.dpad.left.isPressed || lx < -0.6)
        s.navRight = edge("right", g.dpad.right.isPressed || lx > 0.6)
        return s
    }
}
