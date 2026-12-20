// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FanCurve",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "FanCurveCore"),
        .executableTarget(name: "FanCurve", dependencies: ["FanCurveCore"]),
        .executableTarget(name: "FanCurveHelper", dependencies: ["FanCurveCore"]),
        .testTarget(name: "FanCurveCoreTests", dependencies: ["FanCurveCore"]),
    ],
    swiftLanguageModes: [.v5]
)
