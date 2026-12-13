import Foundation

/// SHA-256 (FIPS 180-4) in plain Swift. UngoonCore has no dependencies and must build on Linux, where CryptoKit
/// does not exist. Used for the rules fingerprint in `blocker/meta.json` and to check the bundled list files
/// against `manifest.json`. Not used for secrets.
public enum SafariBlockerDigest {
  /// The round constants and the initial state of FIPS 180-4 §4.2.2 and §5.3.3, as hex words. The standard test
  /// vectors in `SafariBlockerListsTests` guard every digit.
  private static let roundConstants = words(
    """
    428a2f98 71374491 b5c0fbcf e9b5dba5 3956c25b 59f111f1 923f82a4 ab1c5ed5
    d807aa98 12835b01 243185be 550c7dc3 72be5d74 80deb1fe 9bdc06a7 c19bf174
    e49b69c1 efbe4786 0fc19dc6 240ca1cc 2de92c6f 4a7484aa 5cb0a9dc 76f988da
    983e5152 a831c66d b00327c8 bf597fc7 c6e00bf3 d5a79147 06ca6351 14292967
    27b70a85 2e1b2138 4d2c6dfc 53380d13 650a7354 766a0abb 81c2c92e 92722c85
    a2bfe8a1 a81a664b c24b8b70 c76c51a3 d192e819 d6990624 f40e3585 106aa070
    19a4c116 1e376c08 2748774c 34b0bcb5 391c0cb3 4ed8aa4a 5b9cca4f 682e6ff3
    748f82ee 78a5636f 84c87814 8cc70208 90befffa a4506ceb bef9a3f7 c67178f2
    """)

  private static let initialState = words(
    "6a09e667 bb67ae85 3c6ef372 a54ff53a 510e527f 9b05688c 1f83d9ab 5be0cd19")

  private static func words(_ hex: String) -> [UInt32] {
    hex.split(whereSeparator: \.isWhitespace).compactMap { UInt32($0, radix: 16) }
  }

  /// The 32 digest bytes.
  public static func sha256(_ data: Data) -> [UInt8] {
    var message = [UInt8](data)
    let bitLength = UInt64(message.count) &* 8
    message.append(0x80)
    let padding = (120 - message.count % 64) % 64
    message.append(contentsOf: repeatElement(0, count: padding))
    for shift in stride(from: 56, through: 0, by: -8) {
      message.append(UInt8(truncatingIfNeeded: bitLength >> UInt64(shift)))
    }
    var state = initialState
    var words = [UInt32](repeating: 0, count: 64)
    message.withUnsafeBufferPointer { bytes in
      words.withUnsafeMutableBufferPointer { schedule in
        state.withUnsafeMutableBufferPointer { digest in
          roundConstants.withUnsafeBufferPointer { constants in
            for block in stride(from: 0, to: bytes.count, by: 64) {
              compress(
                UnsafeBufferPointer(rebasing: bytes[block..<block + 64]), schedule: schedule,
                state: digest, constants: constants)
            }
          }
        }
      }
    }
    return state.flatMap { word in
      [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: word >> UInt32($0)) }
    }
  }

  /// Lowercase hex, 64 characters (the form `manifest.json` uses).
  public static func sha256Hex(_ data: Data) -> String {
    let digits = Array("0123456789abcdef".utf8)
    var text = [UInt8]()
    text.reserveCapacity(64)
    for byte in sha256(data) {
      text.append(digits[Int(byte >> 4)])
      text.append(digits[Int(byte & 0x0F)])
    }
    return String(validating: text, as: UTF8.self) ?? ""
  }

  private static func rotate(_ value: UInt32, _ count: UInt32) -> UInt32 {
    (value >> count) | (value << (32 - count))
  }

  private static func compress(
    _ block: UnsafeBufferPointer<UInt8>, schedule words: UnsafeMutableBufferPointer<UInt32>,
    state: UnsafeMutableBufferPointer<UInt32>, constants: UnsafeBufferPointer<UInt32>
  ) {
    for index in 0..<16 {
      let offset = index * 4
      words[index] =
        UInt32(block[offset]) << 24 | UInt32(block[offset + 1]) << 16
        | UInt32(block[offset + 2]) << 8 | UInt32(block[offset + 3])
    }
    for index in 16..<64 {
      let early = words[index - 15]
      let late = words[index - 2]
      let small0 = rotate(early, 7) ^ rotate(early, 18) ^ (early >> 3)
      let small1 = rotate(late, 17) ^ rotate(late, 19) ^ (late >> 10)
      words[index] = words[index - 16] &+ small0 &+ words[index - 7] &+ small1
    }
    var reg0 = state[0]
    var reg1 = state[1]
    var reg2 = state[2]
    var reg3 = state[3]
    var reg4 = state[4]
    var reg5 = state[5]
    var reg6 = state[6]
    var reg7 = state[7]
    for round in 0..<64 {
      let big1 = rotate(reg4, 6) ^ rotate(reg4, 11) ^ rotate(reg4, 25)
      let choice = (reg4 & reg5) ^ (~reg4 & reg6)
      let temp1 = reg7 &+ big1 &+ choice &+ constants[round] &+ words[round]
      let big0 = rotate(reg0, 2) ^ rotate(reg0, 13) ^ rotate(reg0, 22)
      let majority = (reg0 & reg1) ^ (reg0 & reg2) ^ (reg1 & reg2)
      let temp2 = big0 &+ majority
      reg7 = reg6
      reg6 = reg5
      reg5 = reg4
      reg4 = reg3 &+ temp1
      reg3 = reg2
      reg2 = reg1
      reg1 = reg0
      reg0 = temp1 &+ temp2
    }
    state[0] = state[0] &+ reg0
    state[1] = state[1] &+ reg1
    state[2] = state[2] &+ reg2
    state[3] = state[3] &+ reg3
    state[4] = state[4] &+ reg4
    state[5] = state[5] &+ reg5
    state[6] = state[6] &+ reg6
    state[7] = state[7] &+ reg7
  }
}
