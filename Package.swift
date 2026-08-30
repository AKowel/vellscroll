// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Vellscroll",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure decision logic. No AppKit, no event taps — so the rules about
        // which device gets inverted are testable without a mouse.
        .target(name: "VellscrollCore"),

        .executableTarget(name: "Vellscroll", dependencies: ["VellscrollCore"]),

        .testTarget(name: "VellscrollCoreTests", dependencies: ["VellscrollCore"]),
    ]
)
