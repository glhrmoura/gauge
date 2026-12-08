// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Gauge",
    platforms: [.macOS("15.0")],
    targets: [
        .executableTarget(name: "Gauge", path: "Sources/Gauge")
    ]
)
