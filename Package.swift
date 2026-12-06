// swift-tools-version: 5.9

import Foundation
import PackageDescription

let isOfflineBuild = ProcessInfo.processInfo.environment["DEVCLIPBOARD_OFFLINE"] == "1"

var packageDependencies: [Package.Dependency] = []
var appTargetDependencies: [Target.Dependency] = ["DevClipboardCore"]

if !isOfflineBuild {
    packageDependencies.append(
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.0.0")
    )
    appTargetDependencies.append(
        .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
    )
}

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let optionalBuildExcludes = ["build", "dist"].filter {
    FileManager.default.fileExists(atPath: packageRoot.appendingPathComponent($0).path)
}

let package = Package(
    name: "DevClipboard",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "DevClipboardCore",
            targets: ["DevClipboardCore"]
        ),
        .executable(
            name: "DevClipboard",
            targets: ["DevClipboard"]
        ),
    ],
    dependencies: packageDependencies,
    targets: [
        .target(
            name: "DevClipboardCore",
            path: ".",
            exclude: [
                "App",
                "Views",
                "Resources",
                "Tests",
                "README.md",
                "README.en.md",
                "install.sh",
            ] + optionalBuildExcludes,
            sources: [
                "Models",
                "Services",
                "ViewModels",
            ]
        ),
        .executableTarget(
            name: "DevClipboard",
            dependencies: appTargetDependencies,
            path: ".",
            exclude: [
                "Models",
                "Services",
                "ViewModels",
                "Resources",
                "Tests",
                "README.md",
                "README.en.md",
                "install.sh",
            ] + optionalBuildExcludes,
            sources: [
                "App",
                "Views",
            ]
        ),
        .testTarget(
            name: "DevClipboardTests",
            dependencies: ["DevClipboardCore"],
            path: "Tests/DevClipboardTests"
        ),
    ]
)
