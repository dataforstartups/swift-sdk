// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "DataForStartups",
    platforms: [
        .macOS(.v12),
        .iOS(.v15),
        .tvOS(.v15),
        .watchOS(.v8),
    ],
    products: [
        .library(
            name: "DataForStartups",
            targets: ["DataForStartups"]
        ),
    ],
    targets: [
        .target(
            name: "DataForStartups",
            path: "Sources/DataForStartups"
        ),
        .testTarget(
            name: "DataForStartupsTests",
            dependencies: ["DataForStartups"],
            path: "Tests/DataForStartupsTests"
        ),
    ]
)
