// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Slipspire",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .target(name: "Ice", path: "Core"),
        .testTarget(name: "IceTests", dependencies: ["Ice"], path: "Tests")
    ]
)
