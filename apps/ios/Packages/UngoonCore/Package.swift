// swift-tools-version: 6.2
// Pure-Swift logic for Ungoon: no SwiftUI/UIKit/FamilyControls, so it builds and tests on Linux (NUC) and macOS.
// Nonisolated by design (no default MainActor isolation), no dependencies.
import PackageDescription

let package = Package(
  name: "UngoonCore",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [.library(name: "UngoonCore", targets: ["UngoonCore"])],
  targets: [
    .target(name: "UngoonCore"),
    .testTarget(name: "UngoonCoreTests", dependencies: ["UngoonCore"]),
  ],
  swiftLanguageModes: [.v6]
)
