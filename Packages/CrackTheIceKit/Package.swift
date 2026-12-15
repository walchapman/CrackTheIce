// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "CrackTheIceKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "CrackTheIceCore", targets: ["CrackTheIceCore"]),
        .executable(name: "cti", targets: ["cti"]),
    ],
    targets: [
        // Pure game rules, level format, solver and the bundled level catalog.
        // No UI code, so it builds and tests on macOS, iOS and Linux alike.
        .target(
            name: "CrackTheIceCore",
            resources: [.process("Resources")]
        ),
        // Command-line helper for level authoring: validate, solve, generate.
        .executableTarget(
            name: "cti",
            dependencies: ["CrackTheIceCore"]
        ),
        .testTarget(
            name: "CrackTheIceCoreTests",
            dependencies: ["CrackTheIceCore"]
        ),
    ]
)
