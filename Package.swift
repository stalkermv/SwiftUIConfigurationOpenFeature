// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SwiftUIConfigurationOpenFeature",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
        .tvOS(.v18),
        .watchOS(.v11),
    ],
    products: [
        .library(
            name: "OpenFeatureConfigProvider",
            targets: ["OpenFeatureConfigProvider"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-configuration.git", from: "1.2.1"),
        .package(url: "https://github.com/open-feature/swift-sdk.git", from: "0.7.0"),
    ],
    targets: [
        .target(
            name: "OpenFeatureConfigProvider",
            dependencies: [
                .product(name: "Configuration", package: "swift-configuration"),
                .product(name: "OpenFeature", package: "swift-sdk"),
            ]
        ),
        .testTarget(
            name: "OpenFeatureConfigProviderTests",
            dependencies: [
                "OpenFeatureConfigProvider",
                .product(name: "Configuration", package: "swift-configuration"),
                .product(name: "OpenFeature", package: "swift-sdk"),
            ]
        ),
    ]
)
