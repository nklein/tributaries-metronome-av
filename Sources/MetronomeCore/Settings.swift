/// How the metronomes look and sound. The app fills this in from the
/// instance's configuration; see `MetronomeAV/Component.swift` for the schema.
public struct Settings: Sendable, Equatable {
    /// How far each arm swings either side of upright, in degrees.
    public var amplitudeDegrees: Double = 30
    /// Output level, 0 to 1.
    public var volume: Double = 0.5
    /// The lowest pitch. Each ID gets a note of a pentatonic scale above it.
    public var pitchHz: Double = 880
    /// How long a click rings, in milliseconds, until it has died away.
    public var clickMilliseconds: Double = 40
    /// 2 clicks at each pass through upright (θ a multiple of π), alternating
    /// tick and tock; 1 clicks only on ticks (θ a multiple of 2π); 0 is silent.
    public var ticksPerCycle: Int = 2

    public init() {}
}

/// A pentatonic major scale, as ratios to the root.
let pentatonic: [Double] = [1, 9.0 / 8, 5.0 / 4, 3.0 / 2, 5.0 / 3]

/// FNV-1a: a hash of an ID that's the same in every run, unlike `hashValue`.
/// Used for pitches, which only this component has.
func stableHash(_ id: String) -> UInt64 {
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in id.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 0x0000_0100_0000_01b3
    }
    return hash
}

/// The ratio to `pitchHz` for an ID's note: one of ten, over two octaves.
public func pitchRatio(for id: String) -> Double {
    let n = Int(stableHash(id) % 10)
    return pentatonic[n % 5] * (n < 5 ? 1 : 2)
}

// An ID's color, the same in every Tributaries component that draws IDs (see
// "Colors" in tributaries-proto's README): in HSV, the hue is the CRC-32 of
// the ID's UTF-8 bytes, mod 360 degrees, with saturation 0.65 and value 0.95.
// "d1" is hue 22°, #f28f55.

/// An ID's hue, from 0 to 1.
public func hue(for id: String) -> Double {
    Double(crc32(id) % 360) / 360
}

/// The saturation of every ID's color.
public let idSaturation = 0.65

/// The brightness (HSV value) of every ID's color.
public let idBrightness = 0.95

private let crcTable: [UInt32] = (0..<256).map { n in
    var c = UInt32(n)
    for _ in 0..<8 { c = c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
    return c
}

/// CRC-32 (the zlib and PNG one) of a string's UTF-8 bytes.
func crc32(_ text: String) -> UInt32 {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in text.utf8 {
        crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
    }
    return crc ^ 0xFFFF_FFFF
}
