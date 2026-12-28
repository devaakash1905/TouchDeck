// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TouchDeck",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "TouchDeck", targets: ["TouchDeck"])
    ],
    targets: [
        .executableTarget(
            name: "TouchDeck",
            path: "Sources/TouchDeck",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Carbon"),
                .linkedFramework("IOKit")
            ]
        )
    ]
)
