import SwiftUI
import UngoonCore

/// M6 · Lock period.
struct M6LockPeriodView: View {
  @State private var store: LockPeriodStore
  @Environment(\.dismiss) private var dismiss
  /// Chip column width grows with the type size, so the grid falls back to one column at the largest sizes.
  @ScaledMetric(relativeTo: .body) private var chipMinWidth: CGFloat = 88
  var onChangeLevel: (() -> Void)?

  init(store: LockPeriodStore, onChangeLevel: (() -> Void)? = nil) {
    _store = State(initialValue: store)
    self.onChangeLevel = onChangeLevel
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          switch store.variant {
          case .choose: chooseContent
          case .active: activeContent
          case .ended: endedContent
          }
          if let error = store.errorText {
            StatusBanner(kind: .error, title: error)
          }
        }
        .padding()
      }
      .hearthGround()
      .navigationTitle(Text("Lock \(store.name)"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button {
            dismiss()
          } label: {
            // One wording in the add-module sheet (M4, M3 say "Cancel"); "Close" when opened from M2.
            if store.isDraft { Text("Cancel") } else { Text("Close") }
          }
        }
      }
      .alert(
        Text(store.confirmTitle),
        isPresented: $store.isConfirming
      ) {
        Button(role: .destructive) {
          // Setup (FL-01b): the add-module flow moves on to its next sheet by itself.
          Task { if await store.lock(), !store.isDraft { dismiss() } }
        } label: {
          Text("Lock")
        }
        Button(role: .cancel) {
        } label: {
          Text("Cancel")
        }
      } message: {
        Text("You can't undo this.")
      }
    }
  }

  private var chooseContent: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("For how long? You can't shorten or end it early.")
      chips(LockPeriodStore.presets, selection: $store.choice)
      if store.choice == .pickDate {
        DatePicker(selection: $store.pickedDate, in: store.dateRange) {
          Text("End")
        }
      }
      Text(store.endsText(store.newPeriod)).font(.headline)
      PrimaryButton(title: lockButtonTitle, isEnabled: store.newPeriod != nil) {
        store.isConfirming = true
      }
    }
  }

  private var lockButtonTitle: String {
    if case .days(let days) = store.choice {
      return String(localized: "Lock for \(days) days")
    }
    return String(localized: "Lock")
  }

  private var activeContent: some View {
    VStack(alignment: .leading, spacing: 16) {
      if let lock = store.activeLock {
        // A calendar line, never a lock glyph (feedback #9). VoiceOver: "Locked until 3 March 2027 at 14:00, 2 d
        // 3 h left".
        VStack(alignment: .leading, spacing: Spacing.xxs) {
          LockPeriodLine(until: lock.end, calendar: store.app.calendar, showsTime: true)
            .font(.headline)
          Text(store.timeLeftText).foregroundStyle(.secondaryText)
        }
        .accessibilityElement(children: .combine)
      }
      Text("Extend").font(.headline)
      chips(LockPeriodStore.extendPresets, selection: $store.extendChoice, prefix: "+")
      if store.extendChoice == .pickDate {
        DatePicker(selection: $store.pickedDate, in: store.dateRange) {
          Text("New end")
        }
      }
      Text(store.endsText(store.extendedPeriod)).foregroundStyle(.secondaryText)
      PrimaryButton(title: String(localized: "Extend"), isEnabled: store.extendedPeriod != nil) {
        Task { if await store.extend() { dismiss() } }
      }
      Text("There's no way to shorten or end a lock period. That's the point.")
        .font(.footnote)
        .foregroundStyle(.secondaryText)
    }
  }

  private var endedContent: some View {
    VStack(alignment: .leading, spacing: 16) {
      if let lock = store.module.lockPeriod {
        StatusBanner(
          kind: .success,
          title: String(localized: "Your lock ended on \(Fmt.day(lock.end, store.app.calendar))."))
      }
      Text("\(store.name) stays at Lockdown.")
      PrimaryButton(title: String(localized: "Start a new lock")) { store.startNew = true }
      if let onChangeLevel {
        SecondaryButton(title: String(localized: "Change level"), action: onChangeLevel)
      }
    }
  }

  private func chips(
    _ days: [Int], selection: Binding<LockPeriodStore.Choice>, prefix: String = ""
  ) -> some View {
    LazyVGrid(
      columns: [GridItem(.adaptive(minimum: chipMinWidth))], alignment: .leading, spacing: 8
    ) {
      ForEach(days, id: \.self) { value in
        chip(
          title: prefix + store.presetLabel(value),
          isSelected: selection.wrappedValue == .days(value),
          accessibility: prefix.isEmpty
            ? store.presetAccessibilityLabel(value) : store.extendAccessibilityLabel(value)
        ) { selection.wrappedValue = .days(value) }
      }
      chip(
        title: String(localized: "Pick a date"), isSelected: selection.wrappedValue == .pickDate,
        accessibility: String(localized: "Pick a date")
      ) { selection.wrappedValue = .pickDate }
    }
  }

  private func chip(
    title: String, isSelected: Bool, accessibility: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      // An unselected chip is a choice, not a disabled control: its label is the primary text colour (the grey
      // tint alone drew grey on grey, 3.2:1, the look of a disabled button). The selected chip is marked by more
      // than its hue (WCAG 1.4.1): a checkmark, semibold text and a 2 pt Sage border, as on the M4 cards. Sage vs
      // body text alone is only 2.4:1 (light) / 1.9:1 (dark) apart.
      HStack(spacing: 4) {
        if isSelected { Image(systemName: "checkmark").accessibilityHidden(true) }
        Text(title)
      }
      .fontWeight(isSelected ? .semibold : .regular)
      .foregroundStyle(isSelected ? Color.brand(.brandPrimary) : Color.hearthText)
      .frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.bordered)
    .buttonBorderShape(.roundedRectangle(radius: Radius.s))
    // The selected chip sits on opaque Mist (`surface.tint`) under a Mist wash, so its Sage label is the declared
    // pair brand.primary on surface.tint (5.2:1 light, ≥ 4.5:1 in all four appearances). A Sage wash over Oat drew
    // #D6DDD6 under Sage text: 4.48:1 in light.
    .tint(isSelected ? Color.brand(.surfaceTint) : Color.secondaryText)
    .background {
      if isSelected {
        RoundedRectangle(cornerRadius: Radius.s, style: .continuous).fill(Color.brand(.surfaceTint))
      }
    }
    .overlay {
      if isSelected {
        RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
          .strokeBorder(Color.brand(.brandPrimary), lineWidth: 2)
          .allowsHitTesting(false)
      }
    }
    .accessibilityLabel(Text(accessibility))
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M6-Choose") {
    let model = PreviewData.model(.soloSocial)
    M6LockPeriodView(store: LockPeriodStore(app: model, slot: .social, makesLockdown: true))
  }

  #Preview("M6-Choose-Setup") {
    let model = PreviewData.model(.start)
    M6LockPeriodView(
      store: LockPeriodStore(app: model, draft: .withDefaults(.gambling)) { _ in })
  }

  #Preview("M6-Active") {
    let model = PreviewData.model(.protected)
    M6LockPeriodView(store: LockPeriodStore(app: model, slot: .gambling))
  }

  #Preview("M6-Active · dark") {
    let model = PreviewData.model(.protected)
    M6LockPeriodView(store: LockPeriodStore(app: model, slot: .gambling))
      .preferredColorScheme(.dark)
  }

  #Preview("M6-Active · AX5") {
    let model = PreviewData.model(.protected)
    M6LockPeriodView(store: LockPeriodStore(app: model, slot: .gambling))
      .dynamicTypeSize(.accessibility5)
  }

  #Preview("M6-Ended") {
    let model = PreviewData.model(.lockEnded)
    M6LockPeriodView(store: LockPeriodStore(app: model, slot: .gambling), onChangeLevel: {})
  }
#endif
