import Foundation
import Testing
import UngoonCore

@testable import Ungoon

/// Round 1 Step 6 slice D: X1 "Remember why" shows **one** thumbnail (the module's own media first when X1 is about
/// that module, else the general why's; none without media) that opens X4-Viewer without autoplay, and X2's "Look at
/// my why" link pushes X4 (05 User Flows X1, wireframes X1 block 2 and X2, PRD SO-3).
///
/// `.whyMedia` seeds general = sunset photo (captioned), sea photo, 24-s video; Gambling = forest photo.
@MainActor
@Suite("Why media in Get help (SO-3, X1 block 2, X2)")
struct WhyMediaGetHelpTests {
  // MARK: X1 thumbnail

  @Test("From a module's block screen, X1 prefers that module's own media")
  func shieldPrefersModuleMedia() {
    let store = PreviewData.getHelpStore(.whyMedia, slot: .gambling)
    #expect(store.handoff != nil)
    #expect(store.whyThumbnail?.id == PreviewData.whyPhotoForestID)
    #expect(store.whyThumbnail?.scope == .module(.gambling))
  }

  @Test("From a block screen whose module has no media, X1 falls back to the general why's first")
  func shieldFallsBackToGeneral() {
    let store = PreviewData.getHelpStore(.whyMedia, slot: .social)
    #expect(store.whyThumbnail?.id == PreviewData.whyPhotoSunsetID)
    #expect(store.whyThumbnail?.scope == .general)
  }

  @Test("A hand-off without a slot, Home and Settings show the general why's first item")
  func noModuleShowsGeneral() {
    #expect(
      PreviewData.getHelpStore(.whyMedia, slot: nil).whyThumbnail?.id
        == PreviewData.whyPhotoSunsetID)
    #expect(PreviewData.helpStore(.whyMedia).whyThumbnail?.id == PreviewData.whyPhotoSunsetID)
    #expect(
      PreviewData.helpStore(.whyMedia, origin: .settings).whyThumbnail?.id
        == PreviewData.whyPhotoSunsetID)
  }

  @Test("M2 and M7 of the module also prefer its own media")
  func moduleAndGatePreferModuleMedia() {
    #expect(
      PreviewData.helpStore(.whyMedia, origin: .module(.gambling)).whyThumbnail?.id
        == PreviewData.whyPhotoForestID)
    #expect(
      PreviewData.helpStore(.whyMedia, origin: .weakeningGate(.gambling)).whyThumbnail?.id
        == PreviewData.whyPhotoForestID)
  }

  @Test("No media: no thumbnail and no label, from every entry")
  func noMediaNoThumbnail() {
    for scenario in [PreviewData.Scenario.protected, .whyFilled] {
      #expect(PreviewData.helpStore(scenario).whyThumbnail == nil)
      #expect(PreviewData.helpStore(scenario).whyThumbnailLabel == nil)
      #expect(PreviewData.getHelpStore(scenario, slot: .gambling).whyThumbnail == nil)
    }
    let store = PreviewData.helpStore(.whyFilled)
    store.openWhyThumbnail()
    #expect(store.why.viewer == nil)
  }

  @Test("The thumbnail's VoiceOver label names its position in its why and the caption")
  func thumbnailLabel() {
    #expect(
      PreviewData.helpStore(.whyMedia).whyThumbnailLabel == "Photo 1 of 3, Our first flat, March")
    #expect(
      PreviewData.getHelpStore(.whyMedia, slot: .gambling).whyThumbnailLabel == "Photo 1 of 1")
  }

  @Test("Tapping the thumbnail opens X4-Viewer on that item, paging its own why, without autoplay")
  func thumbnailOpensViewerWithoutAutoplay() throws {
    let store = PreviewData.helpStore(.whyMedia)
    #expect(store.why.viewer == nil)
    store.openWhyThumbnail()
    let viewer = try #require(store.why.viewer)
    #expect(viewer.current?.id == PreviewData.whyPhotoSunsetID)
    #expect(viewer.items.map(\.id) == store.app.media(for: .general).map(\.id))
    #expect(viewer.autoplay == false)
    #expect(store.why.isSoundOn == false)
    // X1 itself stays on block 2: no push, no phase change.
    #expect(store.destination == nil)
    #expect(store.phase == .hub)
    store.why.closeViewer()
    #expect(store.why.viewer == nil)

    let gambling = PreviewData.getHelpStore(.whyMedia, slot: .gambling)
    gambling.openWhyThumbnail()
    #expect(gambling.why.viewer?.items.map(\.id) == [PreviewData.whyPhotoForestID])
  }

  @Test("X4 pushed inside Get help (block 2's link, X2's 'Look at my why') opens videos without autoplay")
  func pushedX4WithoutAutoplay() throws {
    let store = PreviewData.helpStore(.whyMedia)
    store.startGuide()
    store.lookAtWhy()
    #expect(store.destination == .why)
    let pushed = store.makePushedWhyStore()
    #expect(!pushed.autoplaysVideos)
    let video = try #require(store.app.media(for: .general).first { $0.kind == .video })
    pushed.openViewer(video)
    #expect(pushed.viewer?.autoplay == false)
    pushed.closeViewer()
    // Even an explicit request cannot autoplay there.
    pushed.openViewer(video, autoplay: true)
    #expect(pushed.viewer?.autoplay == false)
    // Its own store: X1's cover stays closed.
    #expect(store.why.viewer == nil)
  }

  @Test("X4's own viewer still starts videos by itself (muted); only Get help's waits")
  func x4ViewerKeepsAutoplay() throws {
    let store = PreviewData.whyStore(.viewerVideo)
    let viewer = try #require(store.viewer)
    #expect(viewer.autoplay)
    #expect(store.isSoundOn == false)
  }

  // MARK: X2 "Look at my why"

  @Test("X2 'Look at my why' pushes X4 over the guide; the timer keeps running")
  func lookAtWhyPushesX4() {
    let store = PreviewData.helpStore(.whyMedia)
    store.startGuide()
    #expect(store.phase == .guide)
    let started = store.app.sosTimerStart
    #expect(started != nil)
    #expect(store.showsLookAtWhy)
    store.lookAtWhy()
    #expect(store.destination == .why)
    #expect(store.phase == .guide)
    #expect(store.app.sosTimerStart == started)
    // Nothing is opened full screen by the link itself.
    #expect(store.why.viewer == nil)
  }

  @Test("'Look at my why' is shown for a why text alone, and not at all without text or media")
  func lookAtWhyVisibility() {
    #expect(PreviewData.helpStore(.whyFilled).showsLookAtWhy)
    let empty = PreviewData.helpStore(.protected)
    #expect(!empty.showsLookAtWhy)
    empty.lookAtWhy()
    #expect(empty.destination == nil)
  }

  @Test("A media-only why (no text) still shows the link")
  func lookAtWhyMediaOnly() throws {
    let harness = Harness()
    let ref = WhyMediaRef(kind: .photo, scope: .general, createdAt: harness.clock.now)
    try harness.media.write(
      id: ref.id, kind: .photo, original: .data(Data([1, 2, 3])), thumbnail: Data([4, 5]))
    try harness.model.addWhyMedia(ref: ref)
    #expect(harness.model.whyNote.isEmpty)
    let store = GetHelpStore(app: harness.model, context: HelpContext(origin: .home))
    #expect(store.showsLookAtWhy)
    #expect(store.whyThumbnail == ref)
  }
}
