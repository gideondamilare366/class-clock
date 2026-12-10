// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClassClockCore",
    platforms: [.iOS(.v16)],
    products: [.library(name: "ClassClockCore", targets: ["ClassClockCore"])],
    targets: [
        .target(name: "ClassClockCore"),
        .testTarget(name: "ClassClockCoreTests", dependencies: ["ClassClockCore"])
    ]
)
