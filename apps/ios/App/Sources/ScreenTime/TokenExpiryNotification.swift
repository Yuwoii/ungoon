// The `Notification.Name` of `ManagedSettingsStore.TokenExpiryMessage` (iOS 26.5, Backlog B1). Compiled ONLY with
// UNGOON_FAMILY_CONTROLS (project.screentime.yml).
// Its own file because of the import: the SDK declares the name as a mutable `static var`, which Swift 6 rejects as
// shared mutable state ("reference to static property 'name' is not concurrency-safe"). `@preconcurrency import`
// lifts that for this one read only; every other file keeps the plain import and its full Sendable checking.
#if UNGOON_FAMILY_CONTROLS
  import Foundation
  @preconcurrency import ManagedSettings

  nonisolated enum TokenExpiryNotification {
    /// Read once per call; never cached in a static of ours.
    static var name: Notification.Name { ManagedSettingsStore.TokenExpiryMessage.name }
  }
#endif
