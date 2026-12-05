import Foundation
import Observation
import UngoonCore

/// X4 My why (SO-3, PR-2): the general note plus one note per module, 1,000 characters each, never uploaded.
@Observable
final class WhyStore {
  enum Target: Hashable {
    case general
    case module(ModuleSlot)
  }

  enum Variant: String {
    case empty = "X4-Empty"
    case view = "X4-View"
    case edit = "X4-Edit"
  }

  let app: AppModel
  var editing: Target?
  var draft = ""

  init(app: AppModel, editing: Target? = nil) {
    self.app = app
    if let editing { begin(editing) }
  }

  var variant: Variant {
    if editing != nil { return .edit }
    return app.whyNote.isEmpty && app.moduleWhy.isEmpty ? .empty : .view
  }

  /// Per-module notes in slot order, named on this phone only (MO-4).
  var moduleNotes: [ModuleNote] {
    app.moduleWhy.keys.sorted().compactMap { slot in
      guard let text = app.moduleWhy[slot] else { return nil }
      let name = app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
      return ModuleNote(slot: slot, name: name, text: text)
    }
  }

  struct ModuleNote: Identifiable, Hashable {
    let slot: ModuleSlot
    let name: String
    let text: String
    var id: ModuleSlot { slot }
  }

  /// Modules that could get a note but have none yet.
  var modulesWithoutNote: [Module] { app.moduleList.filter { app.moduleWhy[$0.id] == nil } }

  var count: Int { draft.count }
  var isTooLong: Bool { draft.count > AppModel.whyLimit }

  var editTitle: String {
    switch editing {
    case .module(let slot):
      let name = app.modules[slot].map(ModuleText.name) ?? ModuleText.partnerFacingName(slot)
      return String(localized: "Why: \(name)")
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
}
