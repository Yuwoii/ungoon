import Foundation
import Observation
import UngoonCore

/// M6 Lock period (LV-8): set or extend, never shorten, pause or end. Periods are built only by `LockPeriod.make`
/// / `LockPeriod.extended`, so the 1-day … 1-year bounds come from UngoonCore.
@Observable
final class LockPeriodStore {
  enum Variant: String {
    case choose = "M6-Choose"
    case active = "M6-Active"
    case ended = "M6-Ended"
  }

  enum Choice: Hashable {
    case days(Int)
    case pickDate
  }

  let app: AppModel
  let slot: ModuleSlot
  /// From M4-NeedsLockPeriod: the module also moves to Lockdown.
  let makesLockdown: Bool
  var choice: Choice = .days(30)
  var extendChoice: Choice = .days(7)
  var pickedDate: Date
  var startNew = false
  var isConfirming = false
  var errorText: String?

  /// FL-01b setup: a module that is not saved yet. "Lock" then hands the locked draft to `onDraftLocked` and
  /// saves nothing: the module is saved only after its targets are picked.
  let draft: Module?
  private let onDraftLocked: ((Module) async -> Void)?

  init(app: AppModel, slot: ModuleSlot, makesLockdown: Bool = false) {
    self.app = app
    self.slot = slot
    self.makesLockdown = makesLockdown
    draft = nil
    onDraftLocked = nil
    pickedDate = app.calendar.date(byAdding: .day, value: 30, to: app.now) ?? app.now
  }

  /// M4-NeedsLockPeriod "Set a lock period" during setup (FL-01b step 3).
  init(app: AppModel, draft: Module, onDraftLocked: @escaping (Module) async -> Void) {
    self.app = app
    slot = draft.id
    makesLockdown = true
    self.draft = draft
    self.onDraftLocked = onDraftLocked
    pickedDate = app.calendar.date(byAdding: .day, value: 30, to: app.now) ?? app.now
  }

  /// True in setup: the host moves on by itself, the view does not close.
  var isDraft: Bool { draft != nil }

  var module: Module { draft ?? app.modules[slot] ?? .withDefaults(slot) }
  var name: String { ModuleText.name(module) }
  var activeLock: LockPeriod? { module.hasActiveLockPeriod(at: app.now) ? module.lockPeriod : nil }

  var variant: Variant {
    if activeLock != nil { return .active }
    if module.lockPeriod != nil, module.level == .lockdown, !startNew, !makesLockdown {
      return .ended
    }
    return .choose
  }

  static let presets = RuleConstants.lockPeriodPresetDays
  static let extendPresets = [7, 30]

  /// Allowed custom end dates: 1 … 365 days from now.
  var dateRange: ClosedRange<Date> {
    let now = app.now
    let lower =
      app.calendar.date(byAdding: .day, value: RuleConstants.lockPeriodMinimumDays, to: now) ?? now
    let upper =
      app.calendar.date(byAdding: .day, value: RuleConstants.lockPeriodMaximumDays, to: now) ?? now
    return lower...upper
  }

  /// M6-Choose: the period the current choice would create.
  var newPeriod: LockPeriod? {
    switch choice {
    case .days(let days): try? LockPeriod.make(start: app.now, days: days, calendar: app.calendar)
    case .pickDate: try? LockPeriod.make(start: app.now, end: pickedDate, calendar: app.calendar)
    }
  }

  /// M6-Active: the extended period.
  var extendedPeriod: LockPeriod? {
    guard let lock = activeLock else { return nil }
    let newEnd: Date?
    switch extendChoice {
    case .days(let days): newEnd = app.calendar.date(byAdding: .day, value: days, to: lock.end)
    case .pickDate: newEnd = pickedDate
    }
    guard let newEnd else { return nil }
    return try? lock.extended(to: newEnd, now: app.now, calendar: app.calendar)
  }

  func endsText(_ period: LockPeriod?) -> String {
    guard let period else { return String(localized: "Pick an end date 1 day to 1 year from now.") }
    return String(localized: "Ends \(Fmt.dayTime(period.end, app.calendar))")
  }

  func presetLabel(_ days: Int) -> String {
    days == 365 ? String(localized: "1 y") : String(localized: "\(String(days)) d")
  }

  /// VoiceOver: "7 days, ends 10 December, 14:00".
  func presetAccessibilityLabel(_ days: Int) -> String {
    let end = app.calendar.date(byAdding: .day, value: days, to: app.now) ?? app.now
    return String(localized: "\(days) days, ends \(Fmt.dayTime(end, app.calendar))")
  }

  /// VoiceOver on the M6-Active extend chips: counted from the current lock end, like `extendedPeriod`.
  func extendAccessibilityLabel(_ days: Int) -> String {
    let start = activeLock?.end ?? app.now
    let end = app.calendar.date(byAdding: .day, value: days, to: start) ?? start
    return String(localized: "Add \(days) days, ends \(Fmt.dayTime(end, app.calendar))")
  }

  /// The one-time confirmation (⚙ M6-Choose).
  var confirmTitle: String {
    guard let end = newPeriod?.end else { return String(localized: "Lock?") }
    return String(localized: "Lock until \(Fmt.day(end, app.calendar))?")
  }

  var timeLeftText: String {
    guard let lock = activeLock else { return "" }
    return String(
      localized: "\(Fmt.duration(seconds: Int(lock.end.timeIntervalSince(app.now)))) left")
  }

  /// M6-Choose primary action, after the one-time confirmation. Returns true when saved.
  func lock() async -> Bool {
    guard let period = newPeriod else { return false }
    var proposed = module
    proposed.lockPeriod = period
    if makesLockdown {
      proposed.level = .lockdown
      proposed.isEnabled = true
    }
    if let onDraftLocked {
      errorText = nil
      await onDraftLocked(proposed)
      return true
    }
    return await save(proposed)
  }

  func extend() async -> Bool {
    guard let period = extendedPeriod else { return false }
    var proposed = module
    proposed.lockPeriod = period
    return await save(proposed)
  }

  private func save(_ proposed: Module) async -> Bool {
    switch app.gate(for: proposed) {
    case .applyNow:
      if app.modules[slot] == nil { app.setUpModules([proposed]) }
      await app.commit(proposed)
      errorText = nil
      return true
    case .rejected(let error):
      errorText = RuleErrorText.message(error, calendar: app.calendar)
      return false
    default:
      errorText = String(localized: "That change isn't possible right now.")
      return false
    }
  }
}
