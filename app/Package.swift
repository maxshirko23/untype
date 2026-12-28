// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Untype",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Untype", targets: ["Untype"])
    ],
    targets: [
        .executableTarget(
            name: "Untype",
            path: "Sources/Untype",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Carbon"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI")
            ]
        )
    ]
)
