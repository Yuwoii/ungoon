// Step 7 "Test now" on the device (note 09 §6.4; Mac spike test 10: visible sheet 10/10, ~1 s; hidden view failed).
// Device build only (UNGOON_FAMILY_CONTROLS): the Simulator build has no content-blocker extension and uses
// `FakeSafariBlockerTestRunner`. Adapted from the spike's `SafariSpikeProbe` (sheet mode only).
#if UNGOON_FAMILY_CONTROLS
  import SafariServices
  import UIKit
  import UngoonCore

  /// Presents an `SFSafariViewController` as a visible sheet on the top-most view controller, waits for
  /// `didCompleteInitialLoad` (false = blocked or failed), then dismisses it. One load at a time.
  final class SafariViewTestRunner: NSObject, SafariBlockerTestRunner,
    SFSafariViewControllerDelegate
  {
    /// The spike's limit: a load that has not answered by then counts as no answer.
    static let timeout = Duration.seconds(12)

    private var continuation: CheckedContinuation<SafariBlockerTestLoad, Never>?

    func load(_ address: URL) async -> SafariBlockerTestLoad {
      guard continuation == nil, let top = Self.topViewController() else { return .noAnswer }
      let safari = SFSafariViewController(url: address)
      safari.delegate = self
      safari.dismissButtonStyle = .close
      top.present(safari, animated: false)
      let timer = Task { [weak self] in
        try? await Task.sleep(for: Self.timeout)
        if !Task.isCancelled { self?.finish(.noAnswer) }
      }
      let outcome = await withCheckedContinuation { continuation = $0 }
      timer.cancel()
      await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
        safari.dismiss(animated: false) { done.resume() }
      }
      return outcome
    }

    private func finish(_ outcome: SafariBlockerTestLoad) {
      continuation?.resume(returning: outcome)
      continuation = nil
    }

    private static func topViewController() -> UIViewController? {
      guard
        let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
          .first(where: { $0.activationState == .foregroundActive }),
        var top = scene.keyWindow?.rootViewController
      else { return nil }
      while let next = top.presentedViewController { top = next }
      return top
    }

    // MARK: SFSafariViewControllerDelegate

    func safariViewController(
      _ controller: SFSafariViewController, didCompleteInitialLoad didLoadSuccessfully: Bool
    ) {
      finish(didLoadSuccessfully ? .loaded : .failed)
    }

    /// The user closed the sheet before the page answered: no result.
    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
      finish(.noAnswer)
    }
  }
#endif
