// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Sladi",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Sladi",
            path: "Sources/Sladi"
        )
    ]
)
