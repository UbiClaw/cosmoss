// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AppUpdates",
    platforms: [.macOS(.v13)],
    products: [.library(name: "AppUpdates", targets: ["AppUpdates"])],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.9.6")],
    targets: [.target(name: "AppUpdates", dependencies: [.product(name: "Sparkle", package: "Sparkle")])]
)
