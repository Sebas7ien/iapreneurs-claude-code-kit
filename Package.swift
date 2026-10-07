// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Jarvis",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "1.1.0"),
    ],
    targets: [
        .target(name: "JarvisCore", dependencies: [.product(name: "WhisperKit", package: "WhisperKit")]),
        .executableTarget(
            name: "Jarvis",
            dependencies: ["JarvisCore"],
            exclude: ["Info.plist"],
            linkerSettings: [
                // Embeds Info.plist so macOS finds NSMicrophoneUsageDescription for the bare binary.
                .unsafeFlags([
                    "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist", "-Xlinker", "Sources/Jarvis/Info.plist",
                ]),
            ]
        ),
        .testTarget(name: "JarvisCoreTests", dependencies: ["JarvisCore"]),
    ]
)
