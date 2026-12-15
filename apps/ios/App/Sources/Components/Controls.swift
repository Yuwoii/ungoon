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
    let button = Button(role: role, action: action) {
      PrimaryButtonLabel(title: title, isLoading: isLoading, isDestructive: role == .destructive)
    }
    // One style in every state: swapping styles with if/else would replace the Button whenever it turns on or off
    // (P2 "Send again" countdown, S6 / P8 loading), and VoiceOver focus would jump away from it.
    button
      .buttonStyle(.borderedProminent)
      .tint(role == .destructive ? Color.emergencyFill : Color.brand(HearthPaint.primaryButton.fill))
      .controlSize(.large)
      .disabled(!isEnabled || isLoading)
  }

  /// The label's colour. Enabled: `brand.onPrimary` on Sage (white in light, #1E1916 on light sage in dark), or white
  /// on the dark fault red for a destructive button. Disabled: `HearthPaint.disabledButtonLabel` (body text), which
  /// the system fades on its pale disabled pill; white there was unreadable in light mode.
  static func labelColor(isEnabled: Bool, isDestructive: Bool = false) -> Color {
    guard isEnabled else { return Color.brand(HearthPaint.disabledButtonLabel) }
    return isDestructive ? .white : Color.brand(HearthPaint.primaryButton.label)
  }
}

/// `PrimaryButton`'s label. Its own view so it reads `isEnabled` from the environment: that covers the button's own
/// `isEnabled` / `isLoading` and a `.disabled` set by a parent.
private struct PrimaryButtonLabel: View {
  let title: String
  let isLoading: Bool
  let isDestructive: Bool
  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    let color = PrimaryButton.labelColor(isEnabled: isEnabled, isDestructive: isDestructive)
    HStack(spacing: 8) {
      if isLoading { ProgressView().tint(color) }
      Text(title)
    }
    // Explicit: `brand.onPrimary` on Sage is 6.2:1 (light) to 10.7:1 (dark + Increase Contrast), white on the dark
    // fault red at least 6.5:1 (§2.2). The system's own pairing does not follow the tokens (white on a light-sage
    // fill in dark mode would be under 3:1). Disabled, the system fades the label on its pale pill, so it starts
    // from body text (see `labelColor`).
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
    let button = Button(role: role, action: action) {
      SecondaryButtonLabel(title: title, isDestructive: role == .destructive)
    }
    // One style in every state (see `PrimaryButton`: a style swap would move VoiceOver focus).
    button
      .buttonStyle(.bordered)
      .controlSize(.large)
      .disabled(!isEnabled)
  }

  /// The label's colour. Enabled: the accent (nil = the button's own tint), or `errorText` for a destructive one
  /// (the system's red on its pale red pill is under 4.5:1). Disabled: `HearthPaint.disabledButtonLabel`, the same
  /// as a disabled `PrimaryButton` (the system's own disabled label was 1.5:1 on its pill, almost invisible).
  static func labelColor(isEnabled: Bool, isDestructive: Bool) -> Color? {
    guard isEnabled else { return Color.brand(HearthPaint.disabledButtonLabel) }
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

/// A pill that does not cut a two-line label: a capsule, or a `Radius.l` rounded rectangle at accessibility sizes
/// (as `GetHelpButton` does).
private func hearthPill(isLarge: Bool) -> AnyShape {
  isLarge ? AnyShape(RoundedRectangle(cornerRadius: Radius.l, style: .continuous)) : AnyShape(Capsule())
}

/// StatusBanner's action: Sage on an opaque card pill. The system `.bordered` pill is a translucent grey that mixed
/// with the banner's 12 % status tint, and Sage on that mix was 4.3–4.4:1 (M1-NoAccess, P1-NotificationsOff,
/// X4-ImportFailed). On the card it is the declared pair: 6.2:1 (light) to 9.3:1 (dark + IC) in every banner kind.
private struct BannerActionButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    BannerActionBody(label: configuration.label, isPressed: configuration.isPressed)
  }
}

private struct BannerActionBody: View {
  let label: ButtonStyleConfiguration.Label
  let isPressed: Bool
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let shape = hearthPill(isLarge: dynamicTypeSize.isAccessibilitySize)
    label
      .foregroundStyle(BrandColor(isEnabled ? HearthPaint.bannerAction.label : HearthPaint.secondaryText))
      .multilineTextAlignment(.leading)
      .padding(.horizontal, Spacing.m)
      .padding(.vertical, Spacing.xs)
      .frame(minWidth: 44, minHeight: 44)
      .background(BrandColor(HearthPaint.bannerAction.fill), in: shape)
      .contentShape(shape)
      .opacity(isPressed ? 0.7 : 1)
  }
}

extension Text {
  /// A `TextField` prompt in `secondaryText` (5.9:1 on the field's card fill in light, 8.2:1 in dark); the system
  /// placeholder grey is under 4.5:1. `TextField("…", text: $x, prompt: Text("…").fieldPrompt())`.
  func fieldPrompt() -> Text {
    foregroundStyle(Color.secondaryText)
  }
}

extension View {
  /// The Hearth text-input box (§2.2 "inputs": `Radius.m`): body text on the card colour with a 1 pt quiet-text
  /// boundary (at least 5.5:1 against the card and the ground in every appearance, so the field is found: non-text
  /// 3:1), at least 44 pt high. Replaces `.textFieldStyle(.roundedBorder)` and bare system fields; on a `TextEditor`
  /// also add `.scrollContentBackground(.hidden)` at the call site so the card fill shows.
  func hearthField() -> some View {
    modifier(HearthFieldModifier())
  }
}

private struct HearthFieldModifier: ViewModifier {
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
    content
      .textFieldStyle(.plain)
      .foregroundStyle(BrandColor(HearthPaint.field.label))
      .padding(.horizontal, Spacing.s)
      .padding(.vertical, Spacing.xs)
      .frame(minHeight: 44)
      .background(BrandColor(HearthPaint.field.fill), in: shape)
      .overlay { shape.strokeBorder(BrandColor(HearthPaint.fieldBorder), lineWidth: 1) }
  }
}

extension Color {
  /// Secondary **text** (explanations, captions, hints): Hearth `surface.onSurfaceSecondary` (Stone #6E625A in light,
  /// #C9BDB2 in dark; #5A4F48 / #DDD3CA with Increase Contrast). At least 5.0:1 on the ground, cards and Mist tiles
  /// (§2.2), and 5.3:1 on the system grouped background of unstyled sheets. Replaces the interim darker grey of
  /// build 2.
  static var secondaryText: Color { Color.brand(HearthPaint.secondaryText) }

  /// "Get help" as a fill (`GetHelpButton` `.prominent`): Ember (`brand.accent`, #A2442E; #E8907A in dark). Used for
  /// nothing else (§2.2). Replaces the interim deep pink (#C2185B).
  static var getHelp: Color { Color.brand(HearthPaint.getHelpProminent.fill) }

  /// "Get help" as **text** (`GetHelpButton` `.link`): the same Ember token, 5.7:1 on the light ground and 7.2:1 on the
  /// dark one (§2.2).
  static var getHelpText: Color { Color.brand(HearthPaint.getHelpLink) }

  /// Body text: the system label colour (owner decision 2026-12-07: body text stays system, not Cocoa/Oat; it follows
  /// dark mode, Increase Contrast and the system's own controls). For places that must set it explicitly (inside a
  /// Button or NavigationLink the text would otherwise take the accent colour).
  static var bodyText: Color { .primary }

  /// Text and symbols on the Ember fill: white in light, #1E1916 in dark (6.2:1 / 7.2:1).
  static var onGetHelp: Color { Color.brand(HearthPaint.getHelpProminent.label) }
}

extension ShapeStyle where Self == Color {
  /// `.foregroundStyle(.secondaryText)`: see `Color.secondaryText`.
  static var secondaryText: Color { Color.secondaryText }
}

extension Color {
  /// Error **text** at small sizes (counters, footnotes, destructive labels); a fault, so it stays red (NFR-8 "red
  /// only for faults"). Values in `ErrorTextPalette`: #B3261E / #8C1D18 (IC) in light, #FF8A80 / #FFA59E (IC) in
  /// dark. Plain system red is only about 3.6:1 on white and 4.44:1 on the dark Cocoa rows (#2B2521).
  static let errorText = Color(
    UIColor { traits in
      let rgb = ErrorTextPalette.value(
        isDark: traits.userInterfaceStyle == .dark, isIncreasedContrast: traits.accessibilityContrast == .high)
      return UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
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
/// - `.prominent`: a pill in Ember (`brand.accent`): white on #A2442E in light, #1E1916 on #E8907A in dark (M1,
///   M7-Denied, T6, later S8-Offline / S9-NoAnswer).
/// - `.link`: a row or text link in the same Ember (M1-Supporter, where it is drawn smaller but never hidden; M2;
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
          // Explicit: inside a List row the row tint would otherwise colour the icon (Sage on Ember).
          .foregroundStyle(Color.onGetHelp)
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

/// The level's one-line description (issue 11 §4), shown under the level name or badge. It wraps instead of
/// truncating at large text sizes.
struct LevelDescription: View {
  let level: Level

  var body: some View {
    Text(ModuleText.levelDescription(level))
      .font(.footnote)
      .foregroundStyle(.secondaryText)
      .multilineTextAlignment(.leading)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// LevelBadge: the level word + its level dots (`LevelGlyph`) in Sage (`level.*`); text + number of dots + colour,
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
        .foregroundStyle(BrandColor(HearthPaint.levelBadge.label))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
    .font(.caption.weight(.semibold))
    .padding(.horizontal, Spacing.xs)
    .padding(.vertical, Spacing.xxs)
    .background(BrandColor(HearthPaint.levelBadge.fill), in: Capsule())
    // Never squeezed vertically either: a short height offer would otherwise trigger the scale-down.
    .fixedSize(horizontal: false, vertical: true)
    .layoutPriority(1)
    .accessibilityElement(children: .ignore)
    // The word only; `LevelGlyph` is hidden (`LevelBadgeAccessibility`).
    .accessibilityLabel(Text(verbatim: LevelBadgeAccessibility.label(level)))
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

  /// The symbol's colour: the status colour's Increase Contrast variant (`graphicColor`), so the "Protected" check is
  /// 4.5:1 on a white card instead of 2.2:1 (NFR-8 graphics ≥ 3:1).
  static func tint(_ status: ProtectionStatus) -> Color { StatusTone(status).graphicColor }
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
        // The IC variant: plain orange / green on their own 12 % tint were about 2:1 in light (now 3.6:1 or more).
        .foregroundStyle(kind.tone.graphicColor)
        .font(.title3)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(.headline).modifier(OptionalAccessibilityFocus(binding: focus))
        if let message { Text(message).font(.subheadline) }
        if let actionTitle, let action {
          Button(action: action) {
            Text(actionTitle)
          }
          .buttonStyle(BannerActionButtonStyle())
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

/// EmptyState (§2.1, Hearth): the SF Symbol in Sage on a Mist tile, title, one sentence, one button. The tile scales
/// with the text (64 pt with a 32 pt symbol at the default size).
struct EmptyStateView: View {
  let symbol: String
  let title: String
  let message: String
  var actionTitle: String?
  var action: (() -> Void)?
  @ScaledMetric(relativeTo: .largeTitle) private var tileSide: CGFloat = 64

  var body: some View {
    VStack(spacing: Spacing.s) {
      Image(systemName: symbol)
        .font(.system(size: tileSide / 2, weight: .medium))
        .foregroundStyle(BrandColor(HearthPaint.iconTile.label))
        .frame(width: tileSide, height: tileSide)
        .background(
          BrandColor(HearthPaint.iconTile.fill),
          in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous)
        )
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
      .font(.system(size: size, weight: .medium))
      .foregroundStyle(BrandColor(HearthPaint.mark))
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
      // §2.2: toggles are tinted `brand.primary` (Sage). The AccentColor asset does not reach a UISwitch, which would
      // stay the system green of `status.ok`.
      .tint(Color.brand(.brandPrimary))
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

/// The system Paste button's tint (P4, squad Join; NFR-8). The control always draws a white label and dims its tint in
/// dark mode: the light-sage accent gave 3.0:1. So it is tinted with `brand.primary` as it resolves in LIGHT mode, in
/// either colour scheme (Increase Contrast still applies): white on #2F6B5E is 6.2:1, on the Increase Contrast #24564B
/// 8.4:1 (darker still where the system dims it in dark).
/// A plain sRGB colour, not a trait-resolved one: the system Paste control draws its own label and is not documented
/// to follow a dynamic colour provider.
struct PasteButtonTint: ViewModifier {
  @Environment(\.colorSchemeContrast) private var colorSchemeContrast

  func body(content: Content) -> some View {
    content.tint(Self.color(increasedContrast: colorSchemeContrast == .increased))
  }

  nonisolated static func color(increasedContrast: Bool) -> Color {
    Color(
      BrandResolver.resolve(
        HearthPaint.primaryButton.fill,
        appearance: BrandResolver.appearance(isDark: false, isIncreasedContrast: increasedContrast)))
  }
}

extension View {
  /// `PasteButton(...).pasteButtonTint()`: see `PasteButtonTint`.
  func pasteButtonTint() -> some View { modifier(PasteButtonTint()) }
}
