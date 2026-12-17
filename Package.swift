// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "tributaries-metronome-av",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "metronome-av", targets: ["MetronomeAV"]),
    ],
    dependencies: [
        // The protocol: serving, registering, subscribing. It brings the generated
        // protocol code from the Buf Schema Registry, which
        // .swiftpm/configuration/registries.json tells SwiftPM how to find.
        .package(url: "https://github.com/nklein/tributaries-swift-kit.git", branch: "develop"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
    ],
    targets: [
        // The metronome's logic: phases, ticks, and click synthesis. No UI, no gRPC.
        .target(
            name: "MetronomeCore",
            dependencies: [
                .product(name: "Logging", package: "swift-log"),
            ]
        ),
        // The app: windows, audio output, and the command line.
        .executableTarget(
            name: "MetronomeAV",
            dependencies: [
                .product(name: "TributariesKit", package: "tributaries-swift-kit"),
                "MetronomeCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "Logging", package: "swift-log"),
            ]
        ),
        .testTarget(name: "MetronomeCoreTests", dependencies: ["MetronomeCore"]),
        .testTarget(name: "MetronomeAVTests", dependencies: ["MetronomeAV", "MetronomeCore"]),
    ]
)
