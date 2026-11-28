// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Synco",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Synco",
            path: "Sources/Synco"
        )
    ]
)
