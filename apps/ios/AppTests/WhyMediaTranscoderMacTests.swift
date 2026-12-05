// Mac / iOS Simulator only (ImageIO): the Linux typecheck compiles this file to nothing. PENDING MAC (Round 1 Step 6
// slice C): not yet run, the Mac was offline when it was written.
#if canImport(ImageIO) && canImport(CoreGraphics)
  import CoreGraphics
  import Foundation
  import ImageIO
  import Testing
  import UniformTypeIdentifiers
  import UngoonCore

  @testable import Ungoon

  /// PF-34: stills are downscaled to 2048 px and re-encoded as JPEG with no EXIF and no GPS.
  @Suite("Why-media still transcoding (ImageIO, Mac only)")
  struct WhyMediaTranscoderMacTests {
    /// A 4000×3000 JPEG carrying EXIF and a GPS position (the thing that must not survive).
    static func sourceJPEG(width: Int = 4000, height: Int = 3000) throws -> Data {
      let context = try #require(
        CGContext(
          data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
      context.setFillColor(red: 0.9, green: 0.5, blue: 0.2, alpha: 1)
      context.fill(CGRect(x: 0, y: 0, width: width, height: height))
      let image = try #require(context.makeImage())
      let output = NSMutableData()
      let destination = try #require(
        CGImageDestinationCreateWithData(
          output as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil))
      let properties: [CFString: Any] = [
        kCGImagePropertyGPSDictionary: [
          kCGImagePropertyGPSLatitude: 47.5596, kCGImagePropertyGPSLatitudeRef: "N",
          kCGImagePropertyGPSLongitude: 7.5886, kCGImagePropertyGPSLongitudeRef: "E",
        ],
        kCGImagePropertyExifDictionary: [
          kCGImagePropertyExifUserComment: "PRIVATE-EXIF"
        ],
      ]
      CGImageDestinationAddImage(destination, image, properties as CFDictionary)
      #expect(CGImageDestinationFinalize(destination))
      return output as Data
    }

    static func properties(_ data: Data) throws -> [CFString: Any] {
      let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
      return try #require(
        CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test("The fixture really carries GPS (otherwise the next test proves nothing)")
    func fixtureHasGPS() throws {
      let properties = try Self.properties(Self.sourceJPEG())
      #expect(properties[kCGImagePropertyGPSDictionary] != nil)
    }

    @Test("Downscaled to 2048 px on the long side, JPEG, no GPS and no EXIF comment; thumbnail ≤ 360 px")
    func stillHasNoMetadata() async throws {
      let prepared = try await SystemMediaTranscoder().prepareStill(Self.sourceJPEG())
      let properties = try Self.properties(prepared.jpeg)
      let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
      let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
      #expect(max(width, height) == WhyMediaRules.maxStillPixels)
      #expect(properties[kCGImagePropertyGPSDictionary] == nil)
      let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
      #expect(exif?[kCGImagePropertyExifUserComment] == nil)
      let thumb = try Self.properties(prepared.thumbnail)
      let thumbWidth = try #require(thumb[kCGImagePropertyPixelWidth] as? Int)
      #expect(thumbWidth <= SystemMediaTranscoder.thumbnailPixels)
    }

    @Test("A small still is not upscaled")
    func smallStillKeepsSize() async throws {
      let prepared = try await SystemMediaTranscoder().prepareStill(
        Self.sourceJPEG(width: 800, height: 600))
      let properties = try Self.properties(prepared.jpeg)
      #expect(properties[kCGImagePropertyPixelWidth] as? Int == 800)
    }

    @Test("Bytes that are not an image → .unsupported")
    func garbage() async {
      await #expect(throws: WhyMediaImportError.unsupported) {
        _ = try await SystemMediaTranscoder().prepareStill(Data("not an image".utf8))
      }
    }
  }
#endif
