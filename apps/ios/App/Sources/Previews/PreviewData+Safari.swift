import SwiftUI
import UngoonCore

// Canned Safari list states for #Preview and AppTests only (AppTests build Debug): never in Release builds. The
// sizes are those of the bundled lists v1; the sites behind them are the five reserved example names of
// `SafariBlockerListBundle.sample`.
#if DEBUG
  extension PreviewData {
    /// The M9 "Safari list" row in each state (plan 09 §6.4).
    enum SafariListState: String, CaseIterable, Hashable {
      /// The switch was not read yet.
      case checking
      case off, notSetUp, on, switchedOff, notWorking  // swiftlint:disable:this identifier_name
      /// "Test now" results under the row.
      case testWorking, testNotActive, testInconclusive
      /// "Open Safari settings" tapped twice within 15 s.
      case wait
      /// Settings did not open: the manual path.
      case settingsUnavailable
    }

    /// The bundled lists' sizes (v1, 2026-12-09) without their 46,163 lines.
    static let safariListInfo = SafariBlockerListInfo(
      version: 1, date: "2026-12-09", counts: [.gambling: 4_817, .porn: 41_346], sources: [],
      issueCount: 0)

    /// The protected app (Porn and Gambling on, partner Sam) with the Safari list in `state`.
    static func safariListModel(_ state: SafariListState) -> AppModel {
      let meta = InMemorySafariBlockerMetaStore()
      // "Checking…": the meta cannot be read, so nothing is concluded and no state is shown.
      meta.isUnreadable = state == .checking
      let lists = FixedSafariBlockerLists(
        SafariBlockerListBundle(lists: SafariBlockerListBundle.sample.lists, info: safariListInfo))
      let app = model(.protected, safari: .fake(meta: meta, lists: lists))
      guard state != .checking else { return app }
      let wanted = SafariBlockerMeta(
        listVersion: 1, expectedEnabled: state != .off, everSeenOn: state != .notSetUp,
        seenOnSinceExpected: state != .notSetUp, switchedOffReported: state == .switchedOff)
      app.safariBlocker.debugSeed(
        state: blockerState(state), meta: wanted,
        reloadFault: state == .notWorking ? .reloadFailed : nil, lastTest: lastTest(state),
        listInfo: safariListInfo)
      return app
    }

    private static func blockerState(_ state: SafariListState) -> SafariBlockerState {
      switch state {
      case .notSetUp, .wait, .settingsUnavailable, .checking: .notSetUp
      case .switchedOff: .off
      case .off, .on, .notWorking, .testWorking, .testNotActive, .testInconclusive: .on
      }
    }

    private static func lastTest(_ state: SafariListState) -> SafariBlockerTestResult? {
      switch state {
      case .testWorking: .working
      case .testNotActive: .rulesNotActive
      case .testInconclusive: .inconclusive
      default: nil
      }
    }

    /// The row's store in `state`.
    static func safariListStore(_ state: SafariListState) -> SafariListStore {
      let store = SafariListStore(app: safariListModel(state))
      seed(store, state)
      return store
    }

    private static func seed(_ store: SafariListStore, _ state: SafariListState) {
      switch state {
      case .wait: store.debugSeed(notice: .wait)
      case .settingsUnavailable: store.debugSeed(notice: .settingsUnavailable)
      default: break
      }
    }

    /// M9 of the Porn module with the Safari list in `state`.
    static func safariWebBlockingStore(_ state: SafariListState) -> WebBlockingStore {
      let store = WebBlockingStore(
        app: safariListModel(state), slot: .porn, gamblingList: gamblingList())
      seed(store.safari, state)
      return store
    }

    static func safariListPreview(_ state: SafariListState) -> some View {
      NavigationStack { M9WebBlockingView(store: safariWebBlockingStore(state)) }
    }

    /// The setup sheet at `phase`.
    static func safariSetupStore(
      _ phase: SafariListStore.SetupPhase, notice: SafariListStore.Notice? = nil
    ) -> SafariListStore {
      let isOn: Bool
      switch phase {
      case .intro, .stillOff: isOn = false
      case .checking, .done, .notWorking: isOn = true
      }
      let store = SafariListStore(app: safariListModel(isOn ? .on : .notSetUp))
      store.debugSeed(setupPhase: phase, notice: notice)
      return store
    }

    static func safariSetupPreview(
      _ phase: SafariListStore.SetupPhase, notice: SafariListStore.Notice? = nil
    ) -> some View {
      SafariSetupSheet(store: safariSetupStore(phase, notice: notice))
    }

    /// M9 with more than 10 own sites: the first 10 are Screen Time sites, the rest Safari only.
    static func manyOwnSitesStore(
      count: Int = 13, safari: SafariListState = .on
    ) -> WebBlockingStore {
      let app = safariListModel(safari)
      app.updateOwnSites { list in
        for index in 1...max(1, count) { list.append("site\(index).example", to: .porn) }
      }
      return WebBlockingStore(app: app, slot: .porn, gamblingList: gamblingList())
    }
  }
#endif
