import Foundation
import Observation
import UngoonCore

/// X4 My why (SO-3, PR-2): the general note plus one note per module, 1,000 characters each, never uploaded; each
/// with optional photos and videos (Round 1 Step 6), stored only on this phone.
@Observable
final class WhyStore {
  enum Target: Hashable {
    case general
    case module(ModuleSlot)

    var scope: WhyMediaScope {
      switch self {
      case .general: .general
      case .module(let slot): .module(slot)
      }
    }
  }

  enum Variant: String {
    /// No text **and** no media.
    case empty = "X4-Empty"
    /// Text, no media.
    case view = "X4-View"
    case edit = "X4-Edit"
    /// At least one photo or video.
    case media = "X4-Media"
    case importing = "X4-Importing"
    case importFailed = "X4-ImportFailed"
    case viewer = "X4-Viewer"
  }

  let app: AppModel
  /// The app's one importer (`AppModel.whyMediaImporter`) unless a test passes its own.
  let importer: WhyMediaImportStore
  /// The viewer's audio session (`AppEnvironment.audio`).
  let audio: any WhyMediaAudioSession
  /// False for every X4 inside Get help (X1's own viewer and the X4 pushed from block 2 or X2's "Look at my why"):
  /// a video there waits for ▶ (SO-3 "never autoplay in the urge guide").
  let autoplaysVideos: Bool
  var editing: Target?
  var draft = ""
  /// X4-Viewer, full screen.
  var viewer: WhyMediaViewerState?
  /// The viewer starts muted; one tap turns sound on. Every page starts muted again.
  var isSoundOn = false
  /// The item whose caption is being edited (Caption sheet).
  var captionItem: WhyMediaRef?
  var captionDraft = ""

  init(
    app: AppModel, editing: Target? = nil, importer: WhyMediaImportStore? = nil,
    autoplaysVideos: Bool = true
  ) {
    self.app = app
    self.importer = importer ?? app.whyMediaImporter
    self.audio = app.env.audio
    self.autoplaysVideos = autoplaysVideos
    if let editing { begin(editing) }
  }

  var hasText: Bool { !app.whyNote.isEmpty || !app.moduleWhy.isEmpty }
  var hasMedia: Bool { !app.whyMedia.isEmpty }

  var variant: Variant {
    if editing != nil { return .edit }
    if viewer != nil { return .viewer }
    switch importer.phase {
    case .failed: return .importFailed
    case .importing: return .importing
    case .idle: break
    }
    if !hasText && !hasMedia { return .empty }
    return hasMedia ? .media : .view
  }

  /// Per-module notes in slot order, named on this phone only (MO-4).
  var moduleNotes: [ModuleNote] {
    app.moduleWhy.keys.sorted().compactMap { slot in
      guard let text = app.moduleWhy[slot] else { return nil }
      return ModuleNote(slot: slot, name: name(of: slot), text: text)
    }
  }

  struct ModuleNote: Identifiable, Hashable {
    let slot: ModuleSlot
    let name: String
    let text: String
    var id: ModuleSlot { slot }
  }

  /// One module section in X4: modules with a note or with media, in slot order.
  struct ModuleSection: Identifiable, Hashable {
    let slot: ModuleSlot
    let name: String
    /// nil = media but no note yet.
    let text: String?
    var id: ModuleSlot { slot }
  }

  var moduleSections: [ModuleSection] {
    var slots = Set(app.moduleWhy.keys)
    for ref in app.whyMedia {
      if case .module(let slot) = ref.scope { slots.insert(slot) }
    }
    return slots.sorted().map { slot in
      ModuleSection(slot: slot, name: name(of: slot), text: app.moduleWhy[slot])
    }
  }

  /// Modules that could get a note but have neither a note nor media yet.
  var modulesWithoutNote: [Module] {
    app.moduleList.filter { module in
      app.moduleWhy[module.id] == nil && app.media(for: .module(module.id)).isEmpty
    }
  }

  private func name(of slot: ModuleSlot) -> String {
    app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
  }

  var count: Int { draft.count }
  var isTooLong: Bool { draft.count > AppModel.whyLimit }

  var editTitle: String {
    switch editing {
    case .module(let slot):
      return String(localized: "Why: \(name(of: slot))")
    default:
      return String(localized: "Your why")
    }
  }

  func begin(_ target: Target) {
    editing = target
    switch target {
    case .general: draft = app.whyNote
    case .module(let slot): draft = app.moduleWhy[slot] ?? ""
    }
  }

  func cancel() {
    editing = nil
    draft = ""
  }

  func save() {
    guard let target = editing, !isTooLong else { return }
    switch target {
    case .general: app.setWhy(draft)
    case .module(let slot): app.setModuleWhy(draft, for: slot)
    }
    cancel()
  }

  // MARK: Media strip (X4-Media)

  func media(for target: Target) -> [WhyMediaRef] { app.media(for: target.scope) }

  /// The "Add photo or video" tile: shown while under the limit, not during an import, and only for a module that
  /// still exists.
  func canAddMedia(to target: Target) -> Bool {
    if case .module(let slot) = target, app.modules[slot] == nil { return false }
    return !importer.isImporting && importer.remaining(for: target.scope) > 0
  }

  /// The picker's `maxSelectionCount`.
  func pickerLimit(for target: Target) -> Int { max(1, importer.remaining(for: target.scope)) }

  /// "3 of 6" under the strip; nil without media.
  func mediaCountText(for target: Target) -> String? {
    let count = media(for: target).count
    guard count > 0 else { return nil }
    let limit = WhyMediaRules.limit(for: target.scope)
    return String(localized: "\(count) of \(limit)")
  }

  /// True while this target's strip shows the "Preparing" tile and the progress bar.
  func isImporting(into target: Target) -> Bool { importer.progress?.scope == target.scope }

  /// True when this target's strip shows the X4-ImportFailed message.
  func failureMessage(for target: Target) -> String? {
    guard case .failed(let error, let scope) = importer.phase, scope == target.scope else {
      return nil
    }
    return error.message
  }

  /// "Preparing video" / "Preparing photo".
  var importingTitle: String {
    importer.progress?.currentIsVideo == true
      ? String(localized: "Preparing video") : String(localized: "Preparing photo")
  }

  /// The X4-Importing bar, 0 … 1 (VoiceOver reads it as a percentage).
  var importingFraction: Double { importer.progress?.fraction ?? 0 }

  func importPicked(_ items: [any WhyMediaSource], into target: Target) async {
    await importer.importItems(items, into: target.scope)
  }

  /// X4 "Delete" (no confirmation; the item's files go with it).
  func delete(_ ref: WhyMediaRef) {
    app.removeWhyMedia(ref.id)
    guard var state = viewer else { return }
    state.items.removeAll { $0.id == ref.id }
    if state.items.isEmpty {
      closeViewer()
    } else {
      state.index = min(state.index, state.items.count - 1)
      viewer = state
    }
  }

  // MARK: Caption

  func beginCaption(_ ref: WhyMediaRef) {
    captionItem = ref
    captionDraft = ref.caption ?? ""
  }

  var captionCount: Int { captionDraft.trimmingCharacters(in: .whitespacesAndNewlines).count }
  var isCaptionTooLong: Bool { captionCount > WhyMediaRules.captionLimit }

  func cancelCaption() {
    captionItem = nil
    captionDraft = ""
  }

  func saveCaption() {
    guard let item = captionItem, !isCaptionTooLong else { return }
    app.setWhyMediaCaption(item.id, captionDraft)
    cancelCaption()
  }

  // MARK: Viewer (X4-Viewer)

  /// `autoplay` false (anywhere inside Get help, `autoplaysVideos`): a video waits for ▶ instead of starting muted by
  /// itself. Opening never interrupts other audio (muted, mixing).
  func openViewer(_ ref: WhyMediaRef, autoplay: Bool? = nil) {
    let items = app.media(for: ref.scope)
    guard let index = items.firstIndex(where: { $0.id == ref.id }) else { return }
    isSoundOn = false
    audio.useMuted()
    viewer = WhyMediaViewerState(
      items: items, index: index, autoplay: (autoplay ?? true) && autoplaysVideos)
  }

  /// Close (and the cover's dismissal, so it runs twice): muted again and the session handed back, so music paused by
  /// "Sound on" can resume.
  func closeViewer() {
    viewer = nil
    isSoundOn = false
    audio.end()
  }

  func showPage(_ index: Int) {
    guard var state = viewer, state.items.indices.contains(index), state.index != index else {
      return
    }
    state.index = index
    viewer = state
    setSound(on: false)
  }

  func toggleSound() { setSound(on: !isSoundOn) }

  /// The top-bar toggle, and the player's own mute control written back (the two never disagree).
  func setSound(on: Bool) {
    guard on != isSoundOn else { return }
    isSoundOn = on
    if on { audio.useSound() } else { audio.useMuted() }
  }

  /// "2 of 4" in the viewer's top bar.
  var viewerPositionText: String? {
    guard let viewer else { return nil }
    return String(localized: "\(viewer.index + 1) of \(viewer.items.count)")
  }

  /// The sound toggle's stable VoiceOver / Voice Control name; its state is `soundToggleValue` (no gesture hints in
  /// the label: Voice Control shows it as the name, and Switch Control or keyboard users don't double-tap).
  var soundToggleLabel: String { String(localized: "Sound") }

  /// "On" / "Off".
  var soundToggleValue: String {
    isSoundOn ? String(localized: "On") : String(localized: "Off")
  }

  // MARK: Files (read on this phone only)

  func thumbnailData(_ ref: WhyMediaRef) -> Data? { app.env.media.thumbnailData(for: ref.id) }

  func originalURL(_ ref: WhyMediaRef) -> URL? { app.env.media.originalURL(for: ref.id) }

  /// The full photo, or its thumbnail when the original cannot be read (in-memory store, phone locked meanwhile).
  func photoData(_ ref: WhyMediaRef) -> Data? {
    if let url = originalURL(ref), let data = try? Data(contentsOf: url) { return data }
    return thumbnailData(ref)
  }

  // MARK: VoiceOver

  /// The thumbnail's visible "…" menu: "More for photo 2 of 4" / "More for video 2 of 4".
  func moreLabel(for ref: WhyMediaRef, in items: [WhyMediaRef]) -> String {
    let position = (items.firstIndex { $0.id == ref.id } ?? 0) + 1
    return Self.moreLabel(for: ref, position: position, total: items.count)
  }

  nonisolated static func moreLabel(for ref: WhyMediaRef, position: Int, total: Int) -> String {
    switch ref.kind {
    case .photo: String(localized: "More for photo \(position) of \(total)")
    case .video: String(localized: "More for video \(position) of \(total)")
    }
  }

  /// "Photo 2 of 4, {caption}" / "Video 3 of 4, 24 seconds, {caption}" (wireframes X4, §10). The length is left out
  /// when it is unknown or rounds to 0 s; "1 second" is singular (String Catalog plural).
  func accessibilityLabel(for ref: WhyMediaRef, in items: [WhyMediaRef]) -> String {
    let position = (items.firstIndex { $0.id == ref.id } ?? 0) + 1
    return Self.accessibilityLabel(for: ref, position: position, total: items.count)
  }

  nonisolated static func accessibilityLabel(for ref: WhyMediaRef, position: Int, total: Int)
    -> String
  {
    var label: String
    switch ref.kind {
    case .photo:
      label = String(localized: "Photo \(position) of \(total)")
    case .video:
      let seconds = ref.durationSeconds.map { Int($0.rounded()) } ?? 0
      label =
        seconds > 0
        ? String(localized: "Video \(position) of \(total), \(seconds) seconds")
        : String(localized: "Video \(position) of \(total)")
    }
    if let caption = ref.caption { label += ", " + caption }
    return label
  }

  /// "0:24" on a video thumbnail.
  nonisolated static func durationText(_ seconds: Double?) -> String {
    let total = max(0, Int((seconds ?? 0).rounded()))
    let rest = total % 60
    return "\(total / 60):" + (rest < 10 ? "0\(rest)" : "\(rest)")
  }
}

/// X4-Viewer's audio session. The viewer starts muted and must not stop the user's music or podcast; "Sound on" must
/// play even with the Ring/Silent switch on silent. `SystemWhyMediaAudioSession` (AVAudioSession, Mac only) on the
/// phone, `FakeWhyMediaAudioSession` elsewhere.
protocol WhyMediaAudioSession {
  /// Muted (viewer opened, sound off again): `.ambient` + mix with others, so nothing else stops.
  func useMuted()
  /// "Sound on": `.playback` / `.moviePlayback`, active (plays on silent; other audio pauses).
  func useSound()
  /// Viewer closed: back to `.ambient` and deactivated with "notify others", so paused audio can resume.
  func end()
}

/// Tests and previews: records what the viewer asked for.
final class FakeWhyMediaAudioSession: WhyMediaAudioSession {
  enum Event: Equatable { case muted, sound, end }
  private(set) var events: [Event] = []

  func useMuted() { events.append(.muted) }
  func useSound() { events.append(.sound) }
  func end() { events.append(.end) }
}

/// X4-Viewer: the items of one why and the page shown.
struct WhyMediaViewerState: Identifiable, Equatable {
  let id = UUID()
  var items: [WhyMediaRef]
  var index: Int
  /// X4: videos start muted by themselves. Anywhere inside Get help: false, a video waits for ▶ (SO-3).
  var autoplay = true

  var current: WhyMediaRef? { items.indices.contains(index) ? items[index] : nil }
}
