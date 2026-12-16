import Foundation
import SwiftUI
import Testing
import UngoonCore

@testable import Ungoon

/// Regressions from the live re-walk of Round 1 (2026-12-06): each test names the finding it pins.
@MainActor
@Suite("Round 1 re-walk fixes")
struct RewalkFixTests {
  @Test("R2-02: the X1 card is drawn again when the open it shows ends while X1 stays on screen")
  func openCardIsRedrawnAtTheEnd() async throws {
    let store = PreviewData.getHelpStore(.protected, slot: .social, openToo: true)
    let until = try #require(store.app.runtime(for: .social).sessionUntil)
    let clock = try #require(store.app.env.clock as? FixedClock)
    #expect(store.cardTitle?.contains("is open until") == true)

    // What a view does: read the card inside observation tracking, then let the store follow the clock.
    let redrawn = Flag()
    withObservationTracking {
      _ = store.cardTitle
    } onChange: {
      redrawn.set()
    }
    var sleeps: [Duration] = []
    await store.followCardClock { duration in
      sleeps.append(duration)
      // The trusted clock lags the sleep the first time: the store must check again, not give up.
      clock.advance(by: sleeps.count == 1 ? 1 : until.timeIntervalSince(clock.now))
    }
    #expect(sleeps.count >= 2)
    // Never one long sleep: the clock is checked again at least every 30 s.
    #expect(sleeps.allSatisfy { $0 <= .seconds(30) })
    #expect(redrawn.isSet)
    #expect(store.cardChangesAt == nil)
    #expect(store.cardTitle?.contains("is open until") != true)
  }

  @Test("R2-02: without an open on the card there is nothing to wait for and nothing is redrawn")
  func noOpenNoWait() async {
    let home = PreviewData.getHelpStore(.protected, slot: nil)
    var slept = false
    await home.followCardClock { _ in slept = true }
    #expect(!slept)
  }

  @Test("R2-06: the S6 countdown is read as the time it shows, not rounded up to a minute")
  func countdownLabelMatchesTheClock() {
    let store = PreviewData.commitReasonStore(.entry)
    #expect(store.countdownAccessibilityText(secondsLeft: 27) == Fmt.duration(seconds: 27))
    #expect(store.countdownAccessibilityText(secondsLeft: 27) != Fmt.duration(seconds: 60))
    #expect(store.countdownAccessibilityText(secondsLeft: 65) == Fmt.duration(seconds: 65))
  }

  @Test("R2-07: every disabled button label is the same colour, primary and secondary alike")
  func disabledLabelsMatch() {
    let disabled = Color.brand(HearthPaint.disabledButtonLabel)
    #expect(sameColor(SecondaryButton.labelColor(isEnabled: false, isDestructive: false), disabled))
    #expect(sameColor(SecondaryButton.labelColor(isEnabled: false, isDestructive: true), disabled))
    #expect(
      sameColor(
        SecondaryButton.labelColor(isEnabled: false, isDestructive: false),
        PrimaryButton.labelColor(isEnabled: false)))
    #expect(SecondaryButton.labelColor(isEnabled: true, isDestructive: false) == nil)
    #expect(sameColor(SecondaryButton.labelColor(isEnabled: true, isDestructive: true), .errorText))
  }

  @Test("DE-03: T5 'Try these' is numbered 1, 2 without a failing module and 1, 2, 3 with one")
  func failedStepsAreCounted() throws {
    let failing = ProtectionStatusStore(app: PreviewData.model(.notProtected))
    try #require(failing.failedSlot != nil)
    let repick = "2. Re-pick \(failing.failedName)'s apps"
    #expect(failing.failedSteps == ["1. Check again", repick, "3. Close Loggout and open it again"])

    // Screen Time access is off and no single module is failing: no re-pick step, and no gap in the numbers.
    let noAccess = ProtectionStatusStore(app: PreviewData.model(.noAccess))
    try #require(noAccess.failedSlot == nil)
    #expect(noAccess.failedSteps == ["1. Check again", "2. Close Loggout and open it again"])
  }

  @Test("DE-01: the unpaired card is true for both sides (no 'you no longer see their modules')")
  func unpairedSentenceHasNoSide() throws {
    let catalog = try Self.catalog()
    let key = "%@ unpaired from you on %@. You two no longer share levels, requests or alerts."
    let german = try #require(Self.german(catalog, key))
    #expect(!german.contains("Du siehst"))
    let old = "%@ unpaired from you on %@. You no longer see their modules or alerts."
    #expect(catalog[old] == nil)
  }

  @Test("DE-12: the user's own words are quoted through the catalog (German «…»)")
  func quotesComeFromTheCatalog() throws {
    #expect(Fmt.quoted("Sleep more") == "“Sleep more”")
    let catalog = try Self.catalog()
    #expect(Self.german(catalog, "“%@”") == "«%@»")
    // No German low quotes anywhere: the German UI uses «…».
    let withLowQuotes = catalog.keys.filter { Self.german(catalog, $0)?.contains("„") == true }
    #expect(withLowQuotes.isEmpty)
  }

  @Test("DE-06/11/13: fixed German wording stays fixed")
  func germanWording() throws {
    let catalog = try Self.catalog()
    let all = catalog.keys.compactMap { key in Self.german(catalog, key).map { (key, $0) } }
    #expect(all.filter { $0.1.contains("Bis dann") }.map(\.0).isEmpty)
    #expect(all.filter { $0.1.contains("diesem Telefon") }.map(\.0).isEmpty)
    #expect(all.filter { $0.1.contains("Zustände") }.map(\.0).isEmpty)
    #expect(all.filter { $0.1.hasSuffix(" T") || $0.1.contains(" T (") }.map(\.0).isEmpty)
    #expect(Self.german(catalog, "%@ d") == "%@ Tg.")
    #expect(Self.german(catalog, "Try again") == "Nochmals versuchen")
  }

  // MARK: Helpers

  /// The app's String Catalog as shipped in the source tree (the test bundle has no copy of its own).
  private static func catalog(file: String = #filePath) throws -> [String: Any] {
    let url = URL(fileURLWithPath: file).deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("App/Resources/Localizable.xcstrings")
    let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    return try #require((object as? [String: Any])?["strings"] as? [String: Any])
  }

  /// The plain German value of a key (nil for a key with plural variations).
  private static func german(_ catalog: [String: Any], _ key: String) -> String? {
    let entry = catalog[key] as? [String: Any]
    let german = (entry?["localizations"] as? [String: Any])?["de"] as? [String: Any]
    return (german?["stringUnit"] as? [String: Any])?["value"] as? String
  }
}

/// A flag an `onChange` closure can set.
private final class Flag: @unchecked Sendable {
  // Only touched on the main actor (observation of main-actor state in a main-actor test).
  private(set) nonisolated(unsafe) var isSet = false
  nonisolated func set() { isSet = true }
}
