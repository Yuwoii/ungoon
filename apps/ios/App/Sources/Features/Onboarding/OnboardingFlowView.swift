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

/// O1-Page1 (what it does) · O1-Page2 (privacy, "Continue" → Home). "Skip" on page 1 also goes to Home.
struct O1ExplainerView: View {
  let store: OnboardingStore

  var body: some View {
    @Bindable var store = store
    VStack(spacing: 16) {
      TabView(selection: $store.page) {
        page(
          symbol: "shield.lefthalf.filled",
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
          symbol: "lock.shield", title: String(localized: "What you pick stays here."),
          text: String(
            localized:
              """
              Apple hands \(AppBrand.name) sealed tokens, not app names. Which apps and sites you \
              block never leave this phone. A partner, if you add one, sees levels, streaks and \
              states. No apps, no sites, no screenshots.
              """
          )
        )
        .tag(1)
      }
      .tabViewStyle(.page(indexDisplayMode: .always))
      .indexViewStyle(.page(backgroundDisplayMode: .always))
      if store.isLastPage {
        PrimaryButton(title: String(localized: "Continue"), action: store.next)
      } else {
        PrimaryButton(title: String(localized: "Next"), action: store.next)
      }
    }
    .padding()
    .toolbar {
      if !store.isLastPage {
        ToolbarItem(placement: .primaryAction) {
          Button(action: store.skip) { Text("Skip") }
            .accessibilityLabel(Text("Skip the intro and go to Home"))
        }
      }
    }
  }

  private func page(symbol: String, title: String, text: String) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HeroSymbol(name: symbol)
        Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
        Text(text)
      }
      .padding(.bottom, 48)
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
        Text("How to turn it on in Settings")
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
