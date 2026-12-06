import AVFoundation
import AVKit
import Combine
import SwiftUI
import UIKit
import UngoonCore

// X4-Viewer (Round 1 Step 6, wireframes X4-Viewer): full screen, paged; photos without zoom; videos start muted and
// loop, one tap for sound; the caption; Close. Reduce Motion: pages change without sliding (Previous / Next) and a
// video waits for ▶; anywhere inside Get help a video also waits for ▶ (nothing autoplays in Get help).
// Presented as a full-screen cover, so it carries its own privacy blur (§10). Audio: muted playback mixes with the
// user's music (`.ambient`); "Sound on" switches to `.playback` so it plays on silent (`SystemWhyMediaAudioSession`).

struct WhyMediaViewer: View {
  @Bindable var store: WhyStore
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ZStack {
      Color.black.ignoresSafeArea()
      if let state = store.viewer {
        if reduceMotion {
          staticPager(state)
        } else {
          TabView(selection: pageBinding) {
            ForEach(Array(state.items.enumerated()), id: \.element.id) { index, ref in
              page(ref, index: index, state: state).tag(index)
            }
          }
          .tabViewStyle(.page(indexDisplayMode: state.items.count > 1 ? .always : .never))
          .indexViewStyle(.page(backgroundDisplayMode: .always))
        }
      }
    }
    .safeAreaInset(edge: .top) { topBar }
    .safeAreaInset(edge: .bottom) { captionBar }
    .environment(\.colorScheme, .dark)
    .privateContentShield()
  }

  private var pageBinding: Binding<Int> {
    Binding(get: { store.viewer?.index ?? 0 }, set: { store.showPage($0) })
  }

  private func close() {
    store.closeViewer()
    dismiss()
  }

  // MARK: Pages

  @ViewBuilder
  private func page(_ ref: WhyMediaRef, index: Int, state: WhyMediaViewerState) -> some View {
    let label = store.accessibilityLabel(for: ref, in: state.items)
    switch ref.kind {
    case .photo:
      WhyMediaPhotoPage(store: store, ref: ref, label: label)
    case .video:
      if let url = store.originalURL(ref) {
        WhyMediaVideoPage(
          url: url, isCurrent: state.index == index, isMuted: !store.isSoundOn,
          autoplay: !reduceMotion && state.autoplay, label: label,
          onMuteChange: { muted in store.setSound(on: !muted) })
      } else {
        // No file (previews' in-memory store, or unreadable while locked): the thumbnail with ▶, nothing deleted.
        WhyMediaPhotoPage(store: store, ref: ref, label: label, showsPlayGlyph: true)
      }
    }
  }

  /// Reduce Motion: one page at a time, changed without a slide by Previous / Next.
  @ViewBuilder private func staticPager(_ state: WhyMediaViewerState) -> some View {
    VStack(spacing: 12) {
      if let ref = state.current {
        page(ref, index: state.index, state: state)
          .id(ref.id)
          .frame(maxHeight: .infinity)
      }
      if state.items.count > 1 {
        HStack {
          Button {
            store.showPage(state.index - 1)
          } label: {
            Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44)
          }
          .disabled(state.index == 0)
          .accessibilityLabel(Text("Previous"))
          Spacer()
          Button {
            store.showPage(state.index + 1)
          } label: {
            Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44)
          }
          .disabled(state.index >= state.items.count - 1)
          .accessibilityLabel(Text("Next"))
        }
        .padding(.horizontal)
        .foregroundStyle(.white)
      }
    }
    .transaction { $0.animation = nil }
  }

  // MARK: Bars

  private var topBar: some View {
    HStack {
      Button(action: close) {
        Image(systemName: "xmark")
          .font(.body.weight(.semibold))
          .frame(minWidth: 44, minHeight: 44)
      }
      .accessibilityLabel(Text("Close"))
      Spacer()
      if let position = store.viewerPositionText {
        Text(verbatim: position)
          .font(.subheadline.monospacedDigit())
          .accessibilityHidden(true)
      }
      Spacer()
      if store.viewer?.current?.kind == .video {
        Button(action: store.toggleSound) {
          Image(systemName: store.isSoundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
            .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(Text(store.soundToggleLabel))
        .accessibilityValue(Text(store.soundToggleValue))
        .accessibilityInputLabels([Text("Sound"), Text("Mute")])
      } else {
        Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
      }
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 8)
    .background(.black.opacity(0.4))
  }

  @ViewBuilder private var captionBar: some View {
    if let caption = store.viewer?.current?.caption {
      Text(verbatim: Fmt.quoted(caption))
        .font(.body)
        .foregroundStyle(.white)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 4)
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.5))
        // Already part of the page's label ("Photo 2 of 4, …"): not read twice.
        .accessibilityHidden(true)
    }
  }
}

/// A photo, fitted, no zoom. Read from this phone's media folder off the first frame; a placeholder when it cannot
/// be read (nothing is deleted).
private struct WhyMediaPhotoPage: View {
  let store: WhyStore
  let ref: WhyMediaRef
  let label: String
  var showsPlayGlyph = false
  @State private var image: UIImage?
  @State private var didLoad = false

  var body: some View {
    ZStack {
      if let image {
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
      } else if didLoad {
        VStack(spacing: 8) {
          Image(systemName: "photo")
            .font(.largeTitle)
          Text("Can't show this right now.")
        }
        .foregroundStyle(.secondaryText)
      }
      if showsPlayGlyph {
        Image(systemName: "play.circle.fill")
          .font(.system(size: 56))
          .foregroundStyle(.white.opacity(0.85))
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: label))
    .accessibilityAddTraits(.isImage)
    .task(id: ref.id) {
      image = store.photoData(ref).flatMap(UIImage.init(data:))
      didLoad = true
    }
  }
}

/// A video page: `VideoPlayer` on a looping queue player, muted at start. Plays only while it is the page shown
/// (and, with Reduce Motion, only after ▶). `VideoPlayer` has its own mute control: a change made there is written
/// back (`onMuteChange`), so the top-bar toggle and its VoiceOver value never disagree with the player.
///
/// TODO(Mac, **UNVERIFIED** on iOS 27): check on the device that the system mute control and the top-bar toggle stay
/// in step; if `VideoPlayer`'s control misbehaves, swap it for a controls-free `AVPlayerLayer` wrapper.
private struct WhyMediaVideoPage: View {
  let url: URL
  let isCurrent: Bool
  let isMuted: Bool
  let autoplay: Bool
  let label: String
  let onMuteChange: (Bool) -> Void
  @State private var playback: LoopingPlayback?
  @State private var hasStarted = false

  var body: some View {
    ZStack {
      if let playback {
        VideoPlayer(player: playback.player)
          .accessibilityLabel(Text(verbatim: label))
          .onReceive(playback.player.publisher(for: \.isMuted).removeDuplicates()) { muted in
            // Only the page shown speaks for the toggle; our own writes arrive equal and change nothing.
            if isCurrent, muted != isMuted { onMuteChange(muted) }
          }
      }
      if !hasStarted, !autoplay {
        Button {
          start()
        } label: {
          Image(systemName: "play.circle.fill")
            .font(.system(size: 64))
            .foregroundStyle(.white)
            .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(Text("Play"))
      }
    }
    .onAppear {
      if playback == nil { playback = LoopingPlayback(url: url) }
      playback?.player.isMuted = isMuted
      if isCurrent, autoplay { start() }
    }
    .onDisappear {
      playback?.player.pause()
      hasStarted = false
    }
    .onChange(of: isCurrent) { _, current in
      if current {
        if autoplay { start() }
      } else {
        playback?.player.pause()
        hasStarted = false
      }
    }
    .onChange(of: isMuted) { _, muted in playback?.player.isMuted = muted }
  }

  private func start() {
    guard let playback else { return }
    playback.player.isMuted = isMuted
    playback.player.play()
    hasStarted = true
  }
}

/// `AVAudioSession` for the viewer (`WhyMediaAudioSession`). Errors are ignored: at worst the old category stays
/// (e.g. deactivating while a player still runs fails; the cover's dismissal calls `end()` again once it has stopped).
struct SystemWhyMediaAudioSession: WhyMediaAudioSession {
  func useMuted() {
    try? AVAudioSession.sharedInstance()
      .setCategory(.ambient, mode: .default, options: [.mixWithOthers])
  }

  func useSound() {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.playback, mode: .moviePlayback)
    try? session.setActive(true)
  }

  func end() {
    let session = AVAudioSession.sharedInstance()
    try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
  }
}

/// AVQueuePlayer + AVPlayerLooper (the looper must stay alive as long as the player loops).
@MainActor
private final class LoopingPlayback {
  let player = AVQueuePlayer()
  private let looper: AVPlayerLooper

  init(url: URL) {
    player.isMuted = true
    // SO-3 / PR-2: why media stays on this phone. No AirPlay video to a TV or another screen, and no AirPlay
    // button in the player (the default is true). Checked by scripts/check-why-media-guards.sh.
    player.allowsExternalPlayback = false
    looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("X4-Viewer · photo") {
    WhyMediaViewer(store: PreviewData.whyStore(.viewerPhoto))
  }
  #Preview("X4-Viewer · video") {
    WhyMediaViewer(store: PreviewData.whyStore(.viewerVideo))
  }
  #Preview("X4-Viewer · AX5") {
    WhyMediaViewer(store: PreviewData.whyStore(.viewerPhoto))
      .dynamicTypeSize(.accessibility5)
  }
#endif
