// §8.3 / ON-7: the UIKit side of remote pushes. Mac only (UIKit and UserNotifications; excluded from the Linux
// type-check). No rules here: `PushTokenStore` decides when to ask for and upload the token, `PushPayload` where a
// tap goes, `AppModel+Push.swift` wires them. This file only hands tokens and taps over.
//
// Without the `aps-environment` entitlement (Simulator build, `project.yml`) iOS calls
// `didFailToRegisterForRemoteNotificationsWithError`, which is ignored: the fake backend needs no token.
import UIKit
import UserNotifications

/// Asks iOS for the APNs token. The answer arrives at `PushAppDelegate`.
final class UIKitRemotePushRegistrar: RemotePushRegistrar {
  func register() { UIApplication.shared.registerForRemoteNotifications() }
}

/// `@UIApplicationDelegateAdaptor` in `UngoonApp`. Holds the model weakly once attached; a token or a tap that
/// arrives before that (a cold start from a notification) waits here.
final class PushAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  private weak var model: AppModel?
  private var waitingToken: Data?
  private var waitingTap: PushPayload?

  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    // Must be set before launch finishes, or the tap that started the app is never delivered.
    UNUserNotificationCenter.current().delegate = self
    return true
  }

  /// Called once from `UngoonApp` when the scene is up.
  func attach(_ model: AppModel) {
    self.model = model
    if let token = waitingToken {
      waitingToken = nil
      Task { await model.pushTokenReceived(token) }
    }
    if let tap = waitingTap {
      waitingTap = nil
      Task { await model.openPush(tap) }
    }
  }

  func application(
    _ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    guard let model else {
      waitingToken = deviceToken
      return
    }
    Task { await model.pushTokenReceived(deviceToken) }
  }

  func application(
    _ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error
  ) {
    // No entitlement (Simulator) or no network: the next foreground asks again. Never logged (D7: nothing to log).
  }

  // MARK: UNUserNotificationCenterDelegate

  /// A tap on a notification. Ungoon remote pushes and the local squad reminder (SQ-6) route; the local check-in
  /// reminder (TA-3a) just opens the app.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let payload =
      response.actionIdentifier == UNNotificationDefaultActionIdentifier
      ? PushPayload(userInfo: response.notification.request.content.userInfo) : nil
    if let payload {
      Task { @MainActor in self.deliverTap(payload) }
    }
    completionHandler()
  }

  /// In the foreground a partner push still shows as a banner (it is about someone else, so it is news), and so does
  /// the squad's Sunday reminder (tapping it opens the check-in); the TA-3a reminder stays silent as before.
  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let payload = PushPayload(userInfo: notification.request.content.userInfo)
    // UR-3 / UR-7 (build 8): the screen showing that state re-reads it from the backend at once.
    if let payload {
      Task { @MainActor in self.deliverForeground(payload) }
    }
    completionHandler(payload != nil ? [.banner, .list, .sound] : [])
  }

  private func deliverForeground(_ payload: PushPayload) {
    guard let model else { return }
    Task { await model.handleForegroundPush(payload) }
  }

  private func deliverTap(_ payload: PushPayload) {
    guard let model else {
      waitingTap = payload
      return
    }
    Task { await model.openPush(payload) }
  }
}
