// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "FreefallFM",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "FreefallCore"),
        .executableTarget(name: "FreefallFM", dependencies: ["FreefallCore"]),
        .testTarget(name: "FreefallCoreTests", dependencies: ["FreefallCore"]),
    ]
)
