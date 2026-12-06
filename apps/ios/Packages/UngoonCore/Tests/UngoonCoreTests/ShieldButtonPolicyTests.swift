import Foundation
import Testing

@testable import UngoonCore

/// G2 / G3: the ShieldAction extension's button policy (Improvement Round 1 Step 1, slice A).
@Suite("G2 shield button policy")
struct ShieldButtonPolicyTests {
  @Test(arguments: [true, false])
  func primaryAlwaysCloses(directOpen: Bool) {
    #expect(ShieldButtonPolicy.outcome(for: .primary, directOpenAvailable: directOpen) == .close)
  }

  @Test func secondaryOpensUngoonWhenDirectOpenIsAvailable() {
    let outcome = ShieldButtonPolicy.outcome(for: .secondary, directOpenAvailable: true)
    #expect(outcome == .openApp)
    #expect(ShieldButtonPolicy.writesHandoff(outcome))
  }

  @Test func notifyThenCloseOnlyWithoutDirectOpen() {
    // Slice F only: a 26.5+ device always has direct open, so this branch is never taken there.
    #expect(
      ShieldButtonPolicy.outcome(for: .secondary, directOpenAvailable: false) == .notifyThenClose)
    for press in ShieldButtonPress.allCases {
      #expect(
        ShieldButtonPolicy.outcome(for: press, directOpenAvailable: true) != .notifyThenClose)
    }
  }

  @Test(arguments: [ShieldButtonPress.submenu, .unknown])
  func submenuAndUnknownClose(press: ShieldButtonPress) {
    for directOpen in [true, false] {
      let outcome = ShieldButtonPolicy.outcome(for: press, directOpenAvailable: directOpen)
      #expect(outcome == .close)
      #expect(!ShieldButtonPolicy.writesHandoff(outcome))
    }
  }

  @Test func noPressRedrawsInStepOne() {
    for press in ShieldButtonPress.allCases {
      for directOpen in [true, false] {
        #expect(ShieldButtonPolicy.outcome(for: press, directOpenAvailable: directOpen) != .redraw)
      }
    }
  }
}
