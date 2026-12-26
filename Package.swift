// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "FrpDesk", platforms: [.macOS(.v13)], targets: [
    .executableTarget(name: "FrpDesk", path: "Sources")
])
