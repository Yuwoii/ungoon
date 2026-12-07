import Foundation
import Testing

/// The build number (CFBundleVersion) is stated in both XcodeGen specs (Round 1 Step 5 slice 5.4, build 3). XcodeGen
/// merges the screentime spec over project.yml, so a mismatch would silently give the device build a different
/// number than the Simulator build. Both must carry the same `CURRENT_PROJECT_VERSION`.
@Suite("XcodeGen build number")
struct ProjectBuildNumberTests {
  private static var iosRoot: URL {
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()  // UngoonCoreTests
      .deletingLastPathComponent()  // Tests
      .deletingLastPathComponent()  // UngoonCore
      .deletingLastPathComponent()  // Packages
      .deletingLastPathComponent()  // ios
  }

  private static func buildNumbers(in file: String) throws -> [String] {
    let text = try String(contentsOf: iosRoot.appendingPathComponent(file), encoding: .utf8)
    return text.split(separator: "\n").compactMap { line -> String? in
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      guard trimmed.hasPrefix("CURRENT_PROJECT_VERSION:") else { return nil }
      return trimmed.split(separator: "\"").dropFirst().first.map(String.init)
    }
  }

  @Test("project.yml and project.screentime.yml state the same build number (one numeric value)")
  func bothSpecsAgree() throws {
    let simulator = try Self.buildNumbers(in: "project.yml")
    let device = try Self.buildNumbers(in: "project.screentime.yml")
    #expect(simulator.count == 1 && Int(simulator[0]) != nil)
    #expect(device == simulator)
  }
}
