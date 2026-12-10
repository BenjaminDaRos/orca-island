// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OrcaIsland",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "OrcaIsland", targets: ["OrcaIsland"])],
    targets: [
        .target(name: "OrcaCore"),
        .executableTarget(name: "OrcaIsland", dependencies: ["OrcaCore"]),
        .executableTarget(name: "OrcaCoreTests", dependencies: ["OrcaCore"], path: "Tests/OrcaCoreTests"),
        .executableTarget(name: "OrcaFeatures", dependencies: ["OrcaCore"], path: "Tests/OrcaFeatures", exclude: ["features"])
    ]
)
