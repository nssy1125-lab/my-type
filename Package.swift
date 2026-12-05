// swift-tools-version:6.0
import PackageDescription

let package = Package(
  name: "MYType",
  platforms: [.macOS(.v14)],
  targets: [.executableTarget(name: "MYType", path: "Sources/MYType")],
  swiftLanguageModes: [.v5]
)
