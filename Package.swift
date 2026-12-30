// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BeadStudio",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .executable(name: "BeadStudio", targets: ["BeadStudio"])
    ],
    targets: [
        .executableTarget(
            name: "BeadStudio",
            path: "Sources/BeadStudio"
        )
    ]
)
