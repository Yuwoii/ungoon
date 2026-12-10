import Foundation
import Testing

@testable import UngoonCore

/// Issue 11 §2 (owner decisions 2026-12-09): the second block-screen button and the plain subtitle per level.
@Suite("Block-screen copy per level (issue 11)")
struct ShieldCopyRulesTests {
  private static let later = Date(timeIntervalSince1970: 1_800_000_000)
  private static let nonPlainStates: [ShieldSubtitleState] = [
    .capReached(until: later), .allowanceUsed(until: later), .lockedUntil(later), .requestPending(sentAt: later),
  ]

  @Test("Pause first: \"Open after 8 seconds\", paired or not", arguments: [true, false])
  func nudge(paired: Bool) {
    #expect(
      ShieldCopyRules.secondaryButton(level: .nudge, paired: paired, state: .plain)
        == .openAfterPause(seconds: RuleConstants.nudgePauseDefaultSeconds))
    #expect(
      ShieldCopyRules.plainSubtitle(level: .nudge, paired: paired)
        == .opensAfterPause(
          seconds: RuleConstants.nudgePauseDefaultSeconds, sessionMinutes: RuleConstants.nudgeSessionMinutes))
  }

  @Test("Commit: \"Give a reason to open\", paired or not", arguments: [true, false])
  func commit(paired: Bool) {
    #expect(ShieldCopyRules.secondaryButton(level: .commit, paired: paired, state: .plain) == .giveReason)
    #expect(
      ShieldCopyRules.plainSubtitle(level: .commit, paired: paired)
        == .reasonWhileWaiting(sessionMinutes: RuleConstants.commitSessionMaxMinutes))
  }

  @Test func lockdownPairedAsksThePartner() {
    #expect(ShieldCopyRules.secondaryButton(level: .lockdown, paired: true, state: .plain) == .askPartner)
    #expect(ShieldCopyRules.plainSubtitle(level: .lockdown, paired: true) == .partnerOnly)
  }

  @Test func lockdownSoloOpensTheApp() {
    #expect(ShieldCopyRules.secondaryButton(level: .lockdown, paired: false, state: .plain) == .openApp)
    #expect(ShieldCopyRules.plainSubtitle(level: .lockdown, paired: false) == .openAppForHelp)
  }

  @Test("Unknown slot (PF-09): \"Open {app}\"", arguments: [true, false])
  func unknownSlot(paired: Bool) {
    #expect(ShieldCopyRules.secondaryButton(level: nil, paired: paired, state: .plain) == .openApp)
    #expect(ShieldCopyRules.plainSubtitle(level: nil, paired: paired) == .openAppForHelp)
    for state in Self.nonPlainStates {
      #expect(ShieldCopyRules.secondaryButton(level: nil, paired: paired, state: state) == .openApp)
    }
  }

  @Test(
    "Any app-written state (no opens left, minutes used, lock period, request sent): \"Open {app}\"",
    arguments: [Level.nudge, .commit, .lockdown], [true, false])
  func stateMeansOpenApp(level: Level, paired: Bool) {
    for state in Self.nonPlainStates {
      #expect(ShieldCopyRules.secondaryButton(level: level, paired: paired, state: state) == .openApp)
    }
  }

  @Test func numbersComeFromRuleConstants() {
    #expect(RuleConstants.nudgePauseDefaultSeconds == 8)
    #expect(RuleConstants.nudgeSessionMinutes == 10)
    #expect(RuleConstants.commitSessionMaxMinutes == 10)
  }

  // MARK: shield.paired

  @Test func pairedKeyIsOneBooleanKey() {
    #expect(ShieldAppGroupKeys.paired == "shield.paired")
  }

  @Test func pairedFlagRoundTripsAndFallsBackToFalse() throws {
    let suite = "ungoon.tests.shieldPaired.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let key = ShieldAppGroupKeys.paired
    // Missing key: not sure → false.
    #expect(ShieldPairedFlag.stored(in: defaults) == false)
    ShieldPairedFlag.store(true, in: defaults)
    #expect(defaults.object(forKey: key) as? Bool == true)
    #expect(ShieldPairedFlag.stored(in: defaults))
    ShieldPairedFlag.store(false, in: defaults)
    #expect(ShieldPairedFlag.stored(in: defaults) == false)
    ShieldPairedFlag.store(true, in: defaults)
    ShieldPairedFlag.store(nil, in: defaults)
    #expect(defaults.object(forKey: key) == nil)
    #expect(ShieldPairedFlag.stored(in: defaults) == false)
    // Wrong types never read as paired.
    for junk: Any in ["true", "yes", Data([1]), ["paired": true], Date()] {
      defaults.set(junk, forKey: key)
      #expect(ShieldPairedFlag.stored(in: defaults) == false, "\(junk)")
    }
  }

  @Test func missingPairedFlagGivesOpenAppOnLockdown() throws {
    let suite = "ungoon.tests.shieldPaired.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let paired = ShieldPairedFlag.stored(in: defaults)
    #expect(ShieldCopyRules.secondaryButton(level: .lockdown, paired: paired, state: .plain) == .openApp)
  }
}
