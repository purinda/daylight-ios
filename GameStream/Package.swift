// swift-tools-version: 6.0
import PackageDescription

// The client for computers running Sunshine or another GameStream host
// (docs/design.md, D6 and D7). It's built on moonlight-common-c, which is
// under GPL-3.0 with an exception for app stores, so nothing here may move
// to daylight-kit.
//
// prepare-core.sh builds the library, before anything here can build.
let package = Package(
    name: "GameStream",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [
        .library(name: "GameStream", targets: ["GameStream"]),
    ],
    targets: [
        .binaryTarget(name: "GameStreamCore", path: "build/GameStreamCore.xcframework"),
        .target(name: "CGameStream", dependencies: ["GameStreamCore"],
                linkerSettings: [.linkedFramework("AudioToolbox")]),
        .target(name: "GameStream", dependencies: ["CGameStream", "GameStreamCore"]),
        .testTarget(name: "GameStreamTests", dependencies: ["GameStream", "GameStreamCore"]),
    ]
)
