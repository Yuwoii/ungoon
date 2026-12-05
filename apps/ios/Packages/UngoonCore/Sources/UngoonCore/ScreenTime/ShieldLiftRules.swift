import Foundation

/// The kind of token a hand-off's opaque `target` holds (05 User Flows G2 / G11). The ShieldAction extension knows
/// which handler fired (application, web domain or category); UngoonCore only sees this tag, never the token
/// (ADR-0001, brief D7).
public enum ShieldTargetKind: String, Sendable, Codable, Hashable, CaseIterable {
  case application
  case webDomain
  case category
}

/// What an open lifts in the slot's per-slot store (G11; Improvement Round 1 Step 1 slice E).
public enum ShieldLiftScope: Sendable, Hashable, CaseIterable {
  /// Remove only that one application token from `shield.applications`.
  case application
  /// Remove only that one web-domain token from `shield.webDomains`.
  case webDomain
  /// Clear the module's whole per-slot store (`shield.*` only; never the shared `ungoon.web` store, PF-13).
  case wholeModule

  /// The pure lifting rule the real adapter follows:
  ///
  /// - no usable target (nil, or bytes that no longer decode, e.g. an expired token, PF-07) → whole module;
  /// - a category target ("the block came from a whole category", iOS only tells us the category) → whole module;
  /// - an application or web-domain token that is **not** in the module's own selection (it was matched through a
  ///   category) → whole module;
  /// - a token in the selection while the module **also** shields categories → whole module, because the app or
  ///   site may also be covered by one of those categories and removing the token alone would leave it blocked
  ///   (narrowing with a category `except:` set is possible but not used yet, **UNVERIFIED**);
  /// - otherwise only that token.
  public static func decide(
    target: ShieldTargetKind?, targetInSelection: Bool, moduleHasCategories: Bool
  ) -> ShieldLiftScope {
    guard let target, targetInSelection, !moduleHasCategories else { return .wholeModule }
    switch target {
    case .application: return .application
    case .webDomain: return .webDomain
    case .category: return .wholeModule
    }
  }
}

/// G11: what the Monitor extension does when a `ungoon.reshield.<slot>` interval starts.
public enum ReshieldDecision: Sendable, Hashable {
  /// Re-apply the slot's per-slot store and clear `shield.session.<slot>`.
  case reapply
  /// A newer open of the same slot is still running (its own monitor replaced this one): leave it lifted.
  case skipNewerSession

  /// How early an interval may start without being taken for a newer session (DeviceActivity timing is not
  /// documented to the second, **UNVERIFIED**).
  public static let earlyToleranceSeconds: TimeInterval = 60

  /// No session (the app's self-check already ended it) → re-apply anyway: idempotent, the block must be back.
  /// A session that ends more than `earlyToleranceSeconds` after `now` → a newer open, skip.
  public static func decide(session: SessionRequest?, now: Date) -> ReshieldDecision {
    guard let session else { return .reapply }
    return session.isExpired(at: now.addingTimeInterval(earlyToleranceSeconds))
      ? .reapply : .skipNewerSession
  }
}
