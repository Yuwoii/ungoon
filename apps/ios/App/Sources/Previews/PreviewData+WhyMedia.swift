import Foundation
import UngoonCore

// Canned why media for #Preview and AppTests only (AppTests build Debug): never in Release builds. The "photos" are
// tiny generated gradients (48×48 PNG), not real pictures; no real data.
#if DEBUG
  extension PreviewData {
    /// The X4 states with media that need more than a scenario.
    enum WhyPreview {
      /// X4-Media.
      case media
      /// X4-Importing: a video is being prepared for the general why (60 %).
      case importing
      /// X4-ImportFailed: "This photo is still in iCloud. Try again with internet."
      case importFailed
      /// X4-Viewer on the first photo.
      case viewerPhoto
      /// X4-Viewer on the video (in previews the video has no file: its thumbnail shows instead).
      case viewerVideo
      /// The Caption sheet for the first photo.
      case caption
    }

    static let whyPhotoSunsetID = UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E21") ?? UUID()
    static let whyPhotoSeaID = UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E22") ?? UUID()
    static let whyVideoID = UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E23") ?? UUID()
    static let whyPhotoForestID = UUID(uuidString: "6F1C2B9E-2D41-4D2A-9C8B-1A2B3C4D5E24") ?? UUID()

    // 48×48 vertical gradients (PNG).
    static let sunsetPNG =
      "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAIAAADYYG7QAAABCElEQVR42s3CfSsDAQDH8d8Lk5SkJCUp3W673d3udrvbWWpJSUpSkpKUpCQl5UUwYY2GhpCHkIc8hDyE/OVtfD999LdsoOp3yUDVz6KBqu+FBKq+5hOo+pwzUfUxa6LqfcZE1dt0ElWvU0lUvUymUPU8kULV07iFqscxC1UPoxaq7kfSqLobTqPqdshG1c2gjarrAQdVV/0Oqi77HFRd9LqoOi+6qDrryaDqtJBB1Unsoeo49FB1FHioOvR9VB24Pqr27SyqalYWVXtmgKpdI0DVTleAqmpnDlXbHTlUbbWHqKq0hagqt0ao2myJULXRHKFqvSmPqrXGPKpKDTGqVutjVK3UdaP+Az85PvIjULDaAAAAAElFTkSuQmCC"
    static let seaPNG =
      "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAIAAADYYG7QAAABEElEQVR42s3CiUYDAADH4d9DJEkykSTJjCSZTCRJtUyZ6TJjWmWmjEQkMhJJU03bdF+bHWaZZZbpkJKSlJSk5+g1/p8P/82fVGZKv1LxFX+k4i18S2U6/yWVydynVCayH1JxZ96l4kq9ScWZeJXKeOxFKqOnz1IZPn6SiuPgUSr2vQepDEXvpWIL30llIHQrlf6ta6n0BktS6Vm/kkr3WlEqXasFqXSuXEqlI5CXimU5J5X2pQupmBezUmlbyEildT4tlZa5pFSa/QmpmGbjUjH6zqXS5D2TSuPUiVQaPEdSqXcfSqXOtS+VWueuVGrGolIxjESkUu3YkUqVPSSVysFtqVTYNqVSbg1KpaxvQ+o/wWYD40dIpscAAAAASUVORK5CYII="
    static let forestPNG =
      "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAIAAADYYG7QAAABCUlEQVR42s3Ci0ZDAQDH4d/jJCISUW3Vsi5r1bIua9W0jm21HaeObbYyptLFmFYqY6ZUxiSSmIkkZiKxJ+o1/p+PeicjldpfWiqPvymp3P8kpVJt21KptPakUv7elcrNlyWVq09TKqWPhFSKzbhUCo1tqZy9x6Ry8haVytFrRCr5F0MquectqezXw1LJ1DalknoKScV+2JCKdbcuFbMalMpOZVUq0XJAKsbtilTC10tSCV0uSmXtwi+VQHFBKssFn1T85/NS8Z3OSWX22CsVz+GMVKbyHqm4c9NScR1MSmUkOyEVR9otlcHkuFQGbJdU+q0xqfSZo1LpjTul0hNzSKU7MiyVLmNI6j/lekHFYbZoJgAAAABJRU5ErkJggg=="
    static let nightPNG =
      "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAIAAADYYG7QAAAA80lEQVR42s3Ca0vCAACG0fez9/sFdXPOOWfOOadzjhEREVFERIRERBQREREREf38/sZzOMqyP1Sl6S+qdrsfVCXJN6q22y9UxfEnqjabD1St1++oiqI3VK1Wr6gKwxdULZfPqAqCJ1QtFo+o8v0HVM3n96iaze5Q5Xl7VE2nt6hy3RtUTSbXqHKcK1SNx5eosu0LVI1G56iyrDNUDYenqDLNE1QZxjGqBoMjVPX7h6jq9TJUdbspqjqdBFXtdoyqVmuNqmYzQlWjEaKqXg9QVav5qKpWD1BVqXioKpddVJVKDqqKRRtVhYKFqnzeRFUuZ6D+A649DFzlajt4AAAAAElFTkSuQmCC"

    static func png(_ base64: String) -> Data { Data(base64Encoded: base64) ?? Data() }

    /// The why media of `.whyMedia`: general = sunset photo (captioned), sea photo, 24-s video; Gambling = forest.
    static func whyMediaSeed(now: Date) -> (
      refs: [WhyMediaRef], items: [UUID: InMemoryWhyMediaStore.Item]
    ) {
      let refs = [
        WhyMediaRef(
          id: whyPhotoSunsetID, kind: .photo, scope: .general, createdAt: now - 9 * day,
          caption: "Our first flat, March"),
        WhyMediaRef(id: whyPhotoSeaID, kind: .photo, scope: .general, createdAt: now - 8 * day),
        WhyMediaRef(
          id: whyVideoID, kind: .video, scope: .general, createdAt: now - 7 * day,
          durationSeconds: 24),
        WhyMediaRef(
          id: whyPhotoForestID, kind: .photo, scope: .module(.gambling), createdAt: now - 6 * day),
      ]
      func item(_ kind: WhyMediaKind, _ base64: String) -> InMemoryWhyMediaStore.Item {
        InMemoryWhyMediaStore.Item(kind: kind, original: png(base64), thumbnail: png(base64))
      }
      let items: [UUID: InMemoryWhyMediaStore.Item] = [
        whyPhotoSunsetID: item(.photo, sunsetPNG),
        whyPhotoSeaID: item(.photo, seaPNG),
        whyVideoID: item(.video, nightPNG),
        whyPhotoForestID: item(.photo, forestPNG),
      ]
      return (refs, items)
    }

    /// An X4 store on `.whyMedia` in the given state.
    static func whyStore(_ state: WhyPreview) -> WhyStore {
      let store = WhyStore(app: model(.whyMedia))
      let general = store.media(for: .general)
      switch state {
      case .media:
        break
      case .importing:
        store.importer.debugSetPhase(
          .importing(
            .init(scope: .general, total: 1, finished: 0, current: 0.6, currentIsVideo: true)))
      case .importFailed:
        store.importer.debugSetPhase(.failed(.notDownloaded(isVideo: false), scope: .general))
      case .viewerPhoto:
        if let first = general.first { store.openViewer(first) }
      case .viewerVideo:
        if let video = general.first(where: { $0.kind == .video }) { store.openViewer(video) }
      case .caption:
        if let first = general.first { store.beginCaption(first) }
      }
      return store
    }
  }
#endif
