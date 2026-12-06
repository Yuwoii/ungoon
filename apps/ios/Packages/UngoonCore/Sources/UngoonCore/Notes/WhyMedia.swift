import Foundation

// SO-3 / PR-2 / PR-4 (Improvement Round 1 Step 6): photos and short videos attached to the general why and to each
// module's why. Part of the private on-device journal: the bytes live only in the app's own protected folder
// (`Application Support/WhyMedia/`, Tech Architecture §6.1), never in the App Group, an extension, a payload, a log
// or the backend (D7). Nothing derived from them leaves the device either: no count, size or "has media" flag.

/// What a why-media item is.
public enum WhyMediaKind: String, Sendable, Hashable, Codable, CaseIterable {
  case photo, video
}

/// Which why an item belongs to: the general why (X4) or one module's why.
///
/// Stored as one plain string: `"general"` or the module slot's raw value (`"social"`, `"custom_1"` …), which never
/// collide.
public enum WhyMediaScope: Sendable, Hashable, Codable {
  case general
  case module(ModuleSlot)

  static let generalRaw = "general"

  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    let raw = try container.decode(String.self)
    if raw == Self.generalRaw {
      self = .general
    } else if let slot = ModuleSlot(rawValue: raw) {
      self = .module(slot)
    } else {
      throw DecodingError.dataCorruptedError(
        in: container, debugDescription: "Unknown why-media scope")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .general: try container.encode(Self.generalRaw)
    case .module(let slot): try container.encode(slot.rawValue)
    }
  }
}

/// A reference to one why-media item, as kept in the device snapshot.
///
/// Carries **no bytes, no file URL or path and no photo-library identifier**: the file is found by `id` in the app's
/// own media folder only, and the original in the user's Photos library is never linked (PR-2, Tech Architecture
/// §6.1).
public struct WhyMediaRef: Sendable, Hashable, Codable, Identifiable {
  public var id: UUID
  public var kind: WhyMediaKind
  public var scope: WhyMediaScope
  public var createdAt: Date
  /// Videos only: the clip length in seconds (≤ `WhyMediaRules.maxVideoSeconds`).
  public var durationSeconds: Double?
  /// Optional short caption for VoiceOver (≤ `WhyMediaRules.captionLimit` characters). Private: never sent.
  /// Clamped on every assignment (an assignment inside `didSet` does not re-run the observer).
  public var caption: String? {
    didSet { caption = WhyMediaRules.clampCaption(caption) }
  }

  public init(
    id: UUID = UUID(), kind: WhyMediaKind, scope: WhyMediaScope, createdAt: Date,
    durationSeconds: Double? = nil, caption: String? = nil
  ) {
    self.id = id
    self.kind = kind
    self.scope = scope
    self.createdAt = createdAt
    self.durationSeconds = kind == .video ? durationSeconds : nil
    self.caption = WhyMediaRules.clampCaption(caption)
  }

  private enum CodingKeys: String, CodingKey {
    case id, kind, scope, createdAt, durationSeconds, caption
  }

  /// A caption that is too long (hand-edited or written by another build) is clamped on read instead of making the
  /// whole snapshot unreadable.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      id: try container.decode(UUID.self, forKey: .id),
      kind: try container.decode(WhyMediaKind.self, forKey: .kind),
      scope: try container.decode(WhyMediaScope.self, forKey: .scope),
      createdAt: try container.decode(Date.self, forKey: .createdAt),
      durationSeconds: try container.decodeIfPresent(Double.self, forKey: .durationSeconds),
      caption: try container.decodeIfPresent(String.self, forKey: .caption))
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(kind, forKey: .kind)
    try container.encode(scope, forKey: .scope)
    try container.encode(createdAt, forKey: .createdAt)
    try container.encodeIfPresent(durationSeconds, forKey: .durationSeconds)
    try container.encodeIfPresent(caption, forKey: .caption)
  }
}

/// Why an item cannot be added (the importer maps these onto X4-ImportFailed).
public enum WhyMediaRejection: Error, Sendable, Hashable {
  /// "Videos can be up to 60 seconds".
  case tooLong
  /// The scope already holds its maximum number of items.
  case limitReached
  /// The duration could not be read (not a finite, positive number).
  case unsupported
}

/// The result of `WhyMediaRules.sweep`.
public struct WhyMediaSweep: Sendable, Hashable {
  /// The references to keep, in their original order.
  public var kept: [WhyMediaRef]
  /// References dropped because their file is gone (or a later duplicate of the same id).
  public var dropped: [WhyMediaRef]
  /// Stored files that no reference points to: the caller deletes them.
  public var orphanFileIDs: Set<UUID>

  public var changedReferences: Bool { !dropped.isEmpty }
}

/// The why-media limits (decided 2026-12-05, Round 1 Step 6; PRD SO-3).
public enum WhyMediaRules {
  /// Items attached to the general why.
  public static let generalLimit = 6
  /// Items attached to one module's why.
  public static let moduleLimit = 3
  /// Longest accepted video, in seconds. Longer clips are refused (no trimming screen).
  public static let maxVideoSeconds: Double = 60
  /// A clip whose length rounds to `maxVideoSeconds` still counts as "60 seconds": a 1-minute recording often
  /// measures a few hundredths over. Anything from 60.5 s on is refused.
  public static let videoRoundingTolerance: Double = 0.5
  /// Longest caption, in characters (grapheme clusters, what the user sees).
  public static let captionLimit = 120
  /// Stills are downscaled to at most this many pixels on the long side.
  public static let maxStillPixels = 2048
  /// Videos are exported at most this many pixels on the long side.
  public static let maxVideoPixels = 1280

  public static func limit(for scope: WhyMediaScope) -> Int {
    switch scope {
    case .general: generalLimit
    case .module: moduleLimit
    }
  }

  /// How many more items fit into `scope` (0 when full; never negative).
  public static func remaining(scope: WhyMediaScope, existing: [WhyMediaRef]) -> Int {
    max(0, limit(for: scope) - existing.filter { $0.scope == scope }.count)
  }

  public static func canAdd(scope: WhyMediaScope, existing: [WhyMediaRef]) -> Bool {
    remaining(scope: scope, existing: existing) > 0
  }

  /// nil = the clip may be added.
  public static func validateVideo(duration: Double) -> WhyMediaRejection? {
    guard duration.isFinite, duration > 0 else { return .unsupported }
    return duration < maxVideoSeconds + videoRoundingTolerance ? nil : .tooLong
  }

  /// Trimmed and cut to `captionLimit` characters; nil when nothing is left.
  public static func clampCaption(_ caption: String?) -> String? {
    guard let caption else { return nil }
    let trimmed = caption.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    guard trimmed.count > captionLimit else { return trimmed }
    let cut = String(trimmed.prefix(captionLimit)).trimmingCharacters(in: .whitespacesAndNewlines)
    return cut.isEmpty ? nil : cut
  }

  /// Launch sweep (Tech Architecture §6.1): drops references whose file is gone and reports files no reference
  /// points to. `fileIDs` = the ids that have a stored original. Run it **only** after the snapshot loaded
  /// (`.loaded`), never while it is unreadable or damaged: an empty reference list would mark every file an orphan.
  public static func sweep(refs: [WhyMediaRef], fileIDs: Set<UUID>) -> WhyMediaSweep {
    var seen = Set<UUID>()
    var kept: [WhyMediaRef] = []
    var dropped: [WhyMediaRef] = []
    for ref in refs {
      if fileIDs.contains(ref.id), seen.insert(ref.id).inserted {
        kept.append(ref)
      } else {
        dropped.append(ref)
      }
    }
    return WhyMediaSweep(kept: kept, dropped: dropped, orphanFileIDs: fileIDs.subtracting(seen))
  }
}
