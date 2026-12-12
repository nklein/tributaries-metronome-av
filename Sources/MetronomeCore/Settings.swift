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

/// A hue from 0 to 1 for an ID's color.
public func hue(for id: String) -> Double {
    Double((stableHash(id) >> 16) % 360) / 360
}
