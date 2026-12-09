import Foundation
import Synchronization

/// A call that must not be waited for longer than a few seconds: its answer, or a fallback when the answer does
/// not come in time. Used for the read of Safari's switch (`SafariBlockerCoordinator.detect`): the background
/// check-in waits for that read before its heartbeat, and a system call whose completion never fires must not cost
/// the heartbeat.
///
/// The call itself is not cancelled (a system completion handler cannot be): it runs on and a late answer is
/// dropped.
nonisolated enum FirstAnswer {
  static func value<Value: Sendable>(
    within seconds: TimeInterval, otherwise fallback: Value,
    of operation: @escaping @Sendable () async -> Value
  ) async -> Value {
    await withCheckedContinuation { continuation in
      let once = SingleResume(continuation)
      let timer = Task {
        // Cancelled = the answer came first.
        guard (try? await Task.sleep(for: .seconds(max(0, seconds)))) != nil else { return }
        once.resume(returning: fallback)
      }
      Task {
        once.resume(returning: await operation())
        timer.cancel()
      }
    }
  }
}

/// Resumes its continuation with the first value it is given and ignores every later one.
private nonisolated final class SingleResume<Value: Sendable>: Sendable {
  private let waiting: Mutex<CheckedContinuation<Value, Never>?>

  init(_ continuation: CheckedContinuation<Value, Never>) {
    waiting = Mutex(continuation)
  }

  func resume(returning value: Value) {
    let continuation = waiting.withLock { waiting -> CheckedContinuation<Value, Never>? in
      defer { waiting = nil }
      return waiting
    }
    continuation?.resume(returning: value)
  }
}
