import Foundation

/// R2-2: one "replace my whole set" upload whose value is derived from on-device state (streak counts for the
/// partner now; the kind-free squad stats later, vault 11 Squads D7). Sends only when the value differs from what the
/// server last accepted, never two uploads at once, and never drops a change:
/// - a call while one is running makes the running one loop once more with the newest value;
/// - a failed send keeps the last accepted value, so the next trigger (change, foreground, heartbeat) tries again.
@MainActor
final class ChangePublisher<Value: Equatable> {
  /// What the server last accepted; nil = nothing in this process yet, so the first chance after launch (or after
  /// `forget()`, e.g. on pairing) publishes.
  private(set) var published: Value?
  private var isPublishing = false
  private var changedWhilePublishing = false

  /// Unpaired, signed out, account switched: the next eligible call publishes again.
  func forget() { published = nil }

  /// - Parameters:
  ///   - eligible: checked first and before every repeat (e.g. "I have a partner of my own").
  ///   - current: the value to publish now (re-read on every pass).
  ///   - send: the upload; throwing leaves `published` unchanged.
  func publishIfNeeded(
    eligible: () -> Bool, current: () -> Value, send: (Value) async throws -> Void
  ) async {
    guard eligible() else { return }
    guard !isPublishing else {
      changedWhilePublishing = true
      return
    }
    isPublishing = true
    defer { isPublishing = false }
    repeat {
      changedWhilePublishing = false
      let value = current()
      guard value != published else { continue }
      do {
        try await send(value)
        published = value
      } catch {
        return  // kept for the next trigger
      }
    } while changedWhilePublishing && eligible()
  }
}

/// R2-2: a publisher registered on the day-close hook (`AppModel.publishOnDayClose()`). Each one decides itself
/// whether it may send (paired, in a squad, …) and what; the hook only runs them in order.
struct DayClosePublisher {
  let name: String
  let publish: @MainActor () async -> Void
}
