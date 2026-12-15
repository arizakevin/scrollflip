// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ScrollFlip",
    platforms: [.macOS(.v13)],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.0")],
    targets: [
        .executableTarget(
            name: "ScrollFlip",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources",
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        )
    ]
)
