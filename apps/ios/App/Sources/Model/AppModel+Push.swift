import Foundation
import UngoonCore

// §8.3 / ON-7: push token registration and push-tap routing. The rules are in `PushTokenStore` and `PushPayload`
// (pure, tested on Linux); UIKit only hands tokens and taps over (`Services/Live/PushRegistration.swift`).
extension AppModel {
  /// The app (`UngoonApp`) attaches the UserDefaults-backed store and the UIKit registrar before the first launch.
  func attachPush(tokens: PushTokenStore, registrar: any RemotePushRegistrar) {
    pushTokens = tokens
    pushRegistrar = registrar
  }

  var pushTokenContext: PushTokenContext {
    PushTokenContext(
      isSignedIn: account != nil, permission: notificationPermission,
      isPartnerStateKnown: isPartnerStateKnown,
      hasPushRelationship: myPartner != .none || !friends.isEmpty)
  }

  /// Brings the server's copy of this install's token in line with the state: asks iOS for a token, upserts it,
  /// or deletes the row (unpair-to-none). Failures are left for the next foreground; nothing is shown.
  func syncPushRegistration() async {
    switch pushTokens.plan(pushTokenContext) {
    case .none:
      return
    case .requestToken:
      pushTokens.noteTokenRequested()
      pushRegistrar.register()
    case .upload(let registration):
      do {
        try await env.partner.registerPushToken(registration)
        pushTokens.noteUploaded(registration)
      } catch {}
    case .delete(let deviceID):
      do {
        try await env.partner.deletePushToken(deviceID: deviceID)
        pushTokens.noteDeleted()
      } catch {}
    }
  }

  /// A sync from a synchronous intent (a new invite, a new friend). Not awaited by the caller.
  func schedulePushRegistrationSync() {
    Task { await syncPushRegistration() }
  }

  /// `didRegisterForRemoteNotificationsWithDeviceToken`.
  func pushTokenReceived(_ token: Data) async {
    pushTokens.receive(token)
    await syncPushRegistration()
  }

  /// §8.3: after every successful sign-in, whatever the partner state or the notification permission: the server
  /// drops other accounts' rows for this install (`rpc/claim_device`). A failure is left alone: the next
  /// `register_device_token` on this phone removes those rows too.
  func claimThisDevice() async {
    try? await env.partner.claimDevice(deviceID: pushTokens.deviceID)
  }

  /// Sign-out (and the device side of "Delete account"): the row goes while the session still exists. Whether the
  /// call worked or not, this phone forgets the row: without a session it can never be deleted from here (the
  /// server drops it with the account, or when APNs reports the token unregistered).
  func unregisterPushToken() async {
    if account != nil, pushTokens.isUploaded {
      try? await env.partner.deletePushToken(deviceID: pushTokens.deviceID)
    }
    pushTokens.noteDeleted()
  }

  // MARK: Push taps

  /// A tapped Ungoon push (the app delegate parsed it). Ignored until the first run is finished.
  func openPush(_ payload: PushPayload) async {
    guard onboardingComplete else { return }
    // A cold start from the tap: the partner state may not be loaded yet.
    if account == nil || !isPartnerStateKnown { await refreshPartner() }
    switch payload.destination {
    case .answerRequest(let id):
      showHome()
      pushedRequest = await openFriendRequest(id)
    case .unlockStatus(let id):
      showHome()
      homePath = [.unlockStatus(requestID: id)]
    case .weakeningAnswer(let id):
      showHome()
      if let slot = weakeningRequests.first(where: { $0.value.id == id })?.key {
        homePath = [.module(slot)]
      }
    case .alerts:
      if friends.count == 1, let friend = friends.first {
        showHome()
        homePath = [.alerts(friend)]
      } else {
        homePath = []
        selectedTab = .partner
      }
    case .partnerTab:
      selectedTab = .partner
    case .requests:
      selectedTab = .partner
      partnerPath = [.requests]
      await refreshRequests()
    case .home:
      showHome()
    }
  }

  /// P6: the friend's open request with this id; nil when it is already answered, expired or withdrawn (Home then
  /// shows the friend's current state).
  func openFriendRequest(_ id: UUID) async -> PartnerRequest? {
    for friend in friends {
      guard let overview = try? await env.partner.overview(friend: friend.id) else { continue }
      if let request = overview.openRequest, request.id == id { return request }
    }
    return nil
  }
}
