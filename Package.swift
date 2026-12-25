// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SMLauncherPlus",
    platforms: [.macOS(.v26)],
    dependencies: [
        // Sparkle updates, the language picker and window behavior, shared by my Mac apps. Brings Sparkle.
        .package(url: "https://github.com/matguitarist/AppShellKit", from: "0.5.1"),
        // The Log page's viewer, shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/LogKit", from: "0.8.0"),
        // Runs zip, the game's --help and the tests' tools, with output read safely, shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/ProcessKit", from: "0.5.0"),
        // Save backups, the release zip, and ROMs and mod files read out of a .zip or .7z, shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/ArchiveKit", from: "0.4.0"),
        // The game's releases, its zip and the RetroArch filters, checked against their SHA-256, shared by my apps.
        .package(url: "https://github.com/matguitarist/DownloadKit", from: "0.5.0"),
        // Moving the data folder to another disk without losing a file, shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/FileKit", from: "0.5.0"),
        // The self-test's lines and exit code, the snapshots and the /tmp guard, shared by my Mac apps.
        .package(url: "https://github.com/matguitarist/AppTestKit", from: "0.4.1"),
        // Profile names and files, save backups, upstream updates, shared by my game launchers.
        .package(url: "https://github.com/matguitarist/LauncherKit", from: "0.10.0"),
        // Controllers, their buttons' names and icons, shared by my apps.
        .package(url: "https://github.com/matguitarist/ControllerKit", from: "0.9.0"),
        // Game art thumbnails decoded off the main thread, preferring HEIC.
        .package(url: "https://github.com/matguitarist/PictureKit", from: "0.5.0"),
    ],
    targets: [
        // Rules and data logic with no SwiftUI, so tests run without the app.
        .target(name: "SMLauncherPlusKit", dependencies: [.product(name: "LogKit", package: "LogKit"),
                                                         .product(name: "ProcessKit", package: "ProcessKit"),
                                                         .product(name: "ArchiveKit", package: "ArchiveKit"),
                                                         .product(name: "DownloadKit", package: "DownloadKit"),
                                                         .product(name: "LauncherKit", package: "LauncherKit"),
                                                         .product(name: "ControllerKit", package: "ControllerKit"),
                                                         .product(name: "PictureKit", package: "PictureKit")]),
        .executableTarget(
            name: "SMLauncherPlus",
            dependencies: ["SMLauncherPlusKit", .product(name: "AppShellDesign", package: "AppShellKit"),
                           .product(name: "AppShellUpdates", package: "AppShellKit"),
                           .product(name: "LauncherKit", package: "LauncherKit"), .product(name: "LauncherKitUI", package: "LauncherKit"),
                           .product(name: "LogKitUI", package: "LogKit"), .product(name: "ProcessKit", package: "ProcessKit"),
                           .product(name: "ArchiveKit", package: "ArchiveKit"), .product(name: "DownloadKit", package: "DownloadKit"),
                           .product(name: "FileKit", package: "FileKit"), .product(name: "AppTestKit", package: "AppTestKit"),
                           .product(name: "ControllerKitUI", package: "ControllerKit")],
            // Filter presets the launcher adds to each profile's assets/shaders (S-010).
            resources: [.copy("Shaders")],
            // App code runs on the main thread unless you say otherwise.
            swiftSettings: [.defaultIsolation(MainActor.self)],
            // Sparkle.framework sits in Contents/Frameworks (build.sh copies it).
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "SMLauncherPlusKitTests", dependencies: ["SMLauncherPlusKit", .product(name: "ProcessKit", package: "ProcessKit"),
                                                                .product(name: "DownloadKit", package: "DownloadKit"),
                                                                .product(name: "LauncherKit", package: "LauncherKit"),
                                                                .product(name: "ControllerKit", package: "ControllerKit")]),
    ]
)
