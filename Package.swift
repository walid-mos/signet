// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Signet",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "Signet",
            targets: ["SignetApp"]
        )
    ],
    targets: [
        .target(name: "SignetCore"),
        .executableTarget(name: "SignetApp", dependencies: ["SignetCore"])
    ]
)
