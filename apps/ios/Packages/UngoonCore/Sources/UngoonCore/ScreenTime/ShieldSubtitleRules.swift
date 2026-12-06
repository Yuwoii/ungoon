import Foundation

extension ShieldSubtitleState {
  /// What the block screen of `module` may show as its subtitle right now (05 User Flows S1-CapReached,
  /// S3-LockedUntil, S3-RequestPending; Improvement Round 1 Step 1). The app writes the result to
  /// `shield.subtitleState.<slot>`; the ShieldConfiguration extension only reads it.
  ///
  /// - A Nudge module whose daily opens are used up → `.capReached` ("No opens left today"), valid until the day ends.
  /// - A Commit module with a daily allowance that is used up → `.allowanceUsed` ("Today's minutes are used",
  ///   S2-AllowanceUsed), valid until the day ends.
  /// - A Lockdown module with a partner request in flight (`requestSentAt`, S8 from Step 2D on) →
  ///   `.requestPending`; otherwise with an active lock period → `.lockedUntil(end)`.
  /// - Everything else → `.plain`.
  ///
  /// Pure; `runtime` should already be rolled over to today. Device-only: never leaves the phone.
  public static func current(
    module: Module, runtime: ModuleRuntime, context: DecisionContext, requestSentAt: Date? = nil
  ) -> ShieldSubtitleState {
    // The count resets at the end of the stored local day (LV-3, SC-4): after it, the state reads as `.plain`.
    let dayEnd =
      runtime.dayEndsAt
      ?? runtime.usage.day.next(in: context.calendar).start(in: context.calendar)
      ?? context.now.addingTimeInterval(24 * 3600)
    switch UnlockEngine.decide(module: module, runtime: runtime, context: context) {
    case .dailyLimitReached:
      return .capReached(until: dayEnd)
    case .lockedRequestPartner(let until), .lockedNoPartner(let until):
      if let requestSentAt { return .requestPending(sentAt: requestSentAt) }
      return until.map { .lockedUntil($0) } ?? .plain
    case .cooldown, .reasonRequired:
      let isAllowanceUsed =
        module.level == .commit && module.commit.allowanceMinutes > 0
        && runtime.allowanceRemainingMinutes(module: module) == 0
      return isAllowanceUsed ? .allowanceUsed(until: dayEnd) : .plain
    case .open, .pause:
      return .plain
    }
  }
}
