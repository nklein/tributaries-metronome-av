import Synchronization

/// Fills audio buffers with a PhaseBoard's clicks: for each buffer, asks the
/// board which arms pass upright during it, and starts each click at that
/// exact sample.
///
/// Used only on the audio thread, one buffer at a time. It doesn't allocate
/// after `init`, unless more than 256 clicks fall in one buffer.
public final class ClickRenderer: @unchecked Sendable {
    public let board: PhaseBoard
    public let sampleRate: Double
    /// Seconds from a buffer's host time until it's heard. Set from any thread.
    public var latency: Double {
        get { Double(bitPattern: latencyBits.load(ordering: .relaxed)) }
        set { latencyBits.store(newValue.bitPattern, ordering: .relaxed) }
    }
    private let latencyBits = Atomic<UInt64>(0)
    private var synth: ClickSynth
    private var clicks: [PhaseBoard.Click] = []

    public init(board: PhaseBoard, sampleRate: Double) {
        self.board = board
        self.sampleRate = sampleRate
        self.synth = ClickSynth(sampleRate: sampleRate)
        clicks.reserveCapacity(256)
    }

    /// Renders one buffer whose first sample is at `hostTime` (host-clock seconds).
    public func render(hostTime: Double, into buffer: UnsafeMutableBufferPointer<Float>) {
        let start = hostTime + latency
        let end = start + Double(buffer.count) / sampleRate

        clicks.removeAll(keepingCapacity: true)
        board.collectClicks(from: start, to: end, into: &clicks)
        let settings = board.settings
        for click in clicks {
            let delay = Int(((click.time - start) * sampleRate).rounded(.down))
            synth.trigger(delay: delay, frequency: settings.pitchHz * click.pitch, tick: click.tick)
        }
        synth.render(into: buffer, settings: settings)
    }
}
