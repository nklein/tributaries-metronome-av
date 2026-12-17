import AVFoundation
import MetronomeCore
import Synchronization
import Testing

@testable import MetronomeComponent

struct AudioOutputTests {
    /// Runs the real render callback on the real output device, with the mixer
    /// muted, and counts the clicks it makes.
    @Test(.timeLimit(.minutes(1)))
    func theRenderCallbackClicksOnTheOutputDevice() async throws {
        let engine = AVAudioEngine()
        let sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        try #require(sampleRate > 0, "no audio output device")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))

        let board = PhaseBoard()
        board.setRunning(true)
        let renderer = ClickRenderer(board: board, sampleRate: sampleRate)
        let hostTimes = Mutex((valid: 0, total: 0))
        let source = AVAudioSourceNode(format: format) { _, timestamp, frames, buffers in
            hostTimes.withLock {
                $0.total += 1
                if timestamp.pointee.mFlags.contains(.hostTimeValid) { $0.valid += 1 }
            }
            return renderer.render(timestamp: timestamp.pointee, frames: Int(frames), buffers: buffers)
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0  // silent in the room

        let onsets = Mutex(0)
        let quiet = Mutex(10_000)
        source.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            guard let data = buffer.floatChannelData?[0] else { return }
            for n in 0..<Int(buffer.frameLength) {
                if abs(data[n]) > 1e-4 {
                    if quiet.withLock({ $0 }) > 2000 { onsets.withLock { $0 += 1 } }
                    quiet.withLock { $0 = 0 }
                } else {
                    quiet.withLock { $0 += 1 }
                }
            }
        }
        try engine.start()

        // Two arms, each passing upright 4 times a second, for 1.5 s.
        let start = HostClock.now()
        while HostClock.now() - start < 1.5 {
            let t = HostClock.now()
            board.update(["a": (4 * .pi * (t - start) + 0.1, 4 * .pi), "b": (4 * .pi * (t - start) + 1.7, 4 * .pi)], at: t)
            try await Task.sleep(for: .milliseconds(16))
        }
        engine.stop()

        let counts = hostTimes.withLock { $0 }
        #expect(counts.total > 0)
        #expect(counts.valid == counts.total)
        // About 2 arms × 4 × 1.5 s = 12 clicks, less any cut off at the ends.
        #expect((9...13).contains(onsets.withLock { $0 }))
    }
}
