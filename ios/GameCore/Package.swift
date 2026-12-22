// swift-tools-version: 6.0
import PackageDescription

// Pure game rules: no Apple-only frameworks, so tests also run on Linux.
let package = Package(
    name: "GameCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [.library(name: "GameCore", targets: ["GameCore"])],
    targets: [
        .target(name: "GameCore"),
        .testTarget(name: "GameCoreTests", dependencies: ["GameCore"]),
    ]
)
