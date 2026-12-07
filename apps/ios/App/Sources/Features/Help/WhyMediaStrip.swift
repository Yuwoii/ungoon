import SwiftUI
import UIKit
import UngoonCore

// X4-Media / X4-Importing / X4-ImportFailed (Round 1 Step 6, wireframes X4): the media strip under each note and the
// Caption sheet. Everything shown here stays on this phone (PR-2).

/// The strip under one note: square thumbnails (videos show ▶ and the length), the "Add photo or video" tile while
/// under the limit, the "Preparing" tile and bar during an import, the count "3 of 6" and the failure message.
struct WhyMediaStrip: View {
  @Bindable var store: WhyStore
  let target: WhyStore.Target
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  /// At accessibility sizes the strip wraps into rows of 2 thumbnails (wireframes X4 "Dynamic Type").
  private var columns: [GridItem] {
    isWide
      ? [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
      : [GridItem(.adaptive(minimum: 76, maximum: 120), spacing: 8)]
  }

  /// Accessibility sizes: the add and preparing tiles leave the square grid and span the row (icon, then the text
  /// wrapping freely), so "Foto oder Video hinzufügen" is never clipped at AX5.
  private var isWide: Bool { dynamicTypeSize.isAccessibilitySize }

  var body: some View {
    let items = store.media(for: target)
    VStack(alignment: .leading, spacing: 8) {
      LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
        ForEach(items) { ref in
          WhyMediaThumbnailButton(
            store: store, ref: ref, label: store.accessibilityLabel(for: ref, in: items),
            moreLabel: store.moreLabel(for: ref, in: items))
        }
        if !isWide { tile }
      }
      // A new grid when the column mode changes: a live text-size change left thumbnails stacked on each other.
      .id(isWide)
      if isWide { tile }
      if store.isImporting(into: target) {
        ProgressView(value: store.importingFraction)
          .accessibilityLabel(Text(store.importingTitle))
        Text("You can keep using \(AppBrand.name).")
          .font(.footnote)
          .foregroundStyle(.secondaryText)
      }
      if let count = store.mediaCountText(for: target) {
        Text(verbatim: count)
          .font(.footnote)
          .foregroundStyle(.secondaryText)
          .accessibilityLabel(Text("\(count) photos and videos"))
      }
      if let message = store.failureMessage(for: target) {
        StatusBanner(
          kind: .error, title: message, actionTitle: String(localized: "OK"),
          action: store.importer.dismissFailure)
      }
    }
    .padding(.vertical, 4)
  }

  /// The "Preparing" tile during an import into this target, else the "Add photo or video" tile while under the
  /// limit.
  @ViewBuilder private var tile: some View {
    if store.isImporting(into: target) {
      preparingTile
    } else if store.canAddMedia(to: target) {
      addTile
    }
  }

  private var addTile: some View {
    WhyMediaAddTile(maxSelection: store.pickerLimit(for: target)) { picked in
      Task { await store.importPicked(picked, into: target) }
    } label: {
      tileBody {
        Image(systemName: "plus")
          .font(.title3)
          .accessibilityHidden(true)
      } text: {
        // Three lines, slightly smaller if needed: "Foto oder Video hinzufügen" was cut off in the 76 pt tile.
        Text("Add photo or video").lineLimit(3).minimumScaleFactor(0.7)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Add photo or video"))
  }

  private var preparingTile: some View {
    tileBody {
      ProgressView()
    } text: {
      Text(store.importingTitle)
    }
    .accessibilityElement(children: .combine)
  }

  /// Square in the grid; at accessibility sizes a full-width row whose text wraps instead of being clipped.
  @ViewBuilder
  private func tileBody<Icon: View, Caption: View>(
    @ViewBuilder icon: () -> Icon, @ViewBuilder text: () -> Caption
  ) -> some View {
    if isWide {
      HStack(spacing: 12) {
        icon()
        text()
          .font(.caption)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(12)
      .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
      .background(BrandColor(.surfaceFill), in: RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
    } else {
      VStack(spacing: 4) {
        icon()
        text()
          .font(.caption)
          .multilineTextAlignment(.center)
      }
      .padding(6)
      .frame(maxWidth: .infinity, minHeight: 76)
      .aspectRatio(1, contentMode: .fit)
      .background(BrandColor(.surfaceFill), in: RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
    }
  }
}

/// One thumbnail: tap → X4-Viewer; the visible "…" in its corner, a long press or the VoiceOver actions → Caption ·
/// Delete (wireframes X4 "long press or '…'"). Inside Get help a video waits for ▶ (SO-3).
private struct WhyMediaThumbnailButton: View {
  let store: WhyStore
  let ref: WhyMediaRef
  let label: String
  /// "More for photo 2 of 4".
  let moreLabel: String
  @Environment(\.isInsideGetHelp) private var isInsideGetHelp

  var body: some View {
    ZStack(alignment: .topTrailing) {
      Button {
        store.openViewer(ref, autoplay: !isInsideGetHelp)
      } label: {
        WhyMediaThumbnail(store: store, ref: ref)
          .contentShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(verbatim: label))
      .accessibilityHint(Text("Opens it full screen."))
      .contextMenu { actions }
      .accessibilityAction(named: Text("Caption")) { store.beginCaption(ref) }
      .accessibilityAction(named: Text("Delete")) { store.delete(ref) }

      Menu {
        actions
      } label: {
        // Fixed size: the circle is fixed at 26 pt, so the glyph must not grow with the text size.
        Image(systemName: "ellipsis")
          .font(.system(size: 13, weight: .bold))
          .foregroundStyle(.white)
          .frame(width: 26, height: 26)
          .background(.black.opacity(0.6), in: Circle())
          .padding(4)
          .frame(minWidth: 44, minHeight: 44, alignment: .topTrailing)
          .contentShape(Rectangle())
      }
      .accessibilityLabel(Text(verbatim: moreLabel))
    }
  }

  @ViewBuilder private var actions: some View {
    Button {
      store.beginCaption(ref)
    } label: {
      Label {
        Text("Caption")
      } icon: {
        Image(systemName: "text.bubble")
      }
    }
    Button(role: .destructive) {
      store.delete(ref)
    } label: {
      Label {
        Text("Delete")
      } icon: {
        Image(systemName: "trash")
      }
    }
  }
}

/// A square thumbnail read from this phone's media folder; a placeholder when it cannot be read (e.g. the phone
/// locked meanwhile: `.complete` protection). Nothing is deleted then.
struct WhyMediaThumbnail: View {
  let store: WhyStore
  let ref: WhyMediaRef
  @State private var image: UIImage?

  var body: some View {
    Color.brand(.surfaceFill)
      .aspectRatio(1, contentMode: .fit)
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
        } else {
          Image(systemName: ref.kind == .video ? "video" : "photo")
            .font(.title2)
            .foregroundStyle(.secondaryText)
        }
      }
      .overlay(alignment: .bottomLeading) {
        if ref.kind == .video {
          HStack(spacing: 2) {
            Image(systemName: "play.fill")
            Text(verbatim: WhyStore.durationText(ref.durationSeconds))
          }
          .font(.caption2.weight(.semibold).monospacedDigit())
          .foregroundStyle(.white)
          .padding(.horizontal, 5)
          .padding(.vertical, 2)
          .background(.black.opacity(0.6), in: Capsule())
          .padding(4)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
      .frame(minWidth: 44, minHeight: 44)
      .accessibilityHidden(true)
      .task(id: ref.id) { image = store.thumbnailData(ref).flatMap(UIImage.init(data:)) }
  }
}

/// X4 Caption sheet: one line, "42/120", Save. Read by VoiceOver on the thumbnail and in the viewer; never uploaded.
struct WhyMediaCaptionEditor: View {
  @Bindable var store: WhyStore

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          TextField(
            text: $store.captionDraft, prompt: Text("Caption").fieldPrompt(), axis: .vertical
          ) {
            Text("Caption")
          }
          .lineLimit(1...4)
          // The Hearth input (§2.2: card fill, `Radius.m`); the system `.roundedBorder` was a pure-black box in dark.
          .hearthField()
          // The whole 44 pt box starts typing, not only the text line inside the padding.
          .fieldTapTarget()
          .accessibilityLabel(Text("Caption"))
          .submitLabel(.done)
          Text("\(String(store.captionCount))/\(String(WhyMediaRules.captionLimit))")
            .font(.caption.monospacedDigit())
            .foregroundStyle(store.isCaptionTooLong ? Color.errorText : Color.secondaryText)
            .frame(maxWidth: .infinity, alignment: .trailing)
          if store.isCaptionTooLong {
            Text("That's over 120 characters.").font(.footnote).foregroundStyle(Color.errorText)
          }
          // Shown once, not also as the field's hint (VoiceOver read it twice).
          Text("Read aloud by VoiceOver. Never uploaded.")
            .font(.footnote)
            .foregroundStyle(.secondaryText)
        }
        .padding()
      }
      .hearthGround()
      .navigationTitle(Text("Caption"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(action: store.cancelCaption) { Text("Cancel") }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(action: store.saveCaption) { Text("Save") }
            .disabled(store.isCaptionTooLong)
        }
      }
    }
    .presentationDetents([.medium, .large])
    .privateContentShield()
  }
}

// Previews use PreviewData, which is DEBUG-only (it must not ship in Release).
#if DEBUG
  #Preview("X4-Media · strip") {
    List {
      WhyMediaStrip(store: PreviewData.whyStore(.media), target: .general)
    }
  }
  #Preview("X4-Media · strip, AX5") {
    List {
      WhyMediaStrip(store: PreviewData.whyStore(.media), target: .general)
    }
    .dynamicTypeSize(.accessibility5)
  }
  #Preview("X4 Caption") {
    WhyMediaCaptionEditor(store: PreviewData.whyStore(.caption))
  }
#endif
