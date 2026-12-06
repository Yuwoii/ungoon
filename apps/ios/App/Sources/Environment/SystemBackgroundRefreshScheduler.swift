import BackgroundTasks
import Foundation

/// BGTaskScheduler-backed requests (TA-3b). The launch handler is SwiftUI's `.backgroundTask(.appRefresh(_:))` in
/// `UngoonApp`; this type only submits and cancels. `submit` fails in the Simulator and when Background App
/// Refresh is off; the heartbeat is best effort, so a failure is ignored (the next foreground tries again).
struct SystemBackgroundRefreshScheduler: BackgroundRefreshScheduler {
  func submit(identifier: String, earliestBegin: Date) {
    let request = BGAppRefreshTaskRequest(identifier: identifier)
    request.earliestBeginDate = earliestBegin
    try? BGTaskScheduler.shared.submit(request)
  }

  func cancel(identifier: String) {
    BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
  }
}
