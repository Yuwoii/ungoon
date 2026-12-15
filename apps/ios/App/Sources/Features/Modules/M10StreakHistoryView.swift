import SwiftUI
import UngoonCore

/// M10 · Streak history (R2-5): the 90-day calendar per module, the user's own counts and reasons. On the device only
/// (D7): nothing on this screen is ever sent. Pushed from M2's "History" row and from M1's "Streak history" action.
struct M10StreakHistoryView: View {
  @State private var store: StreakHistoryStore
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  init(store: StreakHistoryStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    List {
      Group {
        if store.showsPicker {
          Section { picker }
        }
        switch store.variant {
        case .empty:
          Section {
            EmptyStateView(
              symbol: "calendar",
              title: String(localized: "No days yet."),
              message: String(localized: "Your first day counts from midnight tonight."))
          }
        case .loaded:
          calendarSection
          countsSection
          reasonsSection
        }
      }
      .hearthRows()
    }
    .hearthGround()
    .labeledContentStyle(.readable)
    .navigationTitle(Text("Streaks"))
    .navigationBarTitleDisplayMode(.inline)
  }

  // MARK: Picker

  @ViewBuilder private var picker: some View {
    let selection = Binding(get: { store.slot }, set: { store.selectedSlot = $0 })
    // Segmented while the names fit (up to three, not at accessibility sizes); a menu otherwise.
    if store.slots.count <= 3 && !dynamicTypeSize.isAccessibilitySize {
      Picker(selection: selection) {
        ForEach(store.slots, id: \.self) { slot in
          Text(verbatim: store.name(for: slot)).tag(slot)
        }
      } label: {
        Text("Module")
      }
      .pickerStyle(.segmented)
    } else {
      Picker(selection: selection) {
        ForEach(store.slots, id: \.self) { slot in
          Text(verbatim: store.name(for: slot)).tag(slot)
        }
      } label: {
        Text("Module")
      }
      .pickerStyle(.menu)
    }
  }

  // MARK: Calendar

  private var calendarSection: some View {
    let history = store.history
    return Section {
      Text(store.summaryLine)
        .font(.headline)
        .accessibilityLabel(Text(store.summarySpoken))
      if dynamicTypeSize.isAccessibilitySize {
        // At accessibility sizes the grid becomes a list (wireframes §8 Dynamic Type).
        ForEach(history.shownWeeks) { week in
          WeekList(week: week, store: store)
        }
      } else {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
          WeekdayHeader(initials: store.weekdayInitials)
          ForEach(history.shownWeeks) { week in
            WeekRow(week: week, store: store)
          }
        }
        .padding(.vertical, Spacing.xxs)
      }
      Legend(states: store.legendStates)
      if history.days.contains(where: \.protectionWasOff) {
        Text("✕ with “Protection was off”: Screen Time access was switched off that day.")
          .font(.footnote)
          .foregroundStyle(.secondaryText)
      }
    } header: {
      Text("Last 90 days").foregroundStyle(.secondaryText)
    }
  }

  // MARK: Counts (UR-6)

  private var countsSection: some View {
    Section {
      LabeledContent {
        Text(StreakHistoryStore.countsLine(store.counts7))
      } label: {
        Text("Last 7 days")
      }
      LabeledContent {
        Text(StreakHistoryStore.countsLine(store.counts30))
      } label: {
        Text("Last 30 days")
      }
    } header: {
      Text("Opens and requests").foregroundStyle(.secondaryText)
    } footer: {
      Text("Counted on this phone. Your partner sees requests, approvals and denials, never your reasons.")
        .foregroundStyle(.secondaryText)
    }
  }

  // MARK: Reasons (on the device only)

  private var reasonsSection: some View {
    Section {
      let reasons = store.reasons
      if reasons.isEmpty {
        Text("No reasons in the last 90 days.").foregroundStyle(.secondaryText)
      } else {
        ForEach(reasons) { reason in
          VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(spacing: Spacing.xs) {
              Text(verbatim: reason.when)
              if reason.isExtension {
                Text("· extension")
              }
            }
            .font(.subheadline)
            .foregroundStyle(.secondaryText)
            Text(verbatim: reason.quoted)
              .fixedSize(horizontal: false, vertical: true)
          }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(
            Text(
              verbatim: reason.isExtension
                ? "\(reason.whenSpoken), \(String(localized: "extension")), \(reason.quoted)"
                : "\(reason.whenSpoken), \(reason.quoted)"))
        }
      }
    } header: {
      Text(verbatim: store.reasonsHeader).foregroundStyle(.secondaryText)
    }
  }
}

/// One state as a symbol (the shape differs per state, so colour is never the only cue).
private struct DaySymbol: View {
  let state: HistoryDayState
  @ScaledMetric(relativeTo: .body) private var side: CGFloat = 22

  var body: some View {
    Image(systemName: StreakHistoryStore.symbol(state))
      .font(.system(size: state == .off ? side * 0.3 : side * 0.75, weight: .semibold))
      .foregroundStyle(color)
      .frame(width: side, height: side)
  }

  private var color: AnyShapeStyle {
    switch state {
    case .clean, .assisted: AnyShapeStyle(BrandColor(.brandPrimary))
    case .broken: AnyShapeStyle(Color.bodyText)
    case .off, .noRecord: AnyShapeStyle(Color.secondaryText)
    }
  }
}

/// The weekday initials over the grid. Decorative: each day's own label names its date.
private struct WeekdayHeader: View {
  let initials: [String]

  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(initials.enumerated()), id: \.offset) { _, initial in
        Text(verbatim: initial)
          .font(.caption2.weight(.semibold))
          .foregroundStyle(.secondaryText)
          .frame(maxWidth: .infinity)
      }
    }
    .accessibilityHidden(true)
  }
}

/// One calendar row. VoiceOver reads the week's summary on the row and each day on its own
/// ("1 December 2026, clean").
private struct WeekRow: View {
  let week: HistoryWeek
  let store: StreakHistoryStore

  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(week.cells.enumerated()), id: \.offset) { _, cell in
        Group {
          if let day = cell {
            VStack(spacing: 2) {
              DaySymbol(state: day.state)
              Text(verbatim: StreakHistoryStore.dayNumber(day.day))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondaryText)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: store.dayLabel(day)))
          } else {
            Color.clear.accessibilityHidden(true)
          }
        }
        .frame(maxWidth: .infinity)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(verbatim: store.weekLabel(week)))
  }
}

/// A calendar row at accessibility sizes: the week's summary, then one line per day (symbol and word).
private struct WeekList: View {
  let week: HistoryWeek
  let store: StreakHistoryStore

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text(verbatim: store.weekLabel(week))
        .font(.headline)
        .fixedSize(horizontal: false, vertical: true)
      ForEach(week.days) { day in
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
          DaySymbol(state: day.state).accessibilityHidden(true)
          Text(verbatim: store.dayLabel(day))
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
      }
    }
    .accessibilityElement(children: .contain)
  }
}

/// ■ clean ◩ assisted ✕ broken · off (plus "no record" when the grid shows one).
private struct Legend: View {
  let states: [HistoryDayState]

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Spacing.s) { items }
      VStack(alignment: .leading, spacing: Spacing.xxs) { items }
    }
    .font(.footnote)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private var items: some View {
    ForEach(states, id: \.self) { state in
      HStack(spacing: Spacing.xxs) {
        DaySymbol(state: state).accessibilityHidden(true)
        Text(verbatim: StreakHistoryStore.word(state))
      }
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("M10-Loaded") {
    let model = PreviewData.streakHistoryModel()
    NavigationStack { M10StreakHistoryView(store: StreakHistoryStore(app: model, slot: .gaming)) }
  }

  #Preview("M10-Empty") {
    let model = PreviewData.streakHistoryModel(empty: true)
    NavigationStack { M10StreakHistoryView(store: StreakHistoryStore(app: model, slot: .gaming)) }
  }
#endif
