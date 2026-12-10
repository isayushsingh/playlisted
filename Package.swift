// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Playlisted",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Playlisted",
            path: "Sources/Playlisted"
        ),
        .testTarget(
            name: "PlaylistedTests",
            dependencies: ["Playlisted"],
            path: "Tests/PlaylistedTests"
        ),
    ]
)
