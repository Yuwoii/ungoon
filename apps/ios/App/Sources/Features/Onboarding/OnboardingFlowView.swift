import SwiftUI
import UngoonCore

/// FL-01 · the first run: O1's two intro pages, then Home (no tab bar, no account, no Screen Time prompt; ON-1).
/// Everything else that used to follow (O2–O6) happens from Home, just in time (FL-01b).
struct OnboardingFlowView: View {
  @State private var store: OnboardingStore

  init(store: OnboardingStore) {
    _store = State(initialValue: store)
  }

  var body: some View {
    NavigationStack {
      O1ExplainerView(store: store)
    }
  }
}

// MARK: O1

/// O1-Page1 (what it does) · O1-Page2 (privacy, "Continue" → Home). "Skip" on either page also goes to Home; page 2
/// has a back control (wireframes O1).
struct O1ExplainerView: View {
  let store: OnboardingStore
  @ScaledMetric(relativeTo: .body) private var dotSize: CGFloat = 8

  var body: some View {
    @Bindable var store = store
    VStack(spacing: 16) {
      TabView(selection: $store.page) {
        // Page 1 shows the {{APP}} mark (open ring with a dot, §2.2, 5f), page 2 its privacy symbol.
        page(
          symbol: nil,
          title: String(localized: "A pause before the apps that pull you in."),
          text: String(
            localized:
              """
              \(AppBrand.name) puts a pause, a wait or a lock in front of the apps and sites you \
              pick. You choose how strict, separately for social, gaming, gambling and porn.
              """
          )
        )
        .tag(0)
        page(
          symbol: "lock.shield", title: String(localized: "What you pick stays private."),
          text: String(
            localized:
              """
              Apple hands \(AppBrand.name) sealed tokens, not app names. The apps and sites you \
              block are never sent to \(AppBrand.name)'s servers. A partner, if you add one, sees levels, \
              streaks and states. No apps, no sites, no screenshots.
              """
          )
        )
        .tag(1)
      }
      // The system's page dots float over the page: at the largest text sizes they sat on the scrolling text, and
      // the current dot was faint in light mode. Own dots under the pages instead.
      .tabViewStyle(.page(indexDisplayMode: .never))
      pageIndicator
      if store.isLastPage {
        PrimaryButton(title: String(localized: "Continue"), action: store.next)
      } else {
        PrimaryButton(title: String(localized: "Next"), action: store.next)
      }
    }
    .padding()
    .hearthGround()
    .toolbar {
      if store.page > 0 {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: store.back) {
            Image(systemName: "chevron.left")
          }
          .accessibilityLabel(Text("Back"))
        }
      }
      ToolbarItem(placement: .primaryAction) {
        // The label is the visible word (Voice Control: "say what you see"); where it leads is the hint.
        Button(action: store.skip) { Text("Skip") }
          .accessibilityHint(Text("Goes to Home."))
      }
    }
  }

  /// "Page 1 of 2" for VoiceOver (one element); the current dot is body text (Cocoa / Oat), the others quiet text at
  /// reduced opacity: 5.1:1 or more apart in every mode (a Sage current dot was 2.9:1 apart in dark).
  private var pageIndicator: some View {
    HStack(spacing: dotSize) {
      ForEach(0..<OnboardingStore.pageCount, id: \.self) { index in
        Circle()
          .fill(index == store.page ? Color.hearthText : Color.secondaryText.opacity(0.45))
          .frame(width: dotSize, height: dotSize)
      }
    }
    .frame(minHeight: 20)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text("Page \(store.page + 1) of \(OnboardingStore.pageCount)"))
  }

  /// `symbol` nil = the brand mark.
  private func page(symbol: String?, title: String, text: String) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if let symbol {
          HeroSymbol(name: symbol)
        } else {
          BrandMarkView(side: 64, relativeTo: .largeTitle)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xs)
        }
        Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        Text(text)
      }
    }
  }
}

// MARK: O3

/// O3-Denied, shown by the FL-01b gate as a sheet over Home (ON-3), with "Back to Home".
struct O3DeniedContent: View {
  let onTryAgain: () -> Void
  let secondaryTitle: String
  let onSecondary: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Screen Time is off.").font(.title2.bold()).accessibilityAddTraits(.isHeader)
      Text("Without it, \(AppBrand.name) can't put anything in front of your apps.")
      Text("Still works without it:").font(.headline)
      VStack(alignment: .leading, spacing: 6) {
        Label {
          Text("Get help and the urge timer")
        } icon: {
          Image(systemName: "lifepreserver")
        }
        Label {
          Text("Your why note")
        } icon: {
          Image(systemName: "heart.text.square")
        }
        Label {
          Text("A partner and pings")
        } icon: {
          Image(systemName: "person.2")
        }
      }
      DisclosureGroup {
        Text(
          "Open Settings › Screen Time and allow \(AppBrand.name) under apps with Screen Time access."
        )
        .font(.subheadline)
      } label: {
        // 44 pt: the disclosure's own row was 28 pt high.
        Text("How to turn it on in Settings")
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          .contentShape(Rectangle())
      }
      PrimaryButton(title: String(localized: "Try again"), action: onTryAgain)
      SecondaryButton(title: secondaryTitle, action: onSecondary)
    }
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("O1-Page1") {
    NavigationStack { O1ExplainerView(store: OnboardingStore(app: PreviewData.model(.fresh))) }
  }

  #Preview("O1-Page2") {
    let store = OnboardingStore(app: PreviewData.model(.fresh))
    store.page = 1
    return NavigationStack { O1ExplainerView(store: store) }
  }
#endif
