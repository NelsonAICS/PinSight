// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "PinSight",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(
            name: "PinSight",
            targets: ["PinSight"]
        ),
    ],
    targets: [
        .executableTarget(
            name: "PinSight",
            path: "Sources",
            linkerSettings: [
                .linkedFramework("Carbon"),
            ]
        ),
    ]
)
