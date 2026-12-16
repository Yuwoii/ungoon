import Foundation
import Observation
import SwiftUI
import Synchronization
import Testing
import UngoonCore

@testable import Ungoon

/// Regressions from the Mac Simulator walk of Round 1 (2026-12-05): each test names the finding it pins.
@MainActor
@Suite("Round 1 walk fixes")
struct Round1WalkFixTests {
  @Test("W-01: deleting a module takes its page off the Home stack (no ghost M2 page)")
  func deleteClosesThePage() async {
    let model = PreviewData.model(.protected)
    model.homePath = [.module(.social), .module(.gaming)]
    await model.deleteModule(.gaming)
    #expect(model.homePath == [.module(.social)])
    #expect(model.modules[.gaming] == nil)
  }

  @Test("W-01: the detail store of a deleted module opens no picker and reports itself deleted")
  func deletedModuleStoreIsInert() async {
    let model = PreviewData.model(.protected)
    let store = ModuleDetailStore(app: model, slot: .social)
    model.homePath = [.module(.social)]
    await store.confirmDelete()
    #expect(store.isDeleted)
    #expect(store.sheet == nil)
    #expect(model.homePath.isEmpty)
    await store.openPicker()
    #expect(store.sheet == nil)
  }

  @Test("W-06: 'Go to Home' on T6 and 'showHome' land on the Home root, not on a pushed page")
  func goHomePopsToRoot() {
    let model = PreviewData.model(.takeover(.restored))
    model.isTakeoverPresented = true
    model.selectedTab = .settings
    model.homePath = [.module(.gambling)]
    TakeoverStore(app: model).goHome()
    #expect(model.selectedTab == .home)
    #expect(model.homePath.isEmpty)
    #expect(!model.isTakeoverPresented)
  }

  @Test("W-04: Return in the reason field ends typing and never leaves a line break")
  func returnEndsTyping() {
    let store = PreviewData.commitReasonStore(.entry)
    store.reason = "I am bored"
    #expect(!store.takeReturnKey())
    store.reason = "I am bored\n"
    #expect(store.takeReturnKey())
    #expect(store.reason == "I am bored")
    // Pasted text with line breaks keeps its words; the field keeps focus.
    store.reason = "one\ntwo three"
    #expect(!store.takeReturnKey())
    #expect(store.reason == "one two three")
  }

  @Test("W-04: leaving the field with a short reason shows S6-TooShort")
  func tooShortAfterLeavingTheField() {
    let store = PreviewData.commitReasonStore(.entry)
    store.reasonFieldFocused()
    store.reason = "bored\n"
    if store.takeReturnKey() { store.reasonFieldLostFocus() }
    #expect(store.variantID(at: store.app.now) == "S6-TooShort")
  }

  @Test("W-18/W-19: the open buttons are read with 'minutes' spelled out")
  func openButtonsSpelledOut() {
    #expect(
      PreviewData.commitReasonStore(.entry).openButtonAccessibilityLabel == "Open for 10 minutes")
    let nudge = PreviewData.nudgePauseStore(.ready)
    #expect(
      nudge.openButtonAccessibilityLabel == "Open for \(RuleConstants.nudgeSessionMinutes) minutes")
  }

  @Test("W-08: from Home there is no card to follow the clock, and the x closes Get help")
  func homeHasNoClockCard() {
    let home = PreviewData.getHelpStore(.protected, slot: nil)
    #expect(home.cardChangesAt == nil)
    #expect(home.showsCloseButton)
    #expect(home.closeButtonLabel == "Close Get help")
  }

  @Test("W-08: the X1 card of a running open changes when that open ends, and not after")
  func openCardFollowsTheClock() throws {
    // X1-Shield-OpenToo: Social has a live Nudge open, so the card says "… is open until …".
    let store = PreviewData.getHelpStore(.protected, slot: .social, openToo: true)
    let until = try #require(store.app.runtime(for: .social).sessionUntil)
    #expect(store.contextCard == .shield(.open(until: until)))
    #expect(store.app.now < until)
    #expect(store.cardChangesAt == until)
    let clock = try #require(store.app.env.clock as? FixedClock)
    // One second before the end the card still waits for it; at the end and after it there is nothing to wait for.
    clock.advance(by: until.timeIntervalSince(store.app.now) - 1)
    #expect(store.cardChangesAt == until)
    clock.advance(by: 1)
    #expect(store.cardChangesAt == nil)
    clock.advance(by: 60)
    #expect(store.cardChangesAt == nil)
  }

  @Test("W-05/W-08: the x is 'Stop the guide' while X2 runs and is gone at X2-Done and on X3-Ask")
  func closeButtonFollowsTheGuide() throws {
    let store = PreviewData.helpStore(.sosRunning)
    #expect(store.phase == .guide)
    #expect(!store.isGuideOver)
    #expect(store.showsCloseButton)
    #expect(store.closeButtonLabel == "Stop the guide")

    let clock = try #require(store.app.env.clock as? FixedClock)
    clock.advance(by: TimeInterval(store.secondsRemaining(at: store.app.now)))
    #expect(store.variantID == "X2-Done")
    #expect(store.isGuideOver)
    // X2-Done has no x (wireframes): "Continue" is the way on, and nothing labelled "Close" asks a question.
    #expect(!store.showsCloseButton)

    store.finishGuide()
    #expect(store.phase == .outcome)
    #expect(!store.isGuideOver)
    #expect(!store.showsCloseButton)

    #expect(PreviewData.helpStore(.sosDone).showsCloseButton == false)
  }

  @Test(
    "W-08: the toolbar's x is told when the countdown reaches 0 (the clock itself is not observed)"
  )
  func guideEndIsObservable() throws {
    let store = PreviewData.helpStore(.sosRunning)
    let clock = try #require(store.app.env.clock as? FixedClock)
    let changed = ChangeFlag()
    withObservationTracking {
      _ = store.showsCloseButton
    } onChange: {
      changed.set()
    }
    clock.advance(by: TimeInterval(store.secondsRemaining(at: store.app.now)))
    // Time alone redraws nothing…
    #expect(!changed.isSet)
    // …X2's timeline reports the end (UrgeGuideView), and what depends on it is drawn again.
    store.guideClockChanged()
    #expect(changed.isSet)
    #expect(!store.showsCloseButton)
  }

  @Test(
    "W-06: 'showHome' also pops Your why, Fix and a friend's page (every push from M1 is in the path)"
  )
  func goHomePopsEveryHomePage() {
    let friend = FriendSummary(
      id: UUID(), displayName: "Alex", isMutual: false, modulesOn: 1, openAlerts: 0)
    for route in [HomeRoute.why, .protectionStatus, .friend(friend)] {
      let model = PreviewData.model(.protected)
      model.selectedTab = .partner
      model.homePath = [route]
      model.showHome()
      #expect(model.homePath.isEmpty)
      #expect(model.selectedTab == .home)
    }
  }

  @Test("PrimaryButton: the label is Hearth onPrimary only while the button can be tapped")
  func primaryButtonLabelColour() {
    // Step 5 (Hearth): `brand.onPrimary` on Sage, no longer plain white (white on the light-sage dark fill is < 3:1).
    #expect(sameColor(PrimaryButton.labelColor(isEnabled: true), .brand(HearthPaint.primaryButton.label)))
    // Disabled, the system draws a pale pill (it ignores the tint): a light label on it was unreadable in light mode.
    #expect(sameColor(PrimaryButton.labelColor(isEnabled: false), .brand(HearthPaint.disabledButtonLabel)))
    #expect(!sameColor(PrimaryButton.labelColor(isEnabled: true), .brand(HearthPaint.disabledButtonLabel)))
  }

  @Test("P3: no invite link is shown or shared while its host is not live; the code still pairs")
  func inviteShareTextWithoutLink() {
    let invite = PreviewData.invite
    let codeOnly = InviteText.share(invite, from: "Alex", withLink: false)
    #expect(codeOnly == "Be my Loggout partner? Code Q4ZK-8M2T (valid 24 h). — Alex")
    #expect(!codeOnly.contains("http"))
    #expect(!codeOnly.contains(AppBrand.inviteLinkHost))
    #expect(InviteCode.extract(codeOnly) == invite.code)
    // The default follows the one switch; the link form is kept for the day the host is owned.
    #expect(
      InviteText.share(invite, from: "Alex").contains(invite.link.absoluteString)
        == AppBrand.isInviteLinkLive)
    #expect(
      InviteText.share(invite, from: "Alex", withLink: true).contains(invite.link.absoluteString))
    // No domain has been bought (wireframes W-Q7). Turn this on only together with the owner.
    #expect(!AppBrand.isInviteLinkLive)
  }

  @Test("W-14: the intro has a way back from page 2")
  func introBack() {
    let store = OnboardingStore(app: PreviewData.model(.fresh))
    store.next()
    #expect(store.page == 1)
    store.back()
    #expect(store.page == 0)
    store.back()
    #expect(store.page == 0)
  }

  @Test(
    "M1-NeedsAccess: the row keeps the level it was set up with; a module that is simply off shows none"
  )
  func needsAccessRowShowsLevel() {
    let waiting = ModuleBadgeContent.make(
      level: .lockdown, isEnabled: false, activeLockEnd: nil, place: .moduleRow, awaitsAccess: true)
    #expect(waiting.level == .lockdown)
    #expect(waiting.levelGlyphCount == 1)
    let off = ModuleBadgeContent.make(
      level: .lockdown, isEnabled: false, activeLockEnd: nil, place: .moduleRow)
    #expect(off.level == nil)
  }

  @Test("M1 row: VoiceOver reads the allowance line and the lock line as the value")
  func rowSpokenValue() {
    let model = PreviewData.model(.protected)
    let rows = HomeStore(app: model).rows
    for row in rows {
      let spoken = row.spokenValue(model.calendar)
      if let detail = row.detail { #expect(spoken.hasPrefix(detail)) }
      if row.detail == nil, row.badge.lockedUntil == nil { #expect(spoken.isEmpty) }
    }
    #expect(rows.contains { $0.detail != nil })
  }

  @Test("F9: an own site is drawn without hyphenation points; only a dot may end a line")
  func domainIsNotHyphenated() {
    let store = PreviewData.webBlockingStore(.defaultCustom)
    let shown = store.unhyphenated("shop-example.com")
    #expect(shown.filter { $0 != "\u{2060}" && $0 != "\u{200B}" } == "shop-example.com")
    #expect(shown.contains(".\u{200B}c"))
    #expect(shown.hasPrefix("s\u{2060}h"))
  }
}

/// Set from `withObservationTracking`'s `onChange` (a `@Sendable` closure).
nonisolated private final class ChangeFlag: Sendable {
  private let value = Mutex(false)
  var isSet: Bool { value.withLock { $0 } }
  func set() { value.withLock { $0 = true } }
}
