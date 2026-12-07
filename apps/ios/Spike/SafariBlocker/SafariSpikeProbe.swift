// Step 7 slice 0: Safari blocker spike (throw-away). The canary probe for "Test now".
import SafariServices
import UIKit

/// Loads a URL in an `SFSafariViewController` and reports whether the first load completed.
@MainActor
final class SafariSpikeProbe: NSObject, SFSafariViewControllerDelegate {
  enum Outcome: String { case loaded, failed, timeout, noWindow }

  private var continuation: CheckedContinuation<Outcome, Never>?

  func run(url: URL, mode: SafariSpikeProbeMode) async -> Outcome {
    let timeout = Duration.seconds(12)
    guard
      let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive }),
      var top = scene.keyWindow?.rootViewController
    else { return .noWindow }
    while let next = top.presentedViewController { top = next }
    let safari = SFSafariViewController(url: url)
    safari.delegate = self
    switch mode {
    case .hidden:
      top.addChild(safari)
      safari.view.frame = top.view.bounds
      safari.view.alpha = 0.02
      safari.view.isUserInteractionEnabled = false
      top.view.insertSubview(safari.view, at: 0)
      safari.didMove(toParent: top)
    case .sheet:
      top.present(safari, animated: false)
    }
    let timer = Task { [weak self] in
      try? await Task.sleep(for: timeout)
      if !Task.isCancelled { self?.finish(.timeout) }
    }
    let outcome = await withCheckedContinuation { continuation = $0 }
    timer.cancel()
    switch mode {
    case .hidden:
      safari.willMove(toParent: nil)
      safari.view.removeFromSuperview()
      safari.removeFromParent()
    case .sheet:
      await withCheckedContinuation { done in safari.dismiss(animated: false) { done.resume() } }
    }
    return outcome
  }

  private func finish(_ outcome: Outcome) {
    continuation?.resume(returning: outcome)
    continuation = nil
  }

  func safariViewController(
    _ controller: SFSafariViewController, didCompleteInitialLoad didLoadSuccessfully: Bool
  ) {
    finish(didLoadSuccessfully ? .loaded : .failed)
  }

  func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
    finish(.failed)
  }
}
