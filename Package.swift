// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Signet",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "SignetCore",
            targets: ["SignetCore"]
        ),
        .executable(
            name: "Signet",
            targets: ["SignetApp"]
        )
    ],
    targets: [
        .systemLibrary(name: "CSQLite"),
        .target(name: "SignetCore", dependencies: ["CSQLite"]),
        .executableTarget(
            name: "SignetApp",
            dependencies: ["SignetCore"],
            path: "Sources/SignetApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("WebKit"),
                .linkedFramework("CoreText")
            ]
        )
    ]
)
