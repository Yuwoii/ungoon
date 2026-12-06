import Foundation
import Testing

@testable import UngoonCore

@Suite("G11 lifting scope and Monitor re-shield decision (Step 1 slice E)")
struct ShieldLiftRulesTests {
  @Test func noTargetLiftsWholeModule() {
    #expect(
      ShieldLiftScope.decide(target: nil, targetInSelection: false, moduleHasCategories: false)
        == .wholeModule)
    #expect(
      ShieldLiftScope.decide(target: nil, targetInSelection: true, moduleHasCategories: false)
        == .wholeModule)
  }

  @Test func categoryTargetLiftsWholeModule() {
    #expect(
      ShieldLiftScope.decide(target: .category, targetInSelection: true, moduleHasCategories: true)
        == .wholeModule)
    #expect(
      ShieldLiftScope.decide(
        target: .category, targetInSelection: true, moduleHasCategories: false) == .wholeModule)
  }

  @Test func tokenInSelectionWithoutCategoriesLiftsOnlyThatToken() {
    #expect(
      ShieldLiftScope.decide(
        target: .application, targetInSelection: true, moduleHasCategories: false) == .application)
    #expect(
      ShieldLiftScope.decide(
        target: .webDomain, targetInSelection: true, moduleHasCategories: false) == .webDomain)
  }

  @Test(arguments: [ShieldTargetKind.application, .webDomain])
  func tokenMatchedOnlyThroughACategoryLiftsWholeModule(kind: ShieldTargetKind) {
    #expect(
      ShieldLiftScope.decide(target: kind, targetInSelection: false, moduleHasCategories: true)
        == .wholeModule)
    #expect(
      ShieldLiftScope.decide(target: kind, targetInSelection: false, moduleHasCategories: false)
        == .wholeModule)
  }

  @Test(arguments: [ShieldTargetKind.application, .webDomain])
  func tokenInSelectionButModuleAlsoShieldsCategoriesLiftsWholeModule(kind: ShieldTargetKind) {
    #expect(
      ShieldLiftScope.decide(target: kind, targetInSelection: true, moduleHasCategories: true)
        == .wholeModule)
  }

  @Test func reshieldWithoutSessionReapplies() {
    #expect(ReshieldDecision.decide(session: nil, now: TS.now) == .reapply)
  }

  @Test func reshieldAtOrAfterTheEndReapplies() {
    let session = SessionRequest(slot: .social, until: TS.now, kind: .nudge)
    #expect(ReshieldDecision.decide(session: session, now: TS.now) == .reapply)
    #expect(
      ReshieldDecision.decide(session: session, now: TS.now.addingTimeInterval(600)) == .reapply)
  }

  @Test func reshieldSlightlyEarlyStillReapplies() {
    let session = SessionRequest(
      slot: .social, until: TS.now.addingTimeInterval(ReshieldDecision.earlyToleranceSeconds),
      kind: .nudge)
    #expect(ReshieldDecision.decide(session: session, now: TS.now) == .reapply)
  }

  @Test func reshieldSkipsANewerRunningSession() {
    let session = SessionRequest(
      slot: .gaming, until: TS.now.addingTimeInterval(9 * 60), kind: .commit)
    #expect(ReshieldDecision.decide(session: session, now: TS.now) == .skipNewerSession)
  }

  @Test func reshieldMonitorNameRoundTripsForEverySlot() {
    for slot in ModuleSlot.allCases {
      let name = ReshieldSchedule.name(for: slot)
      #expect(name.hasPrefix("ungoon.reshield."))
      #expect(ReshieldSchedule.slot(fromName: name) == slot)
    }
    #expect(ReshieldSchedule.slot(fromName: "ungoon.schedule.social") == nil)
  }
}
