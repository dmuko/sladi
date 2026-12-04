import AppKit

let args = CommandLine.arguments

func argValue(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

if args.contains("--selftest") {
    Tools.selfTest()
    exit(0)
}
if let t = argValue("--debug-ai") {
    Tools.debugAI(Int(t) ?? 0, Int(argValue("--car") ?? "0") ?? 0)
    exit(0)
}
if let dir = argValue("--render-tracks") {
    Tools.renderTracks(to: dir)
    exit(0)
}
if let path = argValue("--icon") {
    Tools.writePNG(IconArt.render(size: 1024), path)
    exit(0)
}

var launch = LaunchOptions()
if let p = argValue("--snapshot") {
    launch.snapshotPath = p
    launch.trackIndex = Int(argValue("--track") ?? "0") ?? 0
    launch.carIndex = Int(argValue("--car") ?? "0") ?? 0
    launch.snapshotTime = Double(argValue("--time") ?? "8") ?? 8
    launch.overview = args.contains("--overview")
}

launch.menuSnapshot = argValue("--menu-snapshot")

let app = NSApplication.shared
let delegate = AppDelegate(options: launch)
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
