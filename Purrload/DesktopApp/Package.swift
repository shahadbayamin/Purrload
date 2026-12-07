// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Purrload",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)   // MenuBarExtra, SettingsLink, modern onChange
    ],
    products: [
        .executable(name: "Purrload", targets: ["Purrload"])
    ],
    targets: [
        .executableTarget(
            name: "Purrload",
            path: "Sources/Purrload",
            exclude: ["Support/Info.plist"],
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                // Embed Info.plist so LSUIElement (menu-bar-only) is honored
                // when run as a bare SPM binary. For a distributable .app,
                // build the Xcode target instead (see docs/BUILD.md).
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/Purrload/Support/Info.plist"
                ])
            ]
        )
    ]
)
