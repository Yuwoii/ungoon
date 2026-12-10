import SwiftUI
import UngoonCore

/// M4 · Level picker: three cards, one plain sentence each; the button follows the outcome. In setup (FL-01b) the
/// host moves on through `onSetUp`, `onAddPartnerFirst` and `onLowerToCommit` and nothing is saved here.
struct M4LevelPickerView: View {
  @State private var store: LevelPickerStore
  @Environment(\.dismiss) private var dismiss
  let onWeakening: (WeakeningRequest) -> Void
  let onChooseLockPeriod: () -> Void
  /// M4-NeedsLockPeriod "Add a partner first". nil: this view closes and the Partner tab opens.
  let onAddPartnerFirst: (() -> Void)?
  /// Setup only: "Lower to Commit" continues at Commit.
  let onLowerToCommit: (() -> Void)?
  /// Setup only: "Continue" with the chosen version.
  let onSetUp: ((Module) -> Void)?

  init(
    store: LevelPickerStore, onWeakening: @escaping (WeakeningRequest) -> Void,
    onChooseLockPeriod: @escaping () -> Void,
    onAddPartnerFirst: (() -> Void)? = nil,
    onLowerToCommit: (() -> Void)? = nil,
    onSetUp: ((Module) -> Void)? = nil
  ) {
    _store = State(initialValue: store)
    self.onWeakening = onWeakening
    self.onChooseLockPeriod = onChooseLockPeriod
    self.onAddPartnerFirst = onAddPartnerFirst
    self.onLowerToCommit = onLowerToCommit
    self.onSetUp = onSetUp
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          header
          ForEach(Level.allCases, id: \.self) { level in
            card(level)
          }
          outcomeSection
        }
        .padding()
      }
      .hearthGround()
      .navigationTitle(Text("\(ModuleText.name(store.current)) level"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button {
            dismiss()
          } label: {
            Text("Cancel")
          }
        }
      }
    }
  }

  /// §2.1: KindIcon (row size) next to the module name. The icon is decorative; the name is a header.
  private var header: some View {
    HStack(spacing: 12) {
      KindIcon(kind: store.current.kind, size: .row)
      Text(verbatim: ModuleText.name(store.current))
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
    }
  }

  private func card(_ level: Level) -> some View {
    let isSelected = store.selected == level
    return Button {
      store.selected = level
    } label: {
      VStack(alignment: .leading, spacing: 6) {
        ReflowRow {
          HStack {
            // §2.2: the selected card carries a Sage check; the others an empty quiet circle. Decorative: the
            // button's `.isSelected` trait says which one is chosen.
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
              .foregroundStyle(isSelected ? Color.brand(.brandPrimary) : Color.secondaryText)
              .accessibilityHidden(true)
            LevelBadge(level: level)
          }
        } trailing: {
          if store.isSetup {
            EmptyView()
          } else if level == store.current.level {
            Text("(current)").font(.caption).foregroundStyle(.secondaryText)
          } else if level < store.current.level, isSelected {
            Text("(less strict)").font(.caption).foregroundStyle(.secondaryText)
          }
        }
        LevelDescription(level: level)
        Text(ModuleText.levelSummary(level, module: store.current))
          .font(.subheadline)
          .multilineTextAlignment(.leading)
      }
      .padding()
      .frame(maxWidth: .infinity, alignment: .leading)
      // Hearth level card (§2.2): `surface.card` with `Radius.l`; the selected card has a 2 pt Sage border.
      .background(
        BrandColor(HearthPaint.card),
        in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: Radius.l, style: .continuous)
          .strokeBorder(
            isSelected ? Color.brand(.brandPrimary) : Color.brand(HearthPaint.separator),
            lineWidth: isSelected ? 2 : 1)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    // The label goes on the button itself: wrapping it in a new element left the button in the tree as well,
    // so every level was read twice.
    .accessibilityLabel(
      Text(
        "\(ModuleText.levelSpoken(level)) \(ModuleText.levelSummary(level, module: store.current))")
    )
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  @ViewBuilder private var outcomeSection: some View {
    let currentName = ModuleText.levelName(store.current.level)
    switch store.outcome {
    case .setUp:
      PrimaryButton(title: String(localized: "Continue")) { onSetUp?(store.proposed) }
    case .keep:
      PrimaryButton(title: String(localized: "Keep \(currentName)")) { dismiss() }
    case .stricterNow:
      PrimaryButton(title: String(localized: "Make stricter now")) {
        Task {
          await store.applyStricter()
          dismiss()
        }
      }
    case .needsLockPeriod:
      // M4-NeedsLockPeriod (LV-12, 2026-12-05): exactly three choices; never shown with a partner.
      StatusBanner(
        kind: .warning,
        title: String(
          localized:
            "You have no partner, so Lockdown needs a partner or a lock period (1 day to 1 year)."))
      ForEach(store.lockPeriodChoices, id: \.self) { choice in
        lockPeriodChoiceButton(choice)
      }
    case .weakening:
      StatusBanner(
        kind: .warning,
        title: String(localized: "This makes \(ModuleText.name(store.current)) less strict."),
        message: store.weakeningPrice)
      PrimaryButton(title: String(localized: "Continue")) {
        if let request = store.weakeningRequest { onWeakening(request) }
      }
      SecondaryButton(title: String(localized: "Keep \(currentName)")) { dismiss() }
    case .blocked(let message):
      StatusBanner(kind: .info, title: message)
      SecondaryButton(title: String(localized: "Keep \(currentName)")) { dismiss() }
    }
  }
}

extension M4LevelPickerView {
  @ViewBuilder fileprivate func lockPeriodChoiceButton(
    _ choice: LevelPickerStore.LockPeriodChoice
  ) -> some View {
    switch choice {
    case .addPartnerFirst:
      PrimaryButton(title: String(localized: "Add a partner first")) {
        if let onAddPartnerFirst {
          onAddPartnerFirst()
        } else {
          store.app.selectedTab = .partner
          dismiss()
        }
      }
    case .setLockPeriod:
      SecondaryButton(title: String(localized: "Set a lock period"), action: onChooseLockPeriod)
    case .lowerToCommit:
      SecondaryButton(title: String(localized: "Lower to Commit")) {
        if let onLowerToCommit {
          onLowerToCommit()
        } else {
          store.lowerToCommit()
        }
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M4-Default") {
    let model = PreviewData.model(.protected)
    M4LevelPickerView(
      store: LevelPickerStore(app: model, module: model.modules[.gaming] ?? .withDefaults(.gaming)),
      onWeakening: { _ in }, onChooseLockPeriod: {})
  }

  #Preview("M4-NeedsLockPeriod") {
    let model = PreviewData.model(.soloSocial)
    M4LevelPickerView(
      store: LevelPickerStore(
        app: model, module: model.modules[.social] ?? .withDefaults(.social), selected: .lockdown),
      onWeakening: { _ in }, onChooseLockPeriod: {})
  }

  #Preview("M4-Setup") {
    let model = PreviewData.model(.start)
    M4LevelPickerView(
      store: LevelPickerStore(app: model, draft: .withDefaults(.gaming)),
      onWeakening: { _ in }, onChooseLockPeriod: {}, onSetUp: { _ in })
  }

  #Preview("M4-NeedsLockPeriod-Setup") {
    let model = PreviewData.model(.start)
    M4LevelPickerView(
      store: LevelPickerStore(app: model, draft: .withDefaults(.gambling)),
      onWeakening: { _ in }, onChooseLockPeriod: {}, onAddPartnerFirst: {}, onLowerToCommit: {},
      onSetUp: { _ in })
  }

  #Preview("M4-Weakening") {
    let model = PreviewData.model(.protected)
    M4LevelPickerView(
      store: LevelPickerStore(
        app: model, module: model.modules[.gaming] ?? .withDefaults(.gaming), selected: .nudge),
      onWeakening: { _ in }, onChooseLockPeriod: {})
  }
#endif
