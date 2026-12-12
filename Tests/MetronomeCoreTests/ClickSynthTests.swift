import Testing

@testable import MetronomeCore

/// Indices where the signal starts after silence.
private func onsets(_ samples: [Float], gap: Int = 100) -> [Int] {
    var result: [Int] = []
    var quiet = gap
    for (n, s) in samples.enumerated() {
        if abs(s) > 1e-6 {
            if quiet >= gap { result.append(n) }
            quiet = 0
        } else {
            quiet += 1
        }
    }
    return result
}

private func render(_ synth: inout ClickSynth, buffers: Int, size: Int, settings: Settings) -> [Float] {
    var out: [Float] = []
    var buffer = [Float](repeating: 0, count: size)
    for _ in 0..<buffers {
        buffer.withUnsafeMutableBufferPointer { synth.render(into: $0, settings: settings) }
        out += buffer
    }
    return out
}

struct ClickSynthTests {
    @Test func startsAtTheRequestedSample() {
        var synth = ClickSynth(sampleRate: 48000)
        synth.trigger(delay: 300, frequency: 1000, tick: true)
        let out = render(&synth, buffers: 1, size: 512, settings: Settings())
        #expect(onsets(out) == [301])  // the attack starts at zero on sample 300
    }

    @Test func aDelayCanReachIntoTheNextBuffer() {
        var synth = ClickSynth(sampleRate: 48000)
        synth.trigger(delay: 700, frequency: 1000, tick: true)
        let out = render(&synth, buffers: 2, size: 512, settings: Settings())
        #expect(onsets(out) == [701])
    }

    @Test func diesAwayWithinItsRingTime() {
        var synth = ClickSynth(sampleRate: 48000)
        var settings = Settings()
        settings.clickMilliseconds = 20
        synth.trigger(delay: 0, frequency: 1000, tick: true)
        let out = render(&synth, buffers: 4, size: 512, settings: settings)  // about 43 ms
        let lastSound = out.lastIndex { abs($0) > 1e-6 } ?? 0
        #expect(Double(lastSound) / 48000 <= 0.021)
    }

    @Test func volumeZeroIsSilent() {
        var synth = ClickSynth(sampleRate: 48000)
        var settings = Settings()
        settings.volume = 0
        synth.trigger(delay: 0, frequency: 1000, tick: true)
        #expect(render(&synth, buffers: 2, size: 512, settings: settings).allSatisfy { $0 == 0 })
    }

    @Test func manyClicksAtOnceStayWithinFullScale() {
        var synth = ClickSynth(sampleRate: 48000)
        var settings = Settings()
        settings.volume = 1
        for _ in 0..<64 { synth.trigger(delay: 10, frequency: 800, tick: true) }
        #expect(render(&synth, buffers: 2, size: 512, settings: settings).allSatisfy { abs($0) <= 1 })
    }

    @Test func renderingClearsWhatWasInTheBuffer() {
        var synth = ClickSynth(sampleRate: 48000)
        var buffer = [Float](repeating: 0.7, count: 256)
        buffer.withUnsafeMutableBufferPointer { synth.render(into: $0, settings: Settings()) }
        #expect(buffer.allSatisfy { $0 == 0 })
    }
}

struct ClickRendererTests {
    @Test func placesEachClickAtItsSample() {
        let board = PhaseBoard()
        board.setRunning(true, at: 100)
        let rate = 48000.0
        let renderer = ClickRenderer(board: board, sampleRate: rate)
        var out: [Float] = []
        var buffer = [Float](repeating: 0, count: 512)
        var t = 100.0
        // θ = 2π(t − 100) + 0.3: passes upright twice a second.
        while t < 102 {
            board.update(["a": (2 * .pi * (t - 100) + 0.3, 2 * .pi)], at: t)
            buffer.withUnsafeMutableBufferPointer { renderer.render(hostTime: t, into: $0) }
            out += buffer
            t += 512 / rate
        }
        let expected = (1...4).map { k in (Double(k) * .pi - 0.3) / (2 * .pi) }
        let found = onsets(out, gap: 2000).map { Double($0) / rate }
        #expect(found.count == expected.count)
        for (f, e) in zip(found, expected) {
            #expect(abs(f - e) < 2.5 / rate)  // within a sample or two
        }
    }
}
