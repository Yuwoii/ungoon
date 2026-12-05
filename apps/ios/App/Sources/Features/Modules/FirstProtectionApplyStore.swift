import Foundation
import Observation
import UngoonCore

/// FL-01b steps 7–9 · O6 for one module: saves the module (only now, after its targets are picked), applies it and
/// runs the self-check (TA-5). Every platform write goes through `AppModel` → the injected `ScreenTimeAdapter`, whose
/// real implementation uses Step 1's `ShieldApplier`. This store never writes ManagedSettings and never touches the
/// `ungoon.web` store itself (Round 1 shared conventions, "Applying shields").
@Observable
final class FirstProtectionApplyStore {
  enum Phase: Equatable {
    case waiting
    case applying
    /// O6-Protected.
    case protected
    /// O6-Partial: the module is saved but not protected (status says why).
    case partial(ProtectionStatus)
    /// The rules refuse this version (for example LV-12 after the partner left); nothing was saved.
    case rejected(String)
  }

  let app: AppModel
  let module: Module
  /// What the picker removed from the module's earlier picks (0 for a new module; nil = unknown, a weakening).
  let targetsRemoved: Int?
  private(set) var phase: Phase = .waiting

  init(app: AppModel, module: Module, targetsRemoved: Int? = 0, phase: Phase = .waiting) {
    self.app = app
    self.module = module
    self.targetsRemoved = targetsRemoved
    self.phase = phase
  }

  var name: String { ModuleText.name(module) }

  var variantID: String {
    switch phase {
    case .waiting, .applying: "O6-Applying"
    case .protected: "O6-Protected"
    case .partial, .rejected: "O6-Partial"
    }
  }

  var isApplying: Bool { phase == .waiting || phase == .applying }

  /// O6-Partial "Try again" helps only when iOS did not apply the shield (not when nothing is picked).
  var canRetry: Bool {
    if case .partial(let status) = phase { return status != .noTargets }
    return false
  }

  /// Saves + applies + self-check. The gate is the same as for every new module ("off → on", LV-9 / LV-12).
  func run() async {
    guard phase == .waiting else { return }
    switch app.gate(for: module, targetsRemoved: targetsRemoved) {
    case .applyNow:
      break
    case .rejected(let error):
      phase = .rejected(RuleErrorText.message(error, calendar: app.calendar))
      return
    default:
      phase = .rejected(String(localized: "That change isn't possible right now."))
      return
    }
    phase = .applying
    if app.modules[module.id] == nil { app.setUpModules([module]) }
    // `commit` applies through the adapter, runs the self-check and writes the shield subtitles.
    await app.commit(module)
    settle()
  }

  /// O6-Partial "Try again": re-apply this module through the adapter, then the self-check.
  func retry() async {
    guard case .partial = phase else { return }
    phase = .applying
    _ = await app.applyShield(for: module.id)
    await app.runSelfCheck(reportRepairs: false)
    settle()
  }

  private func settle() {
    let status = app.modules[module.id].map(app.protection(for:)) ?? .off
    phase = status == .protected || status == .changePending ? .protected : .partial(status)
  }

  var partialText: String {
    guard case .partial(let status) = phase else { return "" }
    if status == .noTargets {
      return String(localized: "Nothing is picked for \(name) yet. Pick its apps later from Home.")
    }
    return String(
      localized: "iOS didn't apply \(name)'s shield. Try again, or re-pick its apps from Home.")
  }
}
