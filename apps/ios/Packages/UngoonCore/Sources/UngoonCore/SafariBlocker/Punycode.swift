import Foundation

/// RFC 3492 Punycode encoder for one domain label, plus the IDNA "ToASCII" step the Safari rule builder needs
/// (note 09 §5.1 step 3: WebKit rejects non-lowercase-ASCII `if-domain` entries with `JSONDomainNotLowerCaseASCII`).
/// Encoder only: the app never needs to decode. Not a full UTS #46 implementation: it lowercases, applies NFC and
/// maps the ideographic full stops to "."; the bundled lists arrive in Punycode already (pipeline, WP2), so this
/// path mainly serves own sites.
public enum Punycode {
  private static let base = 36
  private static let tMin = 1
  private static let tMax = 26
  private static let skew = 38
  private static let damp = 700
  private static let initialBias = 72
  private static let initialN = 128

  /// Encodes one label ("bücher" → "bcher-kva"). Returns nil on overflow (absurdly long input).
  public static func encode(_ label: String) -> String? {
    let input = label.unicodeScalars.map { Int($0.value) }
    var output: [UInt8] = input.filter { $0 < 0x80 }.map { UInt8($0) }
    let basicCount = output.count
    var handled = basicCount
    if basicCount > 0 { output.append(UInt8(ascii: "-")) }
    var n = initialN
    var delta = 0
    var bias = initialBias
    while handled < input.count {
      guard let next = input.filter({ $0 >= n }).min() else { return nil }
      guard next - n <= (Int.max - delta) / (handled + 1) else { return nil }
      delta += (next - n) * (handled + 1)
      n = next
      for scalar in input {
        if scalar < n {
          delta += 1
        } else if scalar == n {
          var q = delta
          var k = base
          while true {
            let t = k <= bias ? tMin : (k >= bias + tMax ? tMax : k - bias)
            if q < t { break }
            output.append(digit(t + (q - t) % (base - t)))
            q = (q - t) / (base - t)
            k += base
          }
          output.append(digit(q))
          bias = adapt(delta, points: handled + 1, first: handled == basicCount)
          delta = 0
          handled += 1
        }
      }
      delta += 1
      n += 1
    }
    return String(decoding: output, as: UTF8.self)
  }

  /// IDNA ToASCII for a whole domain: lowercased, NFC, "。．｡" read as ".", every non-ASCII label as `xn--…`.
  /// ASCII input is returned lowercased and otherwise unchanged (validation is `DomainValidator`'s job).
  public static func toASCII(_ domain: String) -> String? {
    let lowered = domain.lowercased()
    if lowered.utf8.allSatisfy({ $0 < 0x80 }) { return lowered }
    let mapped = lowered.precomposedStringWithCanonicalMapping
      .replacingOccurrences(of: "\u{3002}", with: ".")
      .replacingOccurrences(of: "\u{FF0E}", with: ".")
      .replacingOccurrences(of: "\u{FF61}", with: ".")
    var labels: [String] = []
    for label in mapped.split(separator: ".", omittingEmptySubsequences: false) {
      if label.utf8.allSatisfy({ $0 < 0x80 }) {
        labels.append(String(label))
      } else {
        guard let encoded = encode(String(label)) else { return nil }
        labels.append("xn--" + encoded)
      }
    }
    return labels.joined(separator: ".")
  }

  private static func digit(_ value: Int) -> UInt8 {
    value < 26 ? UInt8(97 + value) : UInt8(22 + value)  // a–z, then 0–9
  }

  private static func adapt(_ delta: Int, points: Int, first: Bool) -> Int {
    var delta = first ? delta / damp : delta / 2
    delta += delta / points
    var k = 0
    while delta > ((base - tMin) * tMax) / 2 {
      delta /= base - tMin
      k += base
    }
    return k + (base - tMin + 1) * delta / (delta + skew)
  }
}
