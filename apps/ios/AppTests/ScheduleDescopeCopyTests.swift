import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// R2-4 descope (owner 2026-12-13: F5 schedules and allowances after release). M2's read-only rows promise no
/// schedule editor and no usage tracking: every module blocks all day, and Commit's minutes are counted when an open
/// starts (`ModuleRuntime.completeCommitOpen`).
@MainActor
@Suite("R2-4: honest schedule and open-time copy (M2, M4)")
struct ScheduleDescopeCopyTests {
  private static func slot(_ model: AppModel, level: Level) -> ModuleSlot? {
    model.modules.values.first { $0.level == level }?.id
  }

  @Test("M2: every module blocks all day; no \"Always\" schedule wording")
  func scheduleLine() throws {
    let model = PreviewData.model(.protected)
    let slot = try #require(model.modules.keys.first)
    let store = ModuleDetailStore(app: model, slot: slot)
    #expect(store.scheduleLine == "All day, every day")
  }

  @Test("M2 Commit: minutes a day plus a footer that says how an open is counted")
  func commitOpenTime() throws {
    let model = PreviewData.model(.protected)
    let slot = try #require(Self.slot(model, level: .commit))
    let minutes = try #require(model.modules[slot]?.commit.allowanceMinutes)
    let store = ModuleDetailStore(app: model, slot: slot)
    #expect(store.allowanceLine == "\(minutes) min a day")
    #expect(
      store.allowanceFooter
        == "Each open takes up to \(RuleConstants.commitSessionMaxMinutes) min from today's minutes when it starts. "
        + "When they are used, an open lasts \(RuleConstants.commitExtensionMinutes) min "
        + "and today is not a clean day.")
  }

  @Test("M2 Nudge: no open-time footer")
  func nudgeHasNoFooter() throws {
    let model = PreviewData.model(.protected)
    let slot = try #require(Self.slot(model, level: .nudge))
    #expect(ModuleDetailStore(app: model, slot: slot).allowanceFooter == nil)
  }

  @Test("M4 Commit card names minutes of opens, not a usage allowance")
  func levelSummary() throws {
    let model = PreviewData.model(.protected)
    let module = try #require(model.modules.values.first { $0.level == .commit })
    #expect(
      ModuleText.levelSummary(.commit, module: module)
        == "A wait that grows, a typed reason, \(module.commit.allowanceMinutes) min of opens a day.")
  }
}
