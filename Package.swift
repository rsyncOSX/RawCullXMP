// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "RawCullXMP",
    platforms: [
        .macOS("27.0"),
    ],
    products: [
        .executable(name: "RawCullXMP", targets: ["RawCullXMP"]),
    ],
    dependencies: [
        // Local siblings: changes in either package are tested here at once.
        .package(path: "../XMPSidecarKit"),
        .package(path: "../RawParserKit"),
    ],
    targets: [
        // Everything testable: rating store, keys, the XMP adapter, copying.
        .target(
            name: "RawCullXMPCore",
            dependencies: [
                .product(name: "XMPSidecarKit", package: "XMPSidecarKit"),
                .product(name: "RawParserKit", package: "RawParserKit"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ],
        ),
        // The SwiftUI app: grid, loupe, banner and the XMP sheets. No sandbox.
        .executableTarget(
            name: "RawCullXMP",
            dependencies: [
                "RawCullXMPCore",
                .product(name: "XMPSidecarKit", package: "XMPSidecarKit"),
                .product(name: "XMPSidecarUI", package: "XMPSidecarKit"),
                .product(name: "RawParserKit", package: "RawParserKit"),
            ],
            swiftSettings: [
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            ],
        ),
        .testTarget(
            name: "RawCullXMPCoreTests",
            dependencies: [
                "RawCullXMPCore",
                .product(name: "XMPSidecarKit", package: "XMPSidecarKit"),
            ],
        ),
    ],
    swiftLanguageModes: [.v6],
)
