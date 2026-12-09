import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Issue 11 §2: the app writes `shield.paired` (one boolean, App Group; fake here) at launch and whenever the pairing
/// changes, so the Lockdown block screen can say "Ask partner to open". Not known → key removed → "Open {app}".
@MainActor
@Suite("shield.paired for the block screen (issue 11)")
struct ShieldPairedFlagTests {
  private func appGroup(_ harness: Harness) throws -> FakeShieldSubtitleWriter {
    try #require(harness.model.env.fakeShieldSubtitles)
  }

  @Test func pairedAfterTheFirstRefreshAndAtLaunch() async throws {
    let harness = await Harness.protected()
    let group = try appGroup(harness)
    #expect(group.storedPaired == true)
    await harness.model.launch()
    #expect(group.storedPaired == true)
  }

  @Test func soloWritesFalse() async throws {
    let harness = await Harness.protected(paired: false)
    let group = try appGroup(harness)
    await harness.model.launch()
    #expect(group.storedPaired == false)
  }

  @Test func unpairingWritesFalseAtOnce() async throws {
    let harness = await Harness.protected()
    let group = try appGroup(harness)
    try await harness.model.unpair()
    #expect(group.storedPaired == false)
  }

  @Test func pairingWritesTrueAtOnce() async throws {
    let harness = await Harness.protected(paired: false)
    let group = try appGroup(harness)
    harness.model.setMyPartner(.paired(PreviewData.sam))
    #expect(group.storedPaired == true)
    harness.model.setMyPartner(.none)
    #expect(group.storedPaired == false)
  }

  @Test func signingOutWritesFalse() async throws {
    let harness = await Harness.protected()
    let group = try appGroup(harness)
    await harness.model.signOutAndForget()
    #expect(group.storedPaired == false)
  }

  @Test("Launch while the backend cannot be reached: not known, the key is removed (block screen: \"Open {app}\")")
  func unknownAtLaunchRemovesTheKey() async throws {
    let harness = Harness()
    harness.partner.account = PreviewData.alex
    harness.partner.partnerState = .paired(PreviewData.sam)
    harness.partner.isOffline = true
    let group = try appGroup(harness)
    group.writePaired(true)  // what an earlier run left behind
    await harness.model.launch()
    #expect(group.storedPaired == nil)
    #expect(
      ShieldCopyRules.secondaryButton(
        level: .lockdown, paired: group.storedPaired == true, state: .plain) == .openApp)
  }
}
