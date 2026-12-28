// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ContribrickNotch",
    platforms: [.macOS(.v26)],
    dependencies: [.package(path: "../ios/GameCore")],
    targets: [
        // `Shared` holds links to the drawing files in ios/App, so both apps look the same.
        .executableTarget(
            name: "ContribrickNotch",
            dependencies: [.product(name: "GameCore", package: "GameCore")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "ContribrickNotchTests",
            dependencies: ["ContribrickNotch"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
