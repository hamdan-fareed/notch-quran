// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotchQuran",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "NotchQuran",
            targets: ["NotchQuran"]
        )
    ],
    targets: [
        .executableTarget(
            name: "NotchQuran",
            path: ".",
            exclude: [
                "README.md",
                "scripts",
                "build_app.sh",
                "build",
                "dist",
                "Notch Quran.app",
                "Notch-Quran.dmg",
                "Resources/AppIcon.icns"
            ],
            sources: [
                "Sources/NotchQuran"
            ],
            resources: [
                .copy("Resources/Fonts"),
                .copy("Resources/Data"),
                .copy("Resources/Audio"),
                .copy("Resources/AppIcon.png")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("MediaPlayer"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreText"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
