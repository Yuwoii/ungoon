import SwiftUI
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
  /// Get help / SOS fill: a deep pink (#C2185B) that keeps white text at 5.9:1 in light and dark mode (WCAG AA 4.5:1
  /// for normal-size text; `.pink` is only about 3.5:1). Same colour for both buttons.
  static let getHelp = Color(red: 194 / 255, green: 24 / 255, blue: 91 / 255)
}

/// SOSButton (wireframes §2.1): pill, first element after the title on M1 (NFR-8, SO-1).
struct SOSButton: View {
  var fullWidth = false
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label {
        Text("SOS")
      } icon: {
        Image(systemName: "lifepreserver")
      }
      .font(.headline)
      // Explicit: inside a List row the row tint would otherwise colour the icon (blue on pink).
      .foregroundStyle(.white)
      .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 44)
      .padding(.horizontal, 8)
    }
    .buttonStyle(.borderedProminent)
    .buttonBorderShape(.capsule)
    .tint(.getHelp)
    .accessibilityLabel(Text("SOS. Get help with an urge now."))
  }
}

/// GetHelpButton (SO-1, Round 1 Step 2): "Get help" on every M1 variant, same label and destination everywhere.
/// `.compact` is drawn smaller (M1-Supporter), never hidden. Opens what `SOSButton` opens until Step 3 unifies X1.
struct GetHelpButton: View {
  var style: GetHelpStyle = .regular
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label {
        Text("Get help")
      } icon: {
        Image(systemName: "lifepreserver")
      }
      .font(style == .compact ? .subheadline.weight(.semibold) : .headline)
      // Explicit: inside a List row the row tint would otherwise colour the icon.
      .foregroundStyle(.white)
      .frame(maxWidth: style == .regular ? .infinity : nil, minHeight: 44)
      .padding(.horizontal, 8)
    }
    .buttonStyle(.borderedProminent)
    .buttonBorderShape(.capsule)
    .tint(.getHelp)
    .accessibilityLabel(Text("Get help. Support with an urge, right now."))
  }
}

/// LevelBadge: text + shape + colour, never colour alone (NFR-8). The level name stays on one line: it is never
/// truncated or broken inside the word. The badge claims its width before its neighbours (rows reflow around it,
/// see `ReflowStack`); only when even a full row is too narrow does the text scale down.
struct LevelBadge: View {
  let level: Level

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: ModuleText.levelSymbol(level))
        .foregroundStyle(ModuleText.levelTint(level))
      Text(ModuleText.levelName(level))
        .textCase(.uppercase)
        // Explicit: inside a Button row the text would otherwise take the accent colour.
        .foregroundStyle(Color.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
    .font(.caption.weight(.semibold))
    .padding(.horizontal, 8)
    .padding(.vertical, 4)
    .background(ModuleText.levelTint(level).opacity(0.15), in: Capsule())
    // Never squeezed vertically either: a short height offer would otherwise trigger the scale-down.
    .fixedSize(horizontal: false, vertical: true)
    .layoutPriority(1)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("Level \(ModuleText.levelName(level))"))
  }
}

/// The protection dot on module rows.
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

  static func tint(_ status: ProtectionStatus) -> Color {
    switch status {
    case .protected: .green
    case .notProtected: .red
    case .needsRepick, .changePending: .orange
    case .noTargets, .off, .needsAccess: .secondary
    }
  }
}

/// StatusBanner: info, success, warning or error, with an optional action; announced to VoiceOver on appear.
struct StatusBanner: View {
  enum Kind {
    case info, success, warning, error

    var symbol: String {
      switch self {
      case .info: "info.circle.fill"
      case .success: "checkmark.circle.fill"
      case .warning: "exclamationmark.triangle.fill"
      case .error: "xmark.octagon.fill"
      }
    }

    var tint: Color {
      switch self {
      case .info: .blue
      case .success: .green
      case .warning: .orange
      case .error: .red
      }
    }
  }

  let kind: Kind
  let title: String
  var message: String?
  var actionTitle: String?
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
        .foregroundStyle(kind.tint)
        .font(.title3)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 6) {
        Text(title).font(.headline)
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
    .background(kind.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    .fullWidthListSeparator()
    .accessibilityElement(children: .contain)
    .onAppear {
      AccessibilityNotification.Announcement(message.map { "\(title) \($0)" } ?? title).post()
    }
  }
}

/// EmptyState: symbol, title, one sentence, one button.
struct EmptyStateView: View {
  let symbol: String
  let title: String
  let message: String
  var actionTitle: String?
  var action: (() -> Void)?

  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: symbol)
        .font(.system(size: 48))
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

/// Decorative illustration (hidden from VoiceOver).
struct HeroSymbol: View {
  let name: String

  var body: some View {
    Image(systemName: name)
      .font(.system(size: 64))
      .foregroundStyle(.tint)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 8)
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

/// Level colours live with the views (ModuleText stays Foundation-only).
extension ModuleText {
  static func levelTint(_ level: Level) -> Color {
    switch level {
    case .nudge: .blue
    case .commit: .orange
    case .lockdown: .red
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
