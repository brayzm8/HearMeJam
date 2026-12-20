// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "HearMeJam",
    platforms: [.macOS(.v13)],
    dependencies: [
        // Whisper-Spracherkennung (OpenAI Whisper, lokal auf dem Mac, optimiert für Apple-Chips)
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", exact: "1.1.1"),
    ],
    targets: [
        .executableTarget(
            name: "HearMeJam",
            dependencies: [.product(name: "WhisperKit", package: "WhisperKit")],
            path: "Sources/HearMeJam"
        ),
    ]
)
