import Foundation

// Issue 10 (false "Protection is off" after a cold start), PF-06: Apple documents the authorisation status as
// "The initial value is always notDetermined". Right after a cold start the first read can therefore be
// `.notDetermined` although access is on. One such read must never count as "access was switched off" (TA-1: streaks
// restart, the partner is told, T6 appears). The rule below is the only place that decides when an answer has settled.

/// When a Screen Time authorisation answer counts (PF-06): `.approved` counts at once; anything else is read again
/// every `interval` until `window` has passed, and counts only if it is still not `.approved` then.
///
/// It only reads. It never requests authorisation: a silent request would switch access back on after a real
/// switch-off and hide the gap from the partner (TA-1).
public struct AuthorizationSettle: Sendable, Hashable {
  /// The pause between two reads.
  public var interval: Duration
  /// How long a non-approved answer is read again before it counts.
  public var window: Duration

  public init(interval: Duration, window: Duration) {
    self.interval = interval
    self.window = window
  }

  /// About 3 s in steps of 300 ms (issue 10).
  public static let standard = AuthorizationSettle(
    interval: .milliseconds(300), window: .seconds(3))

  /// How many times a non-approved answer is read again after the first read (the window in whole intervals,
  /// rounded up; 0 when there is no interval or no window).
  public var rereadLimit: Int {
    guard interval > .zero, window > .zero else { return 0 }
    return Int((window / interval).rounded(.up))
  }

  /// The settled answer. `read` is asked once, and again after each `pause` while the answer is not `.approved` and
  /// the window is not over; the first `.approved` ends it early. `pause` is injected so tests and the fake never
  /// wait real seconds.
  public func settled(
    read: @Sendable () async -> ScreenTimeAuthorization,
    pause: @Sendable (Duration) async -> Void = AuthorizationSettle.wait
  ) async -> ScreenTimeAuthorization {
    var status = await read()
    var rereadsLeft = rereadLimit
    while status != .approved, rereadsLeft > 0 {
      await pause(interval)
      status = await read()
      rereadsLeft -= 1
    }
    return status
  }

  /// The real pause. It does not end early when the caller's task is cancelled: a window that was cut short would
  /// turn an unsettled answer into a conclusion.
  public static let wait: @Sendable (Duration) async -> Void = { duration in
    await Task.detached { try? await Task.sleep(for: duration) }.value
  }
}
