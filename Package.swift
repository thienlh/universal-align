// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "UniversalAlign",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "UniversalAlign", targets: ["UniversalAlign"])
    ],
    targets: [
        .executableTarget(
            name: "UniversalAlign",
            path: "Sources/UniversalAlign",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("SystemConfiguration")
            ]
        )
    ]
)
