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
      PrimaryButtonLabel(title: title, isLoading: isLoading)
    }
    .buttonStyle(.borderedProminent)
    .tint(role == .destructive ? Color.emergencyFill : Color.primaryFill)
    .controlSize(.large)
    .disabled(!isEnabled || isLoading)
  }

  /// The label's colour: white on the fill while the button can be tapped, `secondaryText` on the system's pale
  /// disabled pill (which ignores the tint). White there was unreadable in light mode.
  static func labelColor(isEnabled: Bool) -> Color { isEnabled ? .white : .secondaryText }
}

/// `PrimaryButton`'s label. Its own view so it reads `isEnabled` from the environment: that covers the button's own
/// `isEnabled` / `isLoading` and a `.disabled` set by a parent.
private struct PrimaryButtonLabel: View {
  let title: String
  let isLoading: Bool
  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    let color = PrimaryButton.labelColor(isEnabled: isEnabled)
    HStack(spacing: 8) {
      if isLoading { ProgressView().tint(color) }
      Text(title)
    }
    // Explicit: white on `primaryFill` (or the dark red) is at least 4.5:1 in light, dark and Increase Contrast.
    // The system's own pairing was not: white on the accent was 3.5:1, and 1.9:1 in dark Increase Contrast.
    // Disabled, the fill is the system's grey pill and the label is `secondaryText` (see `labelColor`).
    .foregroundStyle(color)
    .frame(maxWidth: .infinity, minHeight: 44)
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
      SecondaryButtonLabel(title: title, isDestructive: role == .destructive)
    }
    .buttonStyle(.bordered)
    .controlSize(.large)
    .disabled(!isEnabled)
  }

  /// The label's colour. Enabled: the accent (nil = the button's own tint), or `errorText` for a destructive one
  /// (the system's red on its pale red pill is under 4.5:1). Disabled: `secondaryText`, the same as a disabled
  /// `PrimaryButton` (the system's own disabled label was 1.5:1 on its pill, almost invisible).
  static func labelColor(isEnabled: Bool, isDestructive: Bool) -> Color? {
    guard isEnabled else { return .secondaryText }
    return isDestructive ? .errorText : nil
  }
}

/// `SecondaryButton`'s label. Its own view so it reads `isEnabled` from the environment (the button's own
/// `isEnabled` and a `.disabled` set by a parent).
private struct SecondaryButtonLabel: View {
  let title: String
  let isDestructive: Bool
  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    let color = SecondaryButton.labelColor(isEnabled: isEnabled, isDestructive: isDestructive)
    Text(title)
      .foregroundStyle(color.map(AnyShapeStyle.init) ?? AnyShapeStyle(.tint))
      .frame(maxWidth: .infinity, minHeight: 44)
  }
}

extension Color {
  /// Primary button fill (`PrimaryButton`, every filled blue button): a fixed dark blue under **white** text.
  /// #0A5FD0 is 5.9:1 with white; Increase Contrast darkens it to #0050B8 (7.0:1). It does not follow the accent,
  /// because the accent is light in dark mode (text on dark surfaces) and white on it would be under 3:1.
  /// Interim, like `getHelp`: replaced by `brand.primary` once the direction is picked (D11).
  static let primaryFill = Color(
    UIColor { traits in
      traits.accessibilityContrast == .high
        ? UIColor(red: 0, green: 80 / 255, blue: 184 / 255, alpha: 1)
        : UIColor(red: 10 / 255, green: 95 / 255, blue: 208 / 255, alpha: 1)
    })

  /// Secondary **text** (explanations, captions, hints). The system's secondary label is only about 3.4:1 on white
  /// (NFR-8 asks 4.5:1 up to 17 pt), so this is the same grey with more ink: light #5F5F66 (6.3:1 on white, 5.7:1 on
  /// the grouped background, 5.2:1 on a grey card), dark #A4A4AC (6.9:1 on #1C1C1E, 5.6:1 on #2C2C2E). Increase
  /// Contrast: #48484D / #C2C2CA. Interim until `surface.onSurfaceSecondary` gets a brand value (D11).
  static let secondaryText = Color(
    UIColor { traits in
      let high = traits.accessibilityContrast == .high
      if traits.userInterfaceStyle == .dark {
        return high
          ? UIColor(red: 194 / 255, green: 194 / 255, blue: 202 / 255, alpha: 1)
          : UIColor(red: 164 / 255, green: 164 / 255, blue: 172 / 255, alpha: 1)
      }
      return high
        ? UIColor(red: 72 / 255, green: 72 / 255, blue: 77 / 255, alpha: 1)
        : UIColor(red: 95 / 255, green: 95 / 255, blue: 102 / 255, alpha: 1)
    })
}

extension ShapeStyle where Self == Color {
  /// `.foregroundStyle(.secondaryText)`: see `Color.secondaryText`.
  static var secondaryText: Color { Color.secondaryText }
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
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    switch style {
    case .prominent:
      let isLarge = dynamicTypeSize.isAccessibilitySize
      Button(action: action) {
        prominentLabel(isLarge: isLarge)
          .font(.headline)
          // Explicit: inside a List row the row tint would otherwise colour the icon (blue on pink).
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity, minHeight: 44)
          .padding(.horizontal, isLarge ? 0 : 8)
      }
      .buttonStyle(.borderedProminent)
      // A capsule's round ends cut into a two-line label, so the largest sizes get a rounded rectangle.
      .buttonBorderShape(isLarge ? .roundedRectangle(radius: Radius.l) : .capsule)
      .tint(.getHelp)
      .modifier(GetHelpAccessibility())
    case .link:
      Button(action: action) {
        linkLabel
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

  /// The link's label: icon and text in a plain row. The text takes the rest of the row and grows downwards, so
  /// "Hilfe holen" is never cut at AX5 (as a `Label` it wrapped early and lost the end of "Hilfe").
  private var linkLabel: some View {
    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
      Image(systemName: "lifepreserver")
      Text("Get help")
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  /// At accessibility sizes the icon sits above the text and the text takes the pill's full width, so "Get help"
  /// (or "Hilfe holen") wraps without being cut (it was clipped next to the icon at AX5).
  @ViewBuilder private func prominentLabel(isLarge: Bool) -> some View {
    if isLarge {
      VStack(spacing: Spacing.xxs) {
        Image(systemName: "lifepreserver")
        Text("Get help")
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
    } else {
      label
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
  /// Grows with the text size: at AX5 the glyph touched the first letter.
  @ScaledMetric(relativeTo: .caption) private var glyphSpacing: CGFloat = Spacing.xxs

  var body: some View {
    HStack(spacing: glyphSpacing) {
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
    .foregroundStyle(.secondaryText)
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
      // Decorative: the word carries the status (the symbol read as "Remove" / "Selected" in the tree).
      Image(systemName: Self.symbol(status)).foregroundStyle(Self.tint(status)).accessibilityHidden(
        true)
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
      // A banner that takes focus is the header of the state that just swapped in (X3-Saved, X5).
      content.accessibilityAddTraits(.isHeader).accessibilityFocused(binding)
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
        .foregroundStyle(.secondaryText)
        .accessibilityHidden(true)
      Text(title).font(.title3.bold())
      Text(message).foregroundStyle(.secondaryText)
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

/// `LabeledContent` whose value is `secondaryText` (4.5:1 or more) instead of the system's secondary label
/// (about 3.4:1 on white). Layout stays the system's.
struct ReadableLabeledContentStyle: LabeledContentStyle {
  func makeBody(configuration: Configuration) -> some View {
    LabeledContent {
      configuration.content.foregroundStyle(.secondaryText)
    } label: {
      configuration.label
    }
    .labeledContentStyle(.automatic)
  }
}

extension LabeledContentStyle where Self == ReadableLabeledContentStyle {
  static var readable: ReadableLabeledContentStyle { ReadableLabeledContentStyle() }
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
