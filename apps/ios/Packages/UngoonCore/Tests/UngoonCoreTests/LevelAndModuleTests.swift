import Foundation
import Testing

@testable import UngoonCore

@Suite("LV-1 levels, MO-1 slots, ON-6 defaults")
struct LevelAndModuleTests {
  @Test func levelOrderingIsWeakerThan() {
    #expect(Level.nudge < .commit)
    #expect(Level.commit < .lockdown)
    #expect([Level.commit, .lockdown, .nudge].max() == .lockdown)
    #expect(Level.allCases.sorted() == [.nudge, .commit, .lockdown])
  }

  @Test(arguments: [
    (Level.nudge, Level.commit, true), (.nudge, .lockdown, true), (.commit, .lockdown, true),
    (.commit, .nudge, false), (.lockdown, .nudge, false), (.lockdown, .commit, false),
    (.nudge, .nudge, false), (.commit, .commit, false), (.lockdown, .lockdown, false),
  ])
  func isWeaker(lhs: Level, rhs: Level, expected: Bool) {
    #expect(lhs.isWeaker(than: rhs) == expected)
    #expect(rhs.isStronger(than: lhs) == expected)
  }

  @Test(arguments: [
    (ModuleKind.social, Level.nudge), (.gaming, .commit), (.gambling, .lockdown),
    (.porn, .lockdown),
    (.custom, .nudge),
  ])
  func defaultLevelPerKindFollowsBriefD5(kind: ModuleKind, level: Level) {
    #expect(kind.defaultLevel == level)
  }

  @Test func defaultModulesAreAlwaysOnWithWebFilters() {
    let porn = Module.withDefaults(.porn)
    #expect(porn.level == .lockdown)
    #expect(porn.schedule == .always)
    #expect(porn.webFilter.adultFilter)
    #expect(!porn.webFilter.gamblingList)
    #expect(Module.withDefaults(.gambling).webFilter.gamblingList)
    #expect(Module.withDefaults(.social).webFilter == .off)
    #expect(Module.withDefaults(.gaming).commit.allowanceMinutes == 30)
    #expect(Module.withDefaults(.social).nudge == NudgeSettings(pauseSeconds: 8, openCap: 10))
  }

  @Test func slotsAreFourPresetsPlusThreeCustom() {
    #expect(ModuleSlot.allCases.count == 4 + RuleConstants.maxCustomModules)
    #expect(ModuleSlot.customSlots.allSatisfy { $0.kind == .custom })
    #expect(ModuleSlot.presets.map(\.kind) == [.social, .gaming, .gambling, .porn])
    #expect(ModuleSlot.custom2.rawValue == "custom_2")
  }

  @Test func validDefaultModulesPassValidation() throws {
    for slot in ModuleSlot.allCases { try Module.withDefaults(slot).validate() }
  }

  @Test(arguments: [2, 31, 0, -1])
  func invalidPauseRejected(seconds: Int) {
    var module = Module.withDefaults(.social)
    module.nudge.pauseSeconds = seconds
    #expect(throws: RuleError.invalidPause) { try module.validate() }
  }

  @Test(arguments: [3, 30])
  func pauseBoundsAccepted(seconds: Int) throws {
    var module = Module.withDefaults(.social)
    module.nudge.pauseSeconds = seconds
    try module.validate()
  }

  @Test(arguments: [0, 51])
  func invalidOpenCapRejected(cap: Int) {
    var module = Module.withDefaults(.social)
    module.nudge.openCap = cap
    #expect(throws: RuleError.invalidOpenCap) { try module.validate() }
  }

  @Test(arguments: [-5, 3, 481, 485, 7])
  func invalidAllowanceRejected(minutes: Int) {
    var module = Module.withDefaults(.gaming)
    module.commit.allowanceMinutes = minutes
    #expect(throws: RuleError.invalidAllowance) { try module.validate() }
  }

  @Test(arguments: [0, 5, 30, 480])
  func allowanceStepsAccepted(minutes: Int) throws {
    var module = Module.withDefaults(.gaming)
    module.commit.allowanceMinutes = minutes
    try module.validate()
  }

  @Test func invalidCooldownRejected() {
    var module = Module.withDefaults(.gaming)
    module.commit.cooldownBaseSeconds = 10
    #expect(throws: RuleError.invalidCooldown) { try module.validate() }
    module.commit.cooldownBaseSeconds = 300
    module.commit.cooldownCapSeconds = 120
    #expect(throws: RuleError.invalidCooldown) { try module.validate() }
  }

  @Test(arguments: ["", "   ", String(repeating: "x", count: 25)])
  func invalidCustomLabelRejected(label: String) {
    var module = Module.withDefaults(.custom1)
    module.customLabel = label
    #expect(throws: RuleError.invalidCustomLabel) { try module.validate() }
  }

  @Test func customLabelOnlyOnCustomModules() throws {
    var custom = Module.withDefaults(.custom1)
    custom.customLabel = String(repeating: "x", count: 24)
    try custom.validate()
    var social = Module.withDefaults(.social)
    social.customLabel = "Reddit"
    #expect(throws: RuleError.customLabelOnPresetModule) { try social.validate() }
  }

  @Test func overCapSelectionRejectedByValidation() {
    var module = Module.withDefaults(.social)
    module.targets = TS.targets(apps: 51)
    #expect(throws: RuleError.tokenLimitExceeded([.applications: 1])) { try module.validate() }
  }

  @Test func invalidStoredDomainRejected() {
    var module = Module.withDefaults(.porn)
    module.webFilter.customDomains = ["https://example.com/x"]
    #expect(throws: RuleError.invalidDomain) { try module.validate() }
  }

  @Test func invalidScheduleRejected() {
    var module = Module.withDefaults(.social)
    module.schedule = .windows([])
    #expect(throws: RuleError.invalidSchedule) { try module.validate() }
  }
}
