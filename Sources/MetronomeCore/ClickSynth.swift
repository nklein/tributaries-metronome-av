import Foundation

/// Synthesizes clicks, sample-accurately, into an audio buffer.
///
/// Each click is a short, decaying sine with a quieter, faster-decaying partial
/// at 2.76 times its pitch, which makes it sound more like a wood block than a
/// beep. Ticks sound at the ID's pitch and tocks a fourth lower.
///
/// It's used only on the audio thread, and never allocates after `init`.
public struct ClickSynth {
    struct Voice {
        var active = false
        /// Samples to wait before it sounds.
        var delay = 0
        var phase = 0.0
        var step = 0.0
        var partialPhase = 0.0
        var partialStep = 0.0
        var level = 0.0
        var partialLevel = 0.0
        /// Samples since it started, for the attack.
        var age = 0
    }

    private var voices: [Voice]
    private var nextVoice = 0
    public let sampleRate: Double

    /// Samples over which a click rises, to keep its start from popping.
    private let attackSamples: Int

    public init(sampleRate: Double, voices: Int = 64) {
        self.sampleRate = sampleRate
        self.voices = Array(repeating: Voice(), count: voices)
        self.attackSamples = max(1, Int(sampleRate * 0.0005))
    }

    /// Starts a click `delay` samples into the next buffer. If every voice is
    /// busy, the oldest one is reused.
    public mutating func trigger(delay: Int, frequency: Double, tick: Bool) {
        let f = tick ? frequency : frequency * 0.75
        voices[nextVoice] = Voice(
            active: true, delay: max(0, delay),
            step: 2 * .pi * f / sampleRate,
            partialStep: 2 * .pi * f * 2.76 / sampleRate,
            level: tick ? 1 : 0.8, partialLevel: 0.35
        )
        nextVoice = (nextVoice + 1) % voices.count
    }

    /// Mixes every sounding click into `buffer`, overwriting it.
    public mutating func render(into buffer: UnsafeMutableBufferPointer<Float>, settings: Settings) {
        let ring = max(0.001, settings.clickMilliseconds / 1000)
        // Fall to 1/1000 (-60 dB) over `ring` seconds; the partial twice as fast.
        let decay = exp(log(0.001) / (ring * sampleRate))
        let partialDecay = decay * decay
        let gain = settings.volume

        for n in buffer.indices { buffer[n] = 0 }
        for v in voices.indices where voices[v].active {
            var voice = voices[v]
            for n in buffer.indices {
                if voice.delay > 0 {
                    voice.delay -= 1
                    continue
                }
                let attack = min(1, Double(voice.age) / Double(attackSamples))
                let sample = voice.level * sin(voice.phase) + voice.partialLevel * sin(voice.partialPhase)
                buffer[n] += Float(attack * sample)
                voice.phase += voice.step
                voice.partialPhase += voice.partialStep
                voice.level *= decay
                voice.partialLevel *= partialDecay
                voice.age += 1
                if voice.level < 0.001 {
                    voice.active = false
                    break
                }
            }
            voices[v] = voice
        }
        // A soft limit, so that many clicks at once saturate instead of clipping.
        for n in buffer.indices { buffer[n] = Float(tanh(gain * Double(buffer[n]))) }
    }
}
