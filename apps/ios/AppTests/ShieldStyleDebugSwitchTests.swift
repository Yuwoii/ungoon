import Foundation
import Observation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 5 prep: the TestFlight Settings › Debug "Block-screen style" Off · A · B · C switch (06 Wireframes
/// §2.2 "Debug switch", PRD NFR-14). The app writes the App Group key `debug.shieldStyleVariant` (fake here); it never
/// reaches the backend (D7) and never changes the app's own screens.
@MainActor
@Suite("Block-screen style debug switch (Step 5 prep)")
struct ShieldStyleDebugSwitchTests {
  private func fakeAppGroup(_ harness: Harness) throws -> FakeShieldSubtitleWriter {
    try #require(harness.model.env.fakeShieldSubtitles)
  }

  @Test("Selecting A, B or C writes exactly \"A\", \"B\", \"C\"; Off removes the key")
  func writesExactStrings() async throws {
    let harness = await Harness.protected()
    let appGroup = try fakeAppGroup(harness)
    let store = SettingsStore(app: harness.model)
    #expect(store.shieldStyleVariant == .off)
    #expect(appGroup.storedDebugShieldStyleValue == nil)
    for (variant, expected) in [(ShieldStyleVariant.a, "A"), (.b, "B"), (.c, "C")] {
      store.shieldStyleVariant = variant
      #expect(appGroup.storedDebugShieldStyleValue == expected)
      #expect(store.shieldStyleVariant == variant)
      #expect(harness.model.debugShieldStyleVariant == variant)
    }
    store.shieldStyleVariant = .off
    #expect(appGroup.storedDebugShieldStyleValue == nil)
    #expect(store.shieldStyleVariant == .off)
  }

  @Test("An unknown stored value reads back as Off", arguments: ["", "a", "D", "off", "Off", " B"])
  func unknownValueIsOff(value: String) async throws {
    let harness = await Harness.protected()
    let appGroup = try fakeAppGroup(harness)
    appGroup.storedDebugShieldStyleValue = value
    #expect(harness.model.debugShieldStyleVariant == .off)
    #expect(SettingsStore(app: harness.model).shieldStyleVariant == .off)
  }

  @Test("The Picker offers Off · A · B · C, labelled verbatim")
  func pickerOptions() {
    #expect(SettingsStore.shieldStyleOptions == [.off, .a, .b, .c])
    #expect(SettingsStore.shieldStyleOptions.map(SettingsStore.shieldStyleLabel) == ["Off", "A", "B", "C"])
  }

  @Test("A change is observed, so the Picker shows the new value")
  func changeIsObserved() async throws {
    let harness = await Harness.protected()
    let store = SettingsStore(app: harness.model)
    nonisolated final class Flag: @unchecked Sendable { var fired = false }
    let flag = Flag()
    withObservationTracking {
      _ = store.shieldStyleVariant
    } onChange: {
      flag.fired = true
    }
    store.shieldStyleVariant = .b
    #expect(flag.fired)
  }

  @Test("The switch changes no app-screen state: snapshot, modules, settings and subtitles stay the same")
  func appScreensUnchanged() async throws {
    let harness = await Harness.protected()
    let model = harness.model
    let appGroup = try fakeAppGroup(harness)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let snapshotBefore = try encoder.encode(model.snapshot)
    let modulesBefore = model.moduleList
    let settingsBefore = model.settings
    let homeBefore = model.homeModules.map(\.id)
    let tabBefore = model.selectedTab
    let subtitlesBefore = ModuleSlot.allCases.map(appGroup.state(for:))
    let subtitleWrites = appGroup.writeCount
    let shieldsBefore = await harness.screenTime.applied
    let applyCount = await harness.screenTime.applyCount

    for variant in [ShieldStyleVariant.c, .a, .b, .off, .b] {
      SettingsStore(app: model).shieldStyleVariant = variant
    }

    #expect(try encoder.encode(model.snapshot) == snapshotBefore)
    #expect(model.moduleList == modulesBefore)
    #expect(model.settings == settingsBefore)
    #expect(model.homeModules.map(\.id) == homeBefore)
    #expect(model.selectedTab == tabBefore)
    #expect(model.helpPresentation == nil && model.prePrompt == nil)
    #expect(ModuleSlot.allCases.map(appGroup.state(for:)) == subtitlesBefore)
    #expect(appGroup.writeCount == subtitleWrites)
    #expect(await harness.screenTime.applied == shieldsBefore)
    #expect(await harness.screenTime.applyCount == applyCount)
    // The device snapshot does not carry the variant (it lives in the App Group only).
    let text = String(decoding: try encoder.encode(model.snapshot), as: UTF8.self)
    #expect(!text.contains("shieldStyle") && !text.contains("debug."))
  }

  @Test("Nothing about the variant appears in any outbound payload (D7)")
  func variantNeverLeavesTheDevice() async throws {
    // No allowlisted outbound key can carry it.
    for key in OutboundPayloadKeys.allowlist {
      for word in ["style", "variant", "debug", "shield_style", "direction"] {
        #expect(!key.lowercased().contains(word), "outbound key \(key) looks like \(word)")
      }
    }
    let harness = await Harness.protected(paired: true)
    let model = harness.model
    SettingsStore(app: model).shieldStyleVariant = .c
    // A foreground afterwards sends the heartbeat and any tamper events.
    harness.clock.advance(by: 11 * 60)
    await model.refresh()
    #expect(!harness.partner.sentHeartbeats.isEmpty)

    let encoder = OutboundPayloadKeys.encoder()
    let payloads =
      try harness.partner.sentHeartbeats.map { try encoder.encode($0) }
      + harness.partner.sentTamperEvents.map { try encoder.encode($0) }
      + harness.partner.sentUnlockRequests.map { try encoder.encode($0) }
    for data in payloads {
      let text = String(decoding: data, as: UTF8.self)
      for value in ["\"C\"", "\"c\"", "shieldStyle", "shield_style", "debug", "variant", "direction"] {
        #expect(!text.contains(value), "outbound payload carries \(value)")
      }
    }
    #expect(try outboundKeys(harness.partner).isSubset(of: OutboundPayloadKeys.allowlist))
    for request in harness.partner.sentWeakeningRequests {
      #expect(!String(describing: request).contains("variant"))
    }
  }
}
