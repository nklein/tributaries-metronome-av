import AVFoundation
import Logging
import MetronomeCore
import Synchronization

/// Plays one instance's clicks. Each render asks the PhaseBoard which arms pass
/// upright during the buffer, and starts each click at that exact sample.
final class AudioOutput: Sendable {
    private let board: PhaseBoard
    private let engine = Mutex<AVAudioEngine?>(nil)
    private let logger = Logger(label: "metronome.audio")

    init(board: PhaseBoard) {
        self.board = board
    }

    /// Starts the engine, if it isn't already running.
    func start() {
        engine.withLock { current in
            guard current == nil else { return }
            #if os(iOS)
            // Playback, so clicks sound with the ringer switch on silent too.
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try session.setActive(true)
            } catch {
                logger.error("Couldn't set up the audio session: \(error)")
            }
            #endif
            let engine = AVAudioEngine()
            let sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
            guard sampleRate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
                logger.error("No audio output device")
                return
            }
            let renderer = ClickRenderer(board: board, sampleRate: sampleRate)
            let source = AVAudioSourceNode(format: format) { _, timestamp, frameCount, buffers in
                renderer.render(timestamp: timestamp.pointee, frames: Int(frameCount), buffers: buffers)
            }
            engine.attach(source)
            engine.connect(source, to: engine.mainMixerNode, format: format)
            do {
                try engine.start()
                renderer.latency = engine.outputNode.presentationLatency
                current = engine
            } catch {
                logger.error("Couldn't start audio: \(error)")
            }
        }
    }

    func stop() {
        engine.withLock { current in
            current?.stop()
            current = nil
        }
    }
}

extension ClickRenderer {
    /// The render callback: fills each channel with the same clicks.
    func render(timestamp: AudioTimeStamp, frames: Int, buffers: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        let hostTime = timestamp.mFlags.contains(.hostTimeValid)
            ? HostClock.seconds(hostTime: timestamp.mHostTime) : HostClock.now()
        let channels = UnsafeMutableAudioBufferListPointer(buffers)
        guard let first = channels.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
        render(hostTime: hostTime, into: UnsafeMutableBufferPointer(start: first, count: frames))
        for channel in channels.dropFirst() {
            channel.mData?.copyMemory(from: first, byteCount: frames * MemoryLayout<Float>.size)
        }
        return noErr
    }
}
