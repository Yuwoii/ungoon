import Foundation

/// RFC 3492 Punycode for one label, without the `xn--` prefix. Pure Swift so it runs the same on the device, in
/// `swift test` on Linux and against the pipeline's vectors (`scripts/url-filter/testdata/`). Device-only use: it
/// turns an own site or a list entry into its ASCII form; nothing is sent anywhere.
public enum Punycode {
  private static let base: UInt32 = 36
  private static let tMin: UInt32 = 1
  private static let tMax: UInt32 = 26
  private static let skew: UInt32 = 38
  private static let damp: UInt32 = 700
  private static let initialBias: UInt32 = 72
  private static let initialN: UInt32 = 128

  /// Encodes Unicode scalars (expected lowercase already). nil on overflow. ASCII input comes back with a
  /// trailing `-` when non-empty (RFC 3492 §6.3), like Python's `punycode` codec.
  public static func encode(_ input: String) -> String? {
    let scalars = input.unicodeScalars.map(\.value)
    var output = scalars.filter { $0 < 0x80 }.map { Character(Unicode.Scalar($0)!) }
    let basicCount = UInt32(output.count)
    if basicCount > 0 { output.append("-") }
    var n = initialN
    var delta: UInt32 = 0
    var bias = initialBias
    var handled = basicCount
    let total = UInt32(scalars.count)
    while handled < total {
      guard let next = scalars.filter({ $0 >= n }).min() else { return nil }
      let (step, overflow1) = (next - n).multipliedReportingOverflow(by: handled + 1)
      guard !overflow1 else { return nil }
      let (sum, overflow2) = delta.addingReportingOverflow(step)
      guard !overflow2 else { return nil }
      delta = sum
      n = next
      for scalar in scalars {
        if scalar < n {
          let (bumped, overflow) = delta.addingReportingOverflow(1)
          guard !overflow else { return nil }
          delta = bumped
        }
        guard scalar == n else { continue }
        var q = delta
        var k = base
        while true {
          let t = threshold(k, bias)
          if q < t { break }
          output.append(digit(t + (q - t) % (base - t)))
          q = (q - t) / (base - t)
          k += base
        }
        output.append(digit(q))
        bias = adapt(delta, numPoints: handled + 1, firstTime: handled == basicCount)
        delta = 0
        handled += 1
      }
      delta += 1
      n += 1
    }
    return String(output)
  }

  /// Decodes the part after `xn--`. nil when it is not valid Punycode (bad digit, overflow, a scalar that is not
  /// a Unicode scalar, or a non-ASCII basic part).
  public static func decode(_ input: String) -> String? {
    let chars = Array(input.unicodeScalars)
    guard chars.allSatisfy(\.isASCII) else { return nil }
    var output: [UInt32] = []
    var start = 0
    if let lastHyphen = chars.lastIndex(of: "-") {
      output = chars[..<lastHyphen].map(\.value)
      start = lastHyphen + 1
    }
    var n = initialN
    var i: UInt32 = 0
    var bias = initialBias
    var index = start
    while index < chars.count {
      let oldI = i
      var w: UInt32 = 1
      var k = base
      while true {
        guard index < chars.count, let value = digitValue(chars[index]) else { return nil }
        index += 1
        let (product, overflow1) = value.multipliedReportingOverflow(by: w)
        guard !overflow1 else { return nil }
        let (sum, overflow2) = i.addingReportingOverflow(product)
        guard !overflow2 else { return nil }
        i = sum
        let t = threshold(k, bias)
        if value < t { break }
        let (weight, overflow3) = w.multipliedReportingOverflow(by: base - t)
        guard !overflow3 else { return nil }
        w = weight
        k += base
      }
      let count = UInt32(output.count + 1)
      bias = adapt(i - oldI, numPoints: count, firstTime: oldI == 0)
      let (nextN, overflow) = n.addingReportingOverflow(i / count)
      guard !overflow else { return nil }
      n = nextN
      i %= count
      guard Unicode.Scalar(n) != nil, n >= 0x80 else { return nil }
      output.insert(n, at: Int(i))
      i += 1
    }
    var result = ""
    for value in output {
      guard let scalar = Unicode.Scalar(value) else { return nil }
      result.unicodeScalars.append(scalar)
    }
    return result
  }

  private static func threshold(_ k: UInt32, _ bias: UInt32) -> UInt32 {
    k <= bias ? tMin : (k >= bias + tMax ? tMax : k - bias)
  }

  private static func adapt(_ delta: UInt32, numPoints: UInt32, firstTime: Bool) -> UInt32 {
    var delta = firstTime ? delta / damp : delta / 2
    delta += delta / numPoints
    var k: UInt32 = 0
    while delta > ((base - tMin) * tMax) / 2 {
      delta /= base - tMin
      k += base
    }
    return k + (base - tMin + 1) * delta / (delta + skew)
  }

  private static func digit(_ value: UInt32) -> Character {
    // 0–25 → a–z, 26–35 → 0–9.
    Character(Unicode.Scalar(value < 26 ? value + 0x61 : value - 26 + 0x30)!)
  }

  private static func digitValue(_ scalar: Unicode.Scalar) -> UInt32? {
    switch scalar.value {
    case 0x30...0x39: scalar.value - 0x30 + 26
    case 0x41...0x5A: scalar.value - 0x41
    case 0x61...0x7A: scalar.value - 0x61
    default: nil
    }
  }
}
