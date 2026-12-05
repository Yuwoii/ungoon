import SwiftUI
import UIKit
import UngoonCore

/// `[[ Label ]]`: filled, full width, ≥ 44 pt (wireframes §2).
struct PrimaryButton: View {
  let title: String
  var isEnabled = true
  var isLoading = false
  var role: ButtonRole?
  let action: () -> Void

  var body: some View {
    Button(role: role, action: action) {
      HStack(spacing: 8) {
        if isLoading { ProgressView() }
        Text(title)
      }
      .frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.borderedProminent)
    .controlSize(.large)
    .disabled(!isEnabled || isLoading)
  }
}

/// `[ Label ]`: bordered, full width, ≥ 44 pt.
struct SecondaryButton: View {
  let title: String
  var isEnabled = true
  var role: ButtonRole?
  let action: () -> Void

  var body: some View {
    Button(role: role, action: action) {
      Text(title).frame(maxWidth: .infinity, minHeight: 44)
    }
    .buttonStyle(.bordered)
    .controlSize(.large)
    .disabled(!isEnabled)
  }
}

extension Color {
  /// Get help fill: a deep pink (#C2185B) that keeps white text at 5.9:1 in light and dark mode (WCAG AA 4.5:1 for
  /// normal-size text; `.pink` is only about 3.5:1). Stays until the Step 5 tokens.
  static let getHelp = Color(red: 194 / 255, green: 24 / 255, blue: 91 / 255)

  /// Get help as **text** (`GetHelpButton` `.link`): the same deep pink on light backgrounds (5.9:1 on white), a
  /// lighter pink (#FF6FA3, about 6.5:1 on the dark grouped cell #1C1C1E) on dark ones, where #C2185B would be only
  /// about 3:1. Increase Contrast darkens / lightens it further.
  static let getHelpText = Color(
    UIColor { traits in
      let high = traits.accessibilityContrast == .high
      if traits.userInterfaceStyle == .dark {
        return high
          ? UIColor(red: 1, green: 156 / 255, blue: 192 / 255, alpha: 1)
          : UIColor(red: 1, green: 111 / 255, blue: 163 / 255, alpha: 1)
      }
      return high
        ? UIColor(red: 150 / 255, green: 14 / 255, blue: 68 / 255, alpha: 1)
        : UIColor(red: 194 / 255, green: 24 / 255, blue: 91 / 255, alpha: 1)
    })
}

extension Color {
  /// Error **text** at small sizes (counters, footnotes): system red on white is only about 3.6:1. Light: #B3261E
  /// (about 6.5:1 on white; #8C1D18 under Increase Contrast). Dark: system red, which is above 4.5:1 on black.
  static let errorText = Color(
    UIColor { traits in
      if traits.userInterfaceStyle == .dark { return .systemRed }
      return traits.accessibilityContrast == .high
        ? UIColor(red: 140 / 255, green: 29 / 255, blue: 24 / 255, alpha: 1)
        : UIColor(red: 179 / 255, green: 38 / 255, blue: 30 / 255, alpha: 1)
    })

  /// Emergency call fill (X1 footer "Call 144" / "Call 112"): a dark red (#B3261E) under **white** text, about 6.5:1
  /// in light and dark mode (system red text on a pale red `.bordered` fill was only about 3.2:1). Increase Contrast
  /// darkens it to #8C1D18 (about 9:1).
  static let emergencyFill = Color(
    UIColor { traits in
      traits.accessibilityContrast == .high
        ? UIColor(red: 140 / 255, green: 29 / 255, blue: 24 / 255, alpha: 1)
        : UIColor(red: 179 / 255, green: 38 / 255, blue: 30 / 255, alpha: 1)
    })
}

/// GetHelpButton (wireframes §2.1, SO-1, Round 1 Step 3): the **only** help entry, with the same label ("Get help"),
/// icon (lifebuoy) and destination (X1 · Get help, `AppModel.openHelp`) everywhere. Replaces the old SOS pill.
///
/// - `.prominent`: a pill, white on deep pink (M1, M7-Denied, T6, later S8-Offline / S9-NoAnswer).
/// - `.link`: a row or text link in the same pink (M1-Supporter, where it is drawn smaller but never hidden; M2;
///   M7; T1).
///
/// VoiceOver reads "Get help. Tools for a strong urge, your partner and helplines." (label, then hint, so Voice
/// Control still answers to "Get help"). Hit area 44 pt or more in both styles.
struct GetHelpButton: View {
  var style: GetHelpStyle = .prominent
  let action: () -> Void

  var body: some View {
    switch style {
    case .prominent:
      Button(action: action) {
        label
          .font(.headline)
          // Explicit: inside a List row the row tint would otherwise colour the icon (blue on pink).
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity, minHeight: 44)
          .padding(.horizontal, 8)
      }
      .buttonStyle(.borderedProminent)
      .buttonBorderShape(.capsule)
      .tint(.getHelp)
      .modifier(GetHelpAccessibility())
    case .link:
      Button(action: action) {
        label
          .font(.body.weight(.semibold))
          .foregroundStyle(Color.getHelpText)
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          .contentShape(Rectangle())
      }
      // Borderless: inside a List row only the button reacts, and the row keeps its own look.
      .buttonStyle(.borderless)
      .modifier(GetHelpAccessibility())
    }
  }

  private var label: some View {
    Label {
      Text("Get help")
    } icon: {
      Image(systemName: "lifepreserver")
    }
  }
}

/// The one VoiceOver wording for every GetHelpButton (wireframes §2.1).
private struct GetHelpAccessibility: ViewModifier {
  func body(content: Content) -> some View {
    content
      .accessibilityLabel(Text("Get help"))
      .accessibilityHint(Text("Tools for a strong urge, your partner and helplines."))
  }
}

/// LevelBadge: the level word + its ring glyph (`LevelGlyph`) in the interim `level.*` colour; text + shape + colour,
/// never colour alone (NFR-8), and never red (red is for faults only). The level name stays on one line: it is never
/// truncated or broken inside the word. The badge claims its width before its neighbours (rows reflow around it,
/// see `ReflowStack`); only when even a full row is too narrow does the text scale down.
struct LevelBadge: View {
  let level: Level

  var body: some View {
    HStack(spacing: Spacing.xxs) {
      LevelGlyph(level: level)
      Text(ModuleText.levelName(level))
        .textCase(.uppercase)
        // Explicit: inside a Button row the text would otherwise take the accent colour.
        .foregroundStyle(Color.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
    .font(.caption.weight(.semibold))
    .padding(.horizontal, Spacing.xs)
    .padding(.vertical, Spacing.xxs)
    .background(Color.brand(BrandToken.level(level)).opacity(0.12), in: Capsule())
    // Never squeezed vertically either: a short height offer would otherwise trigger the scale-down.
    .fixedSize(horizontal: false, vertical: true)
    .layoutPriority(1)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("Level \(ModuleText.levelName(level))"))
  }
}

/// The lock-period line (06 Wireframes §2, feedback #9): a calendar glyph + "Locked until 3 Mar 2027" in secondary
/// style. A lock period is never a lock glyph, so it can't read as a second level marker next to the LevelBadge.
/// VoiceOver: "Locked until 3 March 2027".
struct LockPeriodLine: View {
  let until: Date
  let calendar: Calendar
  /// With the time ("…, 14:00"): M6 and M7, where the exact end matters.
  var showsTime = false

  var body: some View {
    Label {
      Text(
        verbatim: showsTime
          ? ModuleBadgeContent.lockedUntilTimeText(until, calendar)
          : ModuleBadgeContent.lockedUntilText(until, calendar))
    } icon: {
      Image(systemName: ModuleBadgeContent.lockLineSymbol)
    }
    .foregroundStyle(.secondary)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      Text(
        verbatim: showsTime
          ? ModuleBadgeContent.lockedUntilTimeSpoken(until, calendar)
          : ModuleBadgeContent.lockedUntilSpoken(until, calendar)))
  }
}

/// The protection dot on module rows. System status colours; red only for "Not protected" (a fault).
struct ProtectionDot: View {
  let status: ProtectionStatus

  var body: some View {
    Label {
      Text(Self.text(status))
    } icon: {
      Image(systemName: Self.symbol(status)).foregroundStyle(Self.tint(status))
    }
    .font(.caption)
  }

  static func text(_ status: ProtectionStatus) -> String { status.label }

  static func symbol(_ status: ProtectionStatus) -> String {
    switch status {
    case .protected: "checkmark.circle.fill"
    case .notProtected: "exclamationmark.triangle.fill"
    case .needsRepick: "arrow.triangle.2.circlepath"
    case .noTargets: "circle.dashed"
    case .off, .needsAccess: "minus.circle"
    case .changePending: "clock"
    }
  }

  static func tint(_ status: ProtectionStatus) -> Color { StatusTone(status).color }
}

/// StatusBanner: info, success, warning or error, with an optional action; announced to VoiceOver on appear.
/// System status colours: info is neutral (it no longer borrows a level colour), red only for `.error`.
struct StatusBanner: View {
  typealias Kind = StatusBannerKind

  let kind: Kind
  let title: String
  var message: String?
  var actionTitle: String?
  /// When set, the title takes VoiceOver focus on appear (a screen whose content swaps in place, e.g. X3-Saved, X5)
  /// instead of being announced: focus moving to it speaks it anyway.
  var focus: AccessibilityFocusState<Bool>.Binding?
  var action: (() -> Void)?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    // At accessibility sizes the symbol sits above the text, so the text gets the full width.
    let layout =
      dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    layout {
      Image(systemName: kind.symbol)
        .foregroundStyle(kind.tone.color)
        .font(.title3)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(.headline).modifier(OptionalAccessibilityFocus(binding: focus))
        if let message { Text(message).font(.subheadline) }
        if let actionTitle, let action {
          Button(action: action) {
            Text(actionTitle).frame(minHeight: 44)
          }
          .buttonStyle(.bordered)
        }
      }
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(kind.tone.color.opacity(0.12), in: RoundedRectangle(cornerRadius: Radius.m))
    .fullWidthListSeparator()
    .accessibilityElement(children: .contain)
    .onAppear {
      if let focus {
        focus.wrappedValue = true
      } else {
        AccessibilityNotification.Announcement(message.map { "\(title) \($0)" } ?? title).post()
      }
    }
  }
}

/// `.accessibilityFocused(_:)` only when a binding is given.
private struct OptionalAccessibilityFocus: ViewModifier {
  let binding: AccessibilityFocusState<Bool>.Binding?

  func body(content: Content) -> some View {
    if let binding {
      content.accessibilityFocused(binding)
    } else {
      content
    }
  }
}

/// EmptyState: symbol, title, one sentence, one button. The symbol scales with the text (48 pt at the default size).
struct EmptyStateView: View {
  let symbol: String
  let title: String
  let message: String
  var actionTitle: String?
  var action: (() -> Void)?
  @ScaledMetric(relativeTo: .largeTitle) private var symbolSize: CGFloat = 48

  var body: some View {
    VStack(spacing: Spacing.s) {
      Image(systemName: symbol)
        .font(.system(size: symbolSize))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
      Text(title).font(.title3.bold())
      Text(message).foregroundStyle(.secondary)
      if let actionTitle, let action {
        PrimaryButton(title: actionTitle, action: action)
      }
    }
    .multilineTextAlignment(.center)
    .padding()
    .frame(maxWidth: .infinity)
  }
}

/// LoadingRow: ⟳ plus a verb.
struct LoadingRow: View {
  let verb: String

  var body: some View {
    HStack(spacing: 12) {
      ProgressView()
      Text(verb)
    }
    .frame(maxWidth: .infinity, minHeight: 44)
    .accessibilityElement(children: .combine)
  }
}

/// Decorative illustration (hidden from VoiceOver). Scales with the text (64 pt at the default size).
struct HeroSymbol: View {
  let name: String
  @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 64

  var body: some View {
    Image(systemName: name)
      .font(.system(size: size))
      .foregroundStyle(.tint)
      .frame(maxWidth: .infinity)
      .padding(.vertical, Spacing.xs)
      .accessibilityHidden(true)
  }
}

/// CountdownText: refreshes at most once a minute (wireframes §2.1); the time comes from the model's trusted clock.
struct CountdownText: View {
  let until: Date
  let now: () -> Date

  var body: some View {
    TimelineView(.periodic(from: .now, by: 60)) { _ in
      let seconds = Int(until.timeIntervalSince(now()).rounded(.up))
      Text(String(localized: "\(Fmt.duration(seconds: seconds)) left"))
    }
  }
}

/// A system `Toggle` that assistive technology sees as exactly one switch with a label and a value.
///
/// A plain `Toggle` puts its `UISwitch` into the accessibility tree a second time, as an unlabelled switch
/// inside the labelled one (measured on iOS 26.3). The representation replaces both with a single element.
struct SwitchRow<Label: View>: View {
  @Binding var isOn: Bool
  /// What VoiceOver reads ("Social, Nudge"); the visible label can be richer.
  let accessibilityLabel: Text
  @ViewBuilder let label: Label

  var body: some View {
    Toggle(isOn: $isOn) { label }
      .accessibilityRepresentation {
        Toggle(isOn: $isOn) { accessibilityLabel }
      }
  }
}

extension SwitchRow where Label == Text {
  /// A switch whose visible label is also what VoiceOver reads.
  init(isOn: Binding<Bool>, title: Text) {
    self.init(isOn: isOn, accessibilityLabel: title) { title }
  }
}
