// swift-tools-version:5.3
import PackageDescription

let package = Package(
    name: "DynamicNotch",
    platforms: [.macOS(.v11)],
    targets: [
        .target(name: "DynamicNotch", path: "Sources/DynamicNotch")
    ]
)
