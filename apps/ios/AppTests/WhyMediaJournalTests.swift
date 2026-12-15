import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 6 slice B: AppModel's why-media API (SO-3), the module delete (MO-5), the one private-journal erase
/// (PR-4: T7 "Erase notes and photos on this phone" and "Delete account") and the launch sweep (Tech Architecture
/// §6.1: only after a `.loaded` state).
@MainActor
@Suite("Why media and the private journal (SO-3, MO-5, PR-4)")
struct WhyMediaJournalTests {
  static let whyText = "PRIVATE-WHY for my kids"
  static let moduleWhyText = "PRIVATE-MODULE-WHY no more losing"
  static let reasonText = "PRIVATE-REASON quick round before dinner"
  static let captionText = "PRIVATE-CAPTION beach with Mia"

  static func item(_ kind: WhyMediaKind = .photo) -> InMemoryWhyMediaStore.Item {
    InMemoryWhyMediaStore.Item(kind: kind, original: Data([1, 2, 3]), thumbnail: Data([4, 5]))
  }

  /// Stores a file for `ref` (as the importer would) and adds the reference.
  static func add(_ ref: WhyMediaRef, to harness: Harness) throws {
    try harness.media.write(
      id: ref.id, kind: ref.kind, original: .data(Data([1, 2, 3])), thumbnail: Data([4, 5]))
    try harness.model.addWhyMedia(ref: ref)
  }

  /// Onboarded, approved, the four standard modules, and a full private journal: why text, a module why, three why
  /// media items with files (general photo with a caption, Gaming photo, Gaming video), a Commit reason, two urge
  /// answers and an unanswered X3-Ask time.
  static func journal(paired: Bool) async throws -> (Harness, [WhyMediaRef]) {
    let base = Harness()
    let now = base.clock.now
    let refs = [
      WhyMediaRef(kind: .photo, scope: .general, createdAt: now, caption: captionText),
      WhyMediaRef(kind: .photo, scope: .module(.gaming), createdAt: now),
      WhyMediaRef(kind: .video, scope: .module(.gaming), createdAt: now, durationSeconds: 24),
    ]
    var snapshot = DeviceSnapshot()
    snapshot.onboardingComplete = true
    snapshot.everApproved = true
    snapshot.modules = PreviewData.standardModules(now: now, calendar: base.clock.calendar)
    snapshot.whyNote = whyText
    snapshot.moduleWhy = [.gambling: moduleWhyText]
    snapshot.whyMedia = refs
    snapshot.commitReasons = [CommitReasonRecord(slot: .gaming, text: reasonText, at: now)]
    snapshot.urgeRecords = [
      UrgeRecord(endedAt: now - 3600, outcome: .gotThrough, feeling: .weaker),
      UrgeRecord(endedAt: now - 7200, outcome: .notThisTime, feeling: .stronger),
    ]
    snapshot.urgeOutcomePendingSince = now - 60
    let media = InMemoryWhyMediaStore(
      items: Dictionary(uniqueKeysWithValues: refs.map { ($0.id, item($0.kind)) }))
    let harness = Harness(snapshot: snapshot, media: media)
    if paired {
      harness.partner.account = PreviewData.alex
      harness.partner.partnerState = .paired(PreviewData.sam)
    }
    await harness.model.refresh()
    return (harness, refs)
  }

  static func snapshotText(_ model: AppModel) throws -> String {
    String(decoding: try JSONEncoder().encode(model.snapshot), as: UTF8.self)
  }

  /// The saved snapshot holds no part of the private journal.
  static func expectJournalGone(_ model: AppModel, refs: [WhyMediaRef]) throws {
    let snapshot = model.snapshot
    #expect(snapshot.whyNote.isEmpty)
    #expect(snapshot.moduleWhy.isEmpty)
    #expect(snapshot.whyMedia == nil)
    #expect(snapshot.commitReasons == nil)
    #expect(snapshot.urgeRecords.isEmpty)
    #expect(snapshot.urgeOutcomePendingSince == nil)
    let text = try snapshotText(model)
    for secret in [whyText, moduleWhyText, reasonText, captionText] {
      #expect(!text.contains(secret))
    }
    for ref in refs { #expect(!text.contains(ref.id.uuidString)) }
  }

  // MARK: Limits and captions

  @Test(
    "Scope limits: 6 for the general why, 3 per module, typed .limitReached, refused files removed")
  func scopeLimits() throws {
    let harness = Harness()
    let now = harness.clock.now
    for _ in 0..<WhyMediaRules.generalLimit {
      try Self.add(WhyMediaRef(kind: .photo, scope: .general, createdAt: now), to: harness)
    }
    for _ in 0..<WhyMediaRules.moduleLimit {
      try Self.add(WhyMediaRef(kind: .photo, scope: .module(.gaming), createdAt: now), to: harness)
    }
    #expect(harness.model.media(for: .general).count == 6)
    #expect(harness.model.media(for: .module(.gaming)).count == 3)

    let seventh = WhyMediaRef(kind: .photo, scope: .general, createdAt: now)
    try harness.media.write(
      id: seventh.id, kind: .photo, original: .data(Data([9])), thumbnail: Data([9]))
    #expect(throws: WhyMediaRejection.limitReached) {
      try harness.model.addWhyMedia(ref: seventh)
    }
    #expect(harness.media.items[seventh.id] == nil, "a refused item leaves no file behind")
    let fourth = WhyMediaRef(
      kind: .video, scope: .module(.gaming), createdAt: now, durationSeconds: 5)
    #expect(throws: WhyMediaRejection.limitReached) {
      try harness.model.addWhyMedia(ref: fourth)
    }
    // Another module still has room.
    try Self.add(WhyMediaRef(kind: .photo, scope: .module(.social), createdAt: now), to: harness)
    #expect(harness.model.whyMedia.count == 10)
    #expect(harness.model.snapshot.whyMedia?.count == 10)
  }

  @Test("Adding the same id twice keeps one reference")
  func duplicateAdd() throws {
    let harness = Harness()
    let ref = WhyMediaRef(kind: .photo, scope: .general, createdAt: harness.clock.now)
    try Self.add(ref, to: harness)
    try harness.model.addWhyMedia(ref: ref)
    #expect(harness.model.whyMedia == [ref])
    #expect(harness.media.items[ref.id] != nil)
  }

  @Test("Captions are clamped to 120 characters; an empty caption removes it")
  func captionClamp() throws {
    let harness = Harness()
    let ref = WhyMediaRef(kind: .photo, scope: .general, createdAt: harness.clock.now)
    try Self.add(ref, to: harness)
    harness.model.setWhyMediaCaption(ref.id, String(repeating: "a", count: 300))
    #expect(harness.model.whyMedia.first?.caption?.count == WhyMediaRules.captionLimit)
    #expect(harness.model.snapshot.whyMedia?.first?.caption?.count == 120)
    harness.model.setWhyMediaCaption(ref.id, "  ")
    #expect(harness.model.whyMedia.first?.caption == nil)
    // An unknown id changes nothing.
    harness.model.setWhyMediaCaption(UUID(), "x")
    #expect(harness.model.whyMedia.count == 1)
  }

  @Test("Remove deletes the reference and both files")
  func remove() throws {
    let harness = Harness()
    let keep = WhyMediaRef(kind: .photo, scope: .general, createdAt: harness.clock.now)
    let gone = WhyMediaRef(kind: .photo, scope: .general, createdAt: harness.clock.now)
    try Self.add(keep, to: harness)
    try Self.add(gone, to: harness)
    harness.model.removeWhyMedia(gone.id)
    #expect(harness.model.whyMedia == [keep])
    #expect(harness.media.storedIDs() == [keep.id])
    #expect(harness.model.snapshot.whyMedia == [keep])
    harness.model.removeWhyMedia(keep.id)
    #expect(harness.model.snapshot.whyMedia == nil, "no media is stored as nil")
  }

  @Test("X1 Remember why: the module's own media first, else the general why's")
  func rememberPrefersModule() throws {
    let harness = Harness()
    let now = harness.clock.now
    let general = WhyMediaRef(kind: .photo, scope: .general, createdAt: now)
    let gaming = WhyMediaRef(kind: .photo, scope: .module(.gaming), createdAt: now)
    try Self.add(general, to: harness)
    try Self.add(gaming, to: harness)
    #expect(harness.model.rememberWhyMedia(preferring: .gaming) == [gaming])
    #expect(harness.model.rememberWhyMedia(preferring: .gambling) == [general])
    #expect(harness.model.rememberWhyMedia(preferring: nil) == [general])
  }

  // MARK: Module delete (MO-5)

  @Test("Deleting a module removes its media references and files, nothing else")
  func deletingAModuleRemovesItsMedia() async throws {
    let (harness, refs) = try await Self.journal(paired: false)
    await harness.model.deleteModule(.gaming)
    #expect(harness.model.whyMedia == [refs[0]])
    #expect(harness.media.storedIDs() == [refs[0].id])
    #expect(harness.model.snapshot.whyMedia == [refs[0]])
    #expect(harness.model.whyNote == Self.whyText)
  }

  // MARK: The one erase (PR-4)

  @Test(
    "erasePrivateJournal leaves no why text, module whys, media, Commit reasons or urge answers")
  func eraseLeavesNothing() async throws {
    let (harness, refs) = try await Self.journal(paired: false)
    #expect(harness.model.whyMedia.count == 3)
    #expect(try Self.snapshotText(harness.model).contains(Self.captionText))
    let modules = harness.model.modules
    let streaks = harness.model.snapshot.streakDays

    // A failure banner from before the erase (here: the general why was full) must not sit on the empty X4.
    harness.model.whyMediaImporter.debugSetPhase(.failed(.limitReached(limit: 6), scope: .general))
    #expect(WhyStore(app: harness.model).variant != .empty)

    #expect(harness.model.erasePrivateJournal())

    try Self.expectJournalGone(harness.model, refs: refs)
    #expect(harness.media.storedIDs().isEmpty)
    #expect(harness.media.items.isEmpty)
    #expect(harness.model.whyMediaImporter.phase == .idle)
    #expect(WhyStore(app: harness.model).variant == .empty)
    // Modules, levels and streaks stay.
    #expect(harness.model.modules == modules)
    #expect(harness.model.snapshot.streakDays == streaks)
    // A relaunch from the saved state finds nothing either.
    let relaunched = Harness(snapshot: harness.model.snapshot)
    try Self.expectJournalGone(relaunched.model, refs: refs)
  }

  @Test("Erase writes the erased state to storage")
  func eraseIsPersisted() async throws {
    let storage = InMemoryLocalStateStorage()
    let media = InMemoryWhyMediaStore()
    var env = AppEnvironment.fake(media: media)
    env.storage = storage
    let model = AppModel(environment: env)
    model.setWhy(Self.whyText)
    let ref = WhyMediaRef(kind: .photo, scope: .general, createdAt: env.clock.now)
    try media.write(id: ref.id, kind: .photo, original: .data(Data([1])), thumbnail: Data([2]))
    try model.addWhyMedia(ref: ref)
    #expect(storage.snapshot?.whyMedia == [ref])
    model.erasePrivateJournal()
    #expect(storage.snapshot?.whyNote == "")
    #expect(storage.snapshot?.whyMedia == nil)
    #expect(media.storedIDs().isEmpty)
  }

  @Test("Erase takes my weekly squad answer too; that the week is answered stays")
  func eraseTakesTheSquadAnswer() async throws {
    let harness = Harness()
    harness.partner.account = PreviewData.alex
    await harness.model.refresh()
    let squad = SquadStore(app: harness.model)
    #expect(await squad.create())
    #expect(await squad.checkIn(.rough))
    let week = try #require(harness.model.squadLocal.answer?.week)
    #expect(try Self.snapshotText(harness.model).contains("rough"))
    #expect(harness.model.erasePrivateJournal())
    #expect(harness.model.squadLocal.answer == nil)
    #expect(harness.model.squadLocal.answeredWeeks == [week])
    #expect(try !Self.snapshotText(harness.model).contains("rough"))
  }

  @Test("The erase confirmation names everything that goes, in EN and DE")
  func eraseNamesWhatGoes() throws {
    let project = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
      .deletingLastPathComponent().deletingLastPathComponent()
    let catalog = try Data(contentsOf: project.appending(path: "App/Resources/Localizable.xcstrings"))
    let root = try #require(JSONSerialization.jsonObject(with: catalog) as? [String: Any])
    let strings = try #require(root["strings"] as? [String: Any])
    let key =
      "This erases from this phone: your why notes, why photos and videos, Commit reasons, urge answers and your weekly squad answer."
    let entry = try #require(strings[key] as? [String: Any])
    let localizations = try #require(entry["localizations"] as? [String: Any])
    func text(_ language: String) throws -> String {
      let unit = (localizations[language] as? [String: Any])?["stringUnit"] as? [String: Any]
      return try #require(unit?["value"] as? String)
    }
    #expect(try text("en") == key)
    let german = try text("de")
    for word in ["Warum", "Fotos", "Videos", "Commit", "Squad"] {
      #expect(german.contains(word), "\(word) missing in: \(german)")
    }
  }

  @Test("Delete account erases the private journal on this phone (decision 6.2)")
  func deleteAccountErases() async throws {
    let (harness, refs) = try await Self.journal(paired: true)
    let store = AccountStore(app: harness.model)
    store.askDelete()
    await store.delete()
    #expect(store.variantID == "T2-Deleted")
    #expect(!harness.model.isSignedIn)
    try Self.expectJournalGone(harness.model, refs: refs)
    #expect(harness.media.storedIDs().isEmpty)
    #expect(harness.model.modules.count == 4, "modules and shields stay (W-Q5)")
  }

  @Test("forgetAccountAndRecoveryCopies erases the journal too")
  func forgetErases() async throws {
    let (harness, refs) = try await Self.journal(paired: true)
    await harness.model.forgetAccountAndRecoveryCopies()
    try Self.expectJournalGone(harness.model, refs: refs)
    #expect(harness.media.items.isEmpty)
  }

  /// A model whose stored state answers `answer` (unreadable while locked, damaged with no copy kept); the stored
  /// state holds the journal.
  static func lockedModel(_ answer: LocalStateLoad) -> (
    AppModel, ScriptedStateStorage, InMemoryWhyMediaStore
  ) {
    let ref = WhyMediaRef(kind: .photo, scope: .general, createdAt: FixedClock.reference)
    let media = InMemoryWhyMediaStore(items: [ref.id: Self.item()])
    let storage = ScriptedStateStorage(answer: answer)
    var env = AppEnvironment.fake(media: media)
    env.storage = storage
    return (AppModel(environment: env), storage, media)
  }

  @Test(
    "Erase while the stored state is unreadable or damaged: refused, nothing changed, nothing saved"
  )
  func eraseRefusedWhileStateNotWritable() {
    for answer in [LocalStateLoad.unreadable, .damaged] {
      let (model, storage, media) = Self.lockedModel(answer)
      model.setWhy("typed meanwhile")
      let store = EraseNotesStore(app: model, phase: .confirming)
      store.erase()
      #expect(store.variantID == "T7-EraseFailed", "\(answer)")
      #expect(storage.saved.isEmpty, "\(answer): nothing written over the unread file")
      #expect(media.storedIDs().count == 1, "\(answer): no file removed")
      // Try again: the erase row is still there.
      store.askErase()
      #expect(store.variantID == "T7-EraseNotes")
    }
  }

  @Test("Erase after the state became readable: it is read first, then the erase is saved")
  func eraseReadsStateFirst() async throws {
    let (model, storage, media) = Self.lockedModel(.unreadable)
    let ref = WhyMediaRef(kind: .photo, scope: .general, createdAt: FixedClock.reference)
    try media.write(id: ref.id, kind: .photo, original: .data(Data([1])), thumbnail: Data([2]))
    var stored = Self.storedState(refs: [ref])
    stored.moduleWhy = [.gaming: Self.moduleWhyText]
    stored.commitReasons = [
      CommitReasonRecord(slot: .gaming, text: Self.reasonText, at: FixedClock.reference)
    ]
    let store = EraseNotesStore(app: model, phase: .confirming)
    store.erase()
    #expect(store.variantID == "T7-EraseFailed")

    // Unlocked: "Erase" again reads the stored journal, erases it and saves the empty one.
    storage.answer = .loaded(stored)
    store.askErase()
    store.erase()
    #expect(store.variantID == "T7-Erased")
    let saved = try #require(storage.saved.last)
    let text = String(decoding: try JSONEncoder().encode(saved), as: UTF8.self)
    for secret in [Self.whyText, Self.moduleWhyText, Self.reasonText] {
      #expect(!text.contains(secret))
    }
    #expect(saved.whyMedia == nil)
    #expect(media.storedIDs().isEmpty)
  }

  @Test("Delete account while the state is unreadable: T2-EraseFailed, then Try again erases")
  func deleteAccountRetriesErase() async throws {
    let (model, storage, _) = Self.lockedModel(.unreadable)
    let store = AccountStore(app: model)
    store.askDelete()
    await store.delete()
    #expect(store.variantID == "T2-EraseFailed")
    #expect(!model.isSignedIn)
    store.retryErase()
    #expect(store.variantID == "T2-EraseFailed", "still locked")
    #expect(storage.saved.isEmpty)

    storage.answer = .loaded(Self.storedState(refs: []))
    store.retryErase()
    #expect(store.variantID == "T2-Deleted")
    #expect(storage.saved.last?.whyNote == "")
  }

  @Test("T2-DeleteConfirm names what is erased on this phone")
  func deleteMessageNamesTheJournal() async throws {
    let (paired, _) = try await Self.journal(paired: true)
    let (solo, _) = try await Self.journal(paired: false)
    for model in [paired.model, solo.model] {
      let message = AccountStore(app: model).deleteMessage
      #expect(message.contains("photos and videos"))
      #expect(message.contains("erased from this phone"))
    }
  }

  // MARK: T7 erase store

  @Test("T7: default → confirming → erased → default; cancel erases nothing")
  func eraseStoreTransitions() async throws {
    let (harness, refs) = try await Self.journal(paired: false)
    let store = EraseNotesStore(app: harness.model)
    #expect(store.variantID == "T7-Default")
    // "Erase" without the confirmation does nothing.
    store.erase()
    #expect(store.phase == .idle)
    #expect(harness.model.whyNote == Self.whyText)

    store.askErase()
    #expect(store.variantID == "T7-EraseNotes")
    store.cancel()
    #expect(store.variantID == "T7-Default")
    #expect(harness.model.whyMedia.count == 3)
    #expect(harness.media.storedIDs().count == 3)

    store.askErase()
    store.erase()
    #expect(store.variantID == "T7-Erased")
    try Self.expectJournalGone(harness.model, refs: refs)
    #expect(harness.media.storedIDs().isEmpty)
    // Nothing was sent to the server for it; still signed out (solo), modules intact.
    #expect(harness.model.modules.count == 4)
    store.cancel()
    #expect(store.phase == .erased, "cancel only closes the confirmation")
    store.acknowledge()
    #expect(store.variantID == "T7-Default")
  }

  @Test("T7 erase works while signed in and touches nothing on the server")
  func eraseKeepsAccount() async throws {
    let (harness, _) = try await Self.journal(paired: true)
    let heartbeats = harness.partner.sentHeartbeats.count
    let store = EraseNotesStore(app: harness.model, phase: .confirming)
    store.erase()
    #expect(harness.model.isSignedIn)
    #expect(harness.model.hasPartner)
    #expect(harness.partner.sentHeartbeats.count == heartbeats)
    #expect(harness.partner.sentTamperEvents.isEmpty)
  }

  // MARK: Launch sweep (only after `.loaded`)

  static func storedState(refs: [WhyMediaRef]) -> DeviceSnapshot {
    var snapshot = DeviceSnapshot()
    snapshot.whyNote = whyText
    snapshot.whyMedia = refs
    return snapshot
  }

  @Test("After a .loaded state: refs without a file are dropped, files without a ref are removed")
  func sweepAfterLoaded() {
    let now = FixedClock.reference
    let kept = WhyMediaRef(kind: .photo, scope: .general, createdAt: now)
    let noFile = WhyMediaRef(
      kind: .video, scope: .module(.gaming), createdAt: now, durationSeconds: 9)
    let orphan = UUID()
    let media = InMemoryWhyMediaStore(items: [kept.id: Self.item(), orphan: Self.item()])
    let storage = InMemoryLocalStateStorage(snapshot: Self.storedState(refs: [kept, noFile]))
    var env = AppEnvironment.fake(media: media)
    env.storage = storage
    let model = AppModel(environment: env)
    #expect(model.whyMedia == [kept])
    #expect(media.storedIDs() == [kept.id])
    #expect(storage.snapshot?.whyMedia == [kept], "the swept list is saved")
    #expect(model.whyNote == Self.whyText)
  }

  @Test("Unreadable state: no sweep, refs and files untouched until the state is read")
  func noSweepWhileUnreadable() async {
    let now = FixedClock.reference
    let ref = WhyMediaRef(kind: .photo, scope: .general, createdAt: now)
    let orphan = UUID()
    let media = InMemoryWhyMediaStore(items: [ref.id: Self.item(), orphan: Self.item()])
    let storage = ScriptedStateStorage(answer: .unreadable)
    var env = AppEnvironment.fake(media: media)
    env.storage = storage
    let model = AppModel(environment: env)
    #expect(model.isStoredStateUnreadable)
    await model.refresh()
    #expect(
      media.storedIDs() == [ref.id, orphan], "no file is removed while the state is unreadable")
    #expect(storage.saved.isEmpty)

    // Unlocked: the stored references are read, and only now the sweep runs.
    storage.answer = .loaded(Self.storedState(refs: [ref]))
    await model.refresh()
    #expect(model.whyMedia == [ref])
    #expect(media.storedIDs() == [ref.id])
  }

  @Test("Damaged or missing state: no sweep, files untouched")
  func noSweepWhenDamagedOrMissing() {
    for answer in [LocalStateLoad.damaged, .missing] {
      let id = UUID()
      let media = InMemoryWhyMediaStore(items: [id: Self.item()])
      let storage = ScriptedStateStorage(answer: answer)
      var env = AppEnvironment.fake(media: media)
      env.storage = storage
      let model = AppModel(environment: env)
      #expect(model.whyMedia.isEmpty)
      #expect(media.storedIDs() == [id], "\(answer): files stay")
    }
  }

  @Test("A snapshot passed in directly (previews, tests) is not swept")
  func noSweepForInjectedSnapshot() {
    let ref = WhyMediaRef(kind: .photo, scope: .general, createdAt: FixedClock.reference)
    let harness = Harness(snapshot: Self.storedState(refs: [ref]))
    #expect(harness.model.whyMedia == [ref])
  }

  // MARK: Privacy (PR-2)

  @Test("Captions and media refs never reach an outbound payload or a partner-service call")
  func mediaNeverLeaves() async throws {
    let (harness, refs) = try await Self.journal(paired: true)
    let model = harness.model
    model.setWhyMediaCaption(refs[1].id, "PRIVATE-CAPTION-2 last trip")
    // Some traffic: a foreground (heartbeat), a Get help message and a weakening request.
    harness.clock.advance(by: 11 * 60)
    await model.refresh()
    try? await harness.partner.sendSOSPing()
    #expect(!harness.partner.sentHeartbeats.isEmpty)

    let encoder = OutboundPayloadKeys.encoder()
    let payloads =
      try harness.partner.sentHeartbeats.map { try encoder.encode($0) }
      + harness.partner.sentTamperEvents.map { try encoder.encode($0) }
      + harness.partner.sentUnlockRequests.map { try encoder.encode($0) }
    var texts = payloads.map { String(decoding: $0, as: UTF8.self) }
    texts += harness.partner.sentWeakeningRequests.map { String(describing: $0) }
    texts += harness.partner.sosPings.map { String(describing: $0) }
    for text in texts {
      #expect(!text.contains("PRIVATE-CAPTION"))
      for ref in refs { #expect(!text.contains(ref.id.uuidString)) }
      for word in ["whyMedia", "why_media", "caption", "photo", "video", "thumb"] {
        #expect(!text.lowercased().contains(word.lowercased()), "outbound text carries \(word)")
      }
    }
    #expect(try outboundKeys(harness.partner).isSubset(of: OutboundPayloadKeys.allowlist))
    // The heartbeat context (readable while locked) carries nothing of it either.
    let context = harness.model.env.storage.loadHeartbeatContext()
    let contextText = String(describing: context)
    #expect(!contextText.contains("PRIVATE-CAPTION"))
    // On the device the snapshot holds the references and captions.
    #expect(try Self.snapshotText(model).contains("PRIVATE-CAPTION-2"))
  }
}
