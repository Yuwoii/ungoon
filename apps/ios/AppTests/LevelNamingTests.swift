import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Issue 11 §4: `Level.nudge` is shown as "Pause first" (DE "Erst Pause"); every level has a one-line description.
/// The code name and the raw value stay `nudge` (the backend sees no change).
@MainActor
@Suite("Level names and descriptions (issue 11 §4)")
struct LevelNamingTests {
  private static let descriptions: [(key: String, german: String)] = [
    ("Opens after a short pause.", "Öffnet nach einer kurzen Pause."),
    ("Wait and write a reason to open.", "Warten und einen Grund schreiben, um zu öffnen."),
    (
      "Only your partner or a set date can open it.",
      "Nur dein Partner oder ein festes Datum kann es öffnen."
    ),
  ]

  private static func catalog(_ path: String) throws -> [String: Any] {
    let source = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
    let project = source.deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: project.appending(path: path))
    let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    return try #require(root["strings"] as? [String: Any])
  }

  private static func value(_ entry: Any?, _ language: String) -> String? {
    let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any]
    let unit = (localizations?[language] as? [String: Any])?["stringUnit"] as? [String: Any]
    return unit?["value"] as? String
  }

  @Test("The raw value stays nudge; the shown name does not")
  func rawValueUnchanged() {
    #expect(Level.nudge.rawValue == "nudge")
    #expect(!ModuleText.levelName(.nudge).localizedCaseInsensitiveContains("nudge"))
  }

  @Test("Every level has a name and a description, read as one phrase")
  func everyLevelHasADescription() {
    for level in Level.allCases {
      let name = ModuleText.levelName(level)
      let description = ModuleText.levelDescription(level)
      #expect(!name.isEmpty)
      #expect(!description.isEmpty)
      #expect(ModuleText.levelSpoken(level) == "\(name). \(description)")
    }
    #expect(Set(Level.allCases.map(ModuleText.levelDescription)).count == Level.allCases.count)
  }

  @Test("The catalog holds the new name and the three descriptions in EN and DE")
  func catalogHasTheTexts() throws {
    let strings = try Self.catalog("App/Resources/Localizable.xcstrings")
    #expect(Self.value(strings["Pause first"], "en") == "Pause first")
    #expect(Self.value(strings["Pause first"], "de") == "Erst Pause")
    for (key, german) in Self.descriptions {
      #expect(Self.value(strings[key], "en") == key)
      #expect(Self.value(strings[key], "de") == german)
    }
  }

  @Test(
    "No catalog text says Nudge, and the block-screen strings do not say Get help",
    arguments: ["App/Resources/Localizable.xcstrings", "Extensions/Shared/Localizable.xcstrings"])
  func noStaleWording(path: String) throws {
    let isBlockScreen = path.hasPrefix("Extensions/")
    for (key, entry) in try Self.catalog(path) {
      // `push.*` keys mirror the backend's level enum (`commit_nudge`, …) and are never shown; only their values are.
      let shownKey = key.hasPrefix("push.") ? [] : [key]
      let texts = shownKey + ["en", "de"].compactMap { Self.value(entry, $0) }
      for text in texts {
        #expect(!text.localizedCaseInsensitiveContains("nudge"), "\(path): \(text)")
        if isBlockScreen {
          #expect(!text.localizedCaseInsensitiveContains("get help"), "\(path): \(text)")
          #expect(!text.localizedCaseInsensitiveContains("hilfe holen"), "\(path): \(text)")
        }
      }
    }
  }
}
