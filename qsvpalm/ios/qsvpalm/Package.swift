// swift-tools-version: 5.9

import PackageDescription

// Palm SDK for Flutter: the plugin bridge and the prebuilt QSVPalm.xcframework.
let package = Package(
    name: "qsvpalm",
    platforms: [
        .iOS("16.0")
    ],
    products: [
        .library(name: "qsvpalm", targets: ["qsvpalm"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "qsvpalm",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                "QSVPalm",
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        ),
        .binaryTarget(name: "QSVPalm", path: "Frameworks/QSVPalm.xcframework"),
    ]
)
