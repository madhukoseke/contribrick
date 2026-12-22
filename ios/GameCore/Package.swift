// swift-tools-version: 6.0
import PackageDescription

// No Apple-only frameworks, so tests also run on Linux.
let package = Package(
    name: "GameCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [.library(name: "GameCore", targets: ["GameCore", "GitHubGraph"])],
    targets: [
        // The rules of the game.
        .target(name: "GameCore"),
        // Reads a contribution graph from GitHub. The only code that goes online.
        .target(name: "GitHubGraph", dependencies: ["GameCore"]),
        .testTarget(name: "GameCoreTests", dependencies: ["GameCore"]),
        .testTarget(name: "GitHubGraphTests", dependencies: ["GitHubGraph"]),
    ]
)
