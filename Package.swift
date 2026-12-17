// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClickGuard",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ClickGuard", targets: ["ClickGuard"]),
        .library(name: "ClickGuardCore", targets: ["ClickGuardCore"]),
    ],
    targets: [
        // Pure logic without AppKit or system permissions.
        .target(name: "ClickGuardCore"),
        // Menu bar app: Quartz event tap, menu, settings.
        .executableTarget(
            name: "ClickGuard",
            dependencies: ["ClickGuardCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .testTarget(name: "ClickGuardCoreTests", dependencies: ["ClickGuardCore"]),
    ]
)
