// "Test now" on the device (plan 09 §6.4). Compiled ONLY with UNGOON_FAMILY_CONTROLS (project.screentime.yml),
// like `SafariContentBlockerAdapter`: the Simulator build has no content blocker extension, so a real load there
// would always say "rules not active".
//
// The sheet is VISIBLE on purpose. A hidden `SFSafariViewController` never reports its load (every load timed out
// after 12 s on iOS 27.2.1, on or off); the visible sheet told on from off 10/10 in about 1 s (Mac spike
// 2026-12-07/08, device test 10). The presentation code follows the spike's `SafariSpikeProbe`.
//
// Privacy (D7): three fixed addresses on a reserved example domain, no user data, no app name; nothing is logged.
#if UNGOON_FAMILY_CONTROLS
  import SafariServices
  import UIKit
  import UngoonCore

  final class SafariViewProbeClient: NSObject, SafariBlockerProbeClient {
    /// How long one load may take before it counts as "no answer".
    private let timeout: Duration
    private var continuation: CheckedContinuation<SafariBlockerProbeLoad, Never>?
    private var isRunning = false
    private var closedByUser = false

    init(timeout: Duration = .seconds(10)) {
      self.timeout = timeout
    }

    func run() async -> SafariBlockerProbe {
      // One run at a time: a second caller gets "no answer" instead of a second sheet.
      guard !isRunning else { return SafariBlockerProbe(canary: .timedOut, control: .timedOut) }
      isRunning = true
      defer { isRunning = false }
      let canary = await load(SafariBlockerRules.canaryURL)
      let control = await load(SafariBlockerRules.controlURL)
      // Review H2: the full rules' canary opened. Is only the extension's fallback active?
      guard SafariBlockerSelfTest.needsFallbackLoad(canary: canary, control: control) else {
        return SafariBlockerProbe(canary: canary, control: control)
      }
      let fallback = await load(SafariBlockerRules.fallbackCanaryURL)
      return SafariBlockerProbe(canary: canary, control: control, fallback: fallback)
    }

    /// Presents Safari's sheet on `url` over whatever is on screen, waits for the first load to end, closes it.
    private func load(_ url: URL) async -> SafariBlockerProbeLoad {
      guard
        let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
          .first(where: { $0.activationState == .foregroundActive }),
        var top = scene.keyWindow?.rootViewController
      else { return .timedOut }
      while let next = top.presentedViewController { top = next }
      let safari = SFSafariViewController(url: url)
      safari.delegate = self
      closedByUser = false
      top.present(safari, animated: false)
      let timer = Task { [weak self, timeout] in
        try? await Task.sleep(for: timeout)
        if !Task.isCancelled { self?.finish(.timedOut) }
      }
      let outcome = await withCheckedContinuation { continuation = $0 }
      timer.cancel()
      if closedByUser {
        // Safari is closing its own sheet: wait for that instead of dismissing a second time.
        try? await Task.sleep(for: .milliseconds(600))
      } else {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
          safari.dismiss(animated: false) { done.resume() }
        }
      }
      return outcome
    }

    private func finish(_ outcome: SafariBlockerProbeLoad) {
      continuation?.resume(returning: outcome)
      continuation = nil
    }

    fileprivate func finish(_ outcome: SafariBlockerProbeLoad, closedByUser: Bool) {
      if closedByUser { self.closedByUser = true }
      finish(outcome)
    }
  }

  extension SafariViewProbeClient: SFSafariViewControllerDelegate {
    func safariViewController(
      _ controller: SFSafariViewController, didCompleteInitialLoad didLoadSuccessfully: Bool
    ) {
      // False = the load was refused: by the canary rule, or because the phone is offline (the control load tells).
      finish(didLoadSuccessfully ? .loaded : .blocked)
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
      // "Done" before the load ended says nothing about the rules.
      finish(.timedOut, closedByUser: true)
    }
  }
#endif
