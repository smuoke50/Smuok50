// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MasareefCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "MasareefCore", targets: ["MasareefCore"])],
    targets: [
        .target(name: "MasareefCore"),
        .testTarget(name: "MasareefCoreTests", dependencies: ["MasareefCore"]),
    ]
)
