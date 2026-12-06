import Foundation

/// G2: one "Get help" press the ShieldAction extension queued in the App Group (`shield.handoffs`, **v2**,
/// 2026-12-05). The app routes by `id`, never by slot, so the same module twice presents twice.
///
/// Device-only. `target` is the opaque token bytes (App Group only): it never enters the snapshot or any `Outbound*`
/// payload (brief D7, PR-1).
///
/// Legacy (v1) records `{slot, kind, at}` still decode: a missing `id` gets a new one, every old kind
/// (`nudgePause`, `commitReason`, `help`) decodes to `.getHelp`, and an unknown slot decodes as no slot
/// (→ X1-Shield-Generic, PF-09).
public struct ShieldHandoffRecord: Sendable, Codable, Hashable, Identifiable {
  /// One kind since Step 1: the block screen's only hand-off is "Get help".
  public enum Kind: String, Sendable, Codable, Hashable, CaseIterable {
    case getHelp

    /// Every stored value decodes to `.getHelp` (v1 wrote `nudgePause`, `commitReason`, `help`).
    public init(from decoder: any Decoder) throws {
      _ = try decoder.singleValueContainer().decode(String.self)
      self = .getHelp
    }
  }

  public var id: UUID
  /// nil = the token matched no module (PF-09).
  public var slot: ModuleSlot?
  public var kind: Kind
  public var target: Data?
  public var at: Date

  public init(
    id: UUID = UUID(), slot: ModuleSlot?, kind: Kind = .getHelp, target: Data? = nil, at: Date
  ) {
    self.id = id
    self.slot = slot
    self.kind = kind
    self.target = target
    self.at = at
  }

  private enum CodingKeys: String, CodingKey { case id, slot, kind, target, at }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
    slot = (try? container.decodeIfPresent(ModuleSlot.self, forKey: .slot)) ?? nil
    kind = try container.decodeIfPresent(Kind.self, forKey: .kind) ?? .getHelp
    target = try container.decodeIfPresent(Data.self, forKey: .target)
    at = try container.decode(Date.self, forKey: .at)
  }

  /// The queue keeps the newest 20 records.
  public static let maxQueued = 20

  /// Decodes the stored queue (v1 or v2). Unreadable data → empty queue.
  public static func decodeQueue(_ data: Data) -> [ShieldHandoffRecord] {
    (try? JSONDecoder().decode([ShieldHandoffRecord].self, from: data)) ?? []
  }

  /// Encodes the newest `maxQueued` records.
  public static func encodeQueue(_ records: [ShieldHandoffRecord]) -> Data? {
    try? JSONEncoder().encode(Array(records.suffix(maxQueued)))
  }
}
