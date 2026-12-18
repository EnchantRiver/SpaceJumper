// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "SpaceJumper",
    platforms: [.macOS(.v15)],
    dependencies: [],
    targets: [
        // Private SkyLight calls: symbol lookup and bridged window-management operations.
        .target(
            name: "SkyLightBridge",
            path: "Sources/SkyLightBridge",
            linkerSettings: [.linkedFramework("CoreGraphics"), .linkedFramework("ColorSync")]
        ),
        // Space model, navigation and the switch itself.
        .target(
            name: "SpaceJumperCore",
            dependencies: ["SkyLightBridge"],
            path: "Sources/SpaceJumperCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // The menu-bar app.
        .executableTarget(
            name: "SpaceJumper",
            dependencies: ["SpaceJumperCore"],
            path: "Sources/SpaceJumper",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SpaceJumperCoreTests",
            dependencies: ["SpaceJumperCore"],
            path: "Tests/SpaceJumperCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
