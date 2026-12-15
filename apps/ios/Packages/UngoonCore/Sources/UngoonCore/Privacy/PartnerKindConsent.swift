import Foundation

/// PA-8: `profiles.partner_view`, what the server lets my partner read. Only `perModule` carries module kinds.
public enum PartnerView: String, Sendable, Codable, Hashable {
  case perModule = "per_module"
  case overall
}

/// PA-8 (legal point L2): my answer to "may my partner see which kinds of module I use", kept on this phone only.
///
/// Fails closed. `view(for:)` is `perModule` only while I said yes **and** every kind that could be on the server is
/// one I said yes to. No answer, no record (new phone, reinstall), a field this build cannot read, or a new kind
/// all give `overall`.
public struct PartnerKindConsent: Sendable, Equatable, Codable {
  public enum Answer: String, Sendable, Codable, Hashable { case yes, no }

  /// nil = never asked about this partner, or asked and not answered.
  public private(set) var answer: Answer?
  /// The kinds the yes covers (the three Custom modules are one kind).
  public private(set) var agreedKinds: Set<ModuleKind> = []
  /// Kinds sent to the server although I had not agreed to them (hidden there by `overall`). Remembered, so deleting
  /// such a module does not open the per-module view over its old requests and alerts.
  public private(set) var unagreedSentKinds: Set<ModuleKind> = []
  /// The view this phone last stored on the server; nil while a write is under way, after a failed one and before
  /// the first.
  public private(set) var storedView: PartnerView?
  /// When the pairing the answer belongs to began; nil before pairing (asked while inviting).
  public private(set) var pairedSince: Date?
  /// People paired before the consent step existed are asked once; a swiped-away sheet does not come back by itself.
  public private(set) var wasAskedWhilePaired = false

  public init() {}

  /// Server timestamps may lose their fraction on the way; a new pairing is never this close to the last one.
  static let samePairingTolerance: TimeInterval = 1

  // MARK: Rules

  /// What the server must hold while the modules on this phone have these kinds (rule 1).
  public func view(for deviceKinds: Set<ModuleKind>) -> PartnerView {
    covers(deviceKinds) ? .perModule : .overall
  }

  /// Every kind that is or may be on the server is one I said yes to.
  public func covers(_ kinds: Set<ModuleKind>) -> Bool {
    answer == .yes && kinds.union(unagreedSentKinds).isSubset(of: agreedKinds)
  }

  /// P10-NewKind: the kinds my yes does not cover yet (rule 4). Empty without a yes: then nothing is shown anyway.
  public func newKinds(for deviceKinds: Set<ModuleKind>) -> Set<ModuleKind> {
    guard answer == .yes else { return [] }
    return deviceKinds.union(unagreedSentKinds).subtracting(agreedKinds)
  }

  /// Kinds without a module on this phone whose requests and alerts may still be on the server: P10-Ask names them,
  /// because a yes shows them too.
  public func earlierKinds(besides deviceKinds: Set<ModuleKind>) -> Set<ModuleKind> {
    unagreedSentKinds.union(agreedKinds).subtracting(deviceKinds)
  }

  /// P10-Ask after the update (rule 2): paired, never answered, never asked.
  public var asksExistingPair: Bool {
    pairedSince != nil && answer == nil && !wasAskedWhilePaired
  }

  // MARK: Answers

  /// "Show module kinds" for exactly the kinds listed on the sheet (rule 3). A kind that was sent before and is not
  /// on the sheet stays uncovered, so the view stays `overall` until it was named and agreed to as well.
  public mutating func agree(to listed: Set<ModuleKind>) {
    answer = .yes
    unagreedSentKinds = unagreedSentKinds.union(agreedKinds).subtracting(listed)
    agreedKinds = listed
  }

  /// P10-NewKind "Show": adds the kinds on the sheet to the yes.
  public mutating func agreeAlso(to listed: Set<ModuleKind>) {
    guard answer == .yes else { return }
    agreedKinds.formUnion(listed)
    unagreedSentKinds.subtract(listed)
  }

  /// "Don't show kinds", "Stop showing kinds", or the T7 switch off: no kind at all.
  public mutating func refuse() {
    answer = .no
    unagreedSentKinds.formUnion(agreedKinds)
    agreedKinds = []
  }

  public mutating func markAskedWhilePaired() { wasAskedWhilePaired = true }

  /// The app itself took the question away (Get help came first): it may come back.
  public mutating func askAgainWhilePaired() { wasAskedWhilePaired = false }

  // MARK: Server

  /// Call (and save) before a kind is sent.
  public mutating func willSend(_ kinds: Set<ModuleKind>) {
    unagreedSentKinds.formUnion(kinds.subtracting(agreedKinds))
  }

  /// The server already has these kinds from this pairing (sent by an older build, before a reinstall, or by my other
  /// phone).
  public mutating func noteOnServer(_ kinds: Set<ModuleKind>) { willSend(kinds) }

  /// Call (and save) before the view is written: until the answer is in, nothing is known.
  public mutating func willStoreView() { storedView = nil }

  public mutating func didStore(_ view: PartnerView) { storedView = view }

  // MARK: Pairing (rule 5: one answer per partner)

  /// Binds the answer to the pairing that began at `since`. An answer that belongs to an earlier pairing is dropped.
  public mutating func bind(to since: Date) {
    if let bound = pairedSince {
      guard abs(bound.timeIntervalSince(since)) > Self.samePairingTolerance else { return }
      self = PartnerKindConsent()
    }
    pairedSince = since
  }

  /// No partner any more: an answer bound to a pairing ends with it. One given while inviting waits for the pairing.
  public mutating func pairingIsGone() {
    if pairedSince != nil { self = PartnerKindConsent() }
  }

  // MARK: Coding

  private enum CodingKeys: String, CodingKey {
    case answer, agreedKinds, unagreedSentKinds, storedView, pairedSince, wasAskedWhilePaired
  }

  /// A record this build cannot read completely counts as "no record" (and never makes the app's state unreadable).
  public init(from decoder: any Decoder) throws {
    self.init()
    guard let container = try? decoder.container(keyedBy: CodingKeys.self) else { return }
    do {
      var read = PartnerKindConsent()
      read.answer = try container.decodeIfPresent(Answer.self, forKey: .answer)
      read.agreedKinds = try container.decode(Set<ModuleKind>.self, forKey: .agreedKinds)
      read.unagreedSentKinds = try container.decode(Set<ModuleKind>.self, forKey: .unagreedSentKinds)
      read.storedView = try container.decodeIfPresent(PartnerView.self, forKey: .storedView)
      read.pairedSince = try container.decodeIfPresent(Date.self, forKey: .pairedSince)
      read.wasAskedWhilePaired = try container.decode(Bool.self, forKey: .wasAskedWhilePaired)
      self = read
    } catch {
      return
    }
  }
}
