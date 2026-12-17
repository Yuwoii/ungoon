import Foundation
import Testing

@testable import UngoonCore

/// The app's `InviteCode` is not in this package, so the vectors use a copy. Every line of the copy must still be in
/// the app, in the same order and without a line in between.
@Test func theInviteCodeCopyIsTheAppsCode() throws {
  let here = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
  let copy = try String(
    contentsOf: here.deletingLastPathComponent().appendingPathComponent(
      "VectorSocialAreaTests.swift"), encoding: .utf8)
  let app = try String(
    contentsOf: VectorAreas.directory.deletingLastPathComponent()
      .appendingPathComponent("apps/ios/App/Sources/Services/FakePartnerService.swift"),
    encoding: .utf8)
  /// The body of a declaration up to its closing brace, without indentation.
  func body(_ start: String, in text: String) throws -> String {
    let from = try #require(text.range(of: start))
    let end = try #require(text.range(of: "\n  }\n", range: from.upperBound..<text.endIndex))
    return String(text[from.lowerBound..<end.upperBound])
  }
  let copied = try #require(copy.range(of: "enum VectorInviteCode {"))
  let original = try #require(app.range(of: "nonisolated enum InviteCode {"))
  for name in ["  static let alphabet", "  static func normalise", "  static func extract"] {
    let mine = try body(name, in: String(copy[copied.upperBound...]))
    let theirs = try body(name, in: String(app[original.upperBound...]))
    // The app has comments between its functions; the copy does not.
    let code = { (text: String) in text.split(separator: "\n").filter { !$0.contains("///") } }
    #expect(code(mine) == code(theirs), "\(name) differs from the app")
  }
}
