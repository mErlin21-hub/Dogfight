// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DogfightPhysicsPrototype",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "DogfightPhysics",
            targets: ["DogfightPhysics"]
        ),
        .executable(
            name: "DogfightPhysicsPrototype",
            targets: ["DogfightPhysicsPrototype"]
        ),
        .executable(
            name: "DogfightPhysicsChecks",
            targets: ["DogfightPhysicsChecks"]
        ),
        .executable(
            name: "DogfightMacShell",
            targets: ["DogfightMacShell"]
        ),
        .executable(
            name: "DogfightTrailerRenderer",
            targets: ["DogfightTrailerRenderer"]
        )
    ],
    targets: [
        .target(
            name: "DogfightPhysics"
        ),
        .executableTarget(
            name: "DogfightPhysicsPrototype",
            dependencies: ["DogfightPhysics"]
        ),
        .executableTarget(
            name: "DogfightPhysicsChecks",
            dependencies: ["DogfightPhysics"]
        ),
        .executableTarget(
            name: "DogfightMacShell",
            dependencies: ["DogfightPhysics"],
            resources: [.process("Resources")],
            swiftSettings: [.unsafeFlags(["-parse-as-library"])]
        ),
        .executableTarget(
            name: "DogfightTrailerRenderer",
            dependencies: ["DogfightPhysics"]
        ),
        .testTarget(
            name: "DogfightPhysicsTests",
            dependencies: ["DogfightPhysics"]
        )
    ]
)
