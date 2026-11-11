// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Glimpse",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "GlimpseCore", targets: ["GlimpseCore"]),
    ],
    targets: [
        .target(name: "GlimpseCore"),
        .testTarget(name: "GlimpseCoreTests", dependencies: ["GlimpseCore"]),
    ]
)
