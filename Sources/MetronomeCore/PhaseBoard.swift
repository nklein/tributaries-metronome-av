import Synchronization

/// The latest phase of every oscillator, shared by the network (which writes
/// it), the display, and the audio (which both extrapolate from it).
///
/// Each input frame gives (θ, dθ/dt) for each ID. θ is unwrapped: it keeps
/// growing. Between frames, θ(t) = θ₀ + (dθ/dt)·(t − t₀), where t₀ is when the
/// frame arrived. The arm is drawn at A·sin θ, so it passes upright whenever θ
/// crosses a multiple of π, and that's when it clicks.
public final class PhaseBoard: Sendable {
    /// Past this long without a new frame, the arms hold still and fall silent,
    /// rather than swinging on with no data behind them.
    public static let extrapolationLimit = 0.5
    /// How long an ID that has gone takes to fade out.
    public static let fadeSeconds = 0.4

    private let state = Mutex(State())

    struct Oscillator {
        var id: String
        var theta: Double
        var rate: Double
        /// Host-clock seconds when (theta, rate) arrived.
        var time: Double
        var appeared: Double
        var gone: Double?
        var pitch: Double
        var hue: Double
        /// floor(θ/π) when last checked for clicks; nil until the audio first
        /// sees this oscillator, so that it doesn't click on arrival.
        var lastIndex: Int?
        /// While paused, the phase the arm holds still at.
        var held: Double?

        func theta(at t: Double) -> Double {
            held ?? theta + rate * (min(t, time + PhaseBoard.extrapolationLimit) - time)
        }
    }

    struct State {
        var oscillators: [Oscillator] = []  // sorted by ID
        var running = false
        var settings = Settings()
    }

    public init() {}

    public var settings: Settings {
        get { state.withLock { $0.settings } }
        set { state.withLock { $0.settings = newValue } }
    }

    public var isRunning: Bool { state.withLock { $0.running } }

    /// Starts or pauses. While paused, each arm holds still where it was, and
    /// nothing clicks. Arms that appear while paused hold still where they arrive.
    public func setRunning(_ running: Bool, at t: Double = HostClock.now()) {
        state.withLock { s in
            guard s.running != running else { return }
            s.running = running
            for i in s.oscillators.indices {
                s.oscillators[i].held = running ? nil : s.oscillators[i].theta(at: t)
                s.oscillators[i].lastIndex = nil
            }
        }
    }

    /// Forgets every oscillator.
    public func reset() {
        state.withLock { $0.oscillators = [] }
    }

    /// Takes a frame: (θ, dθ/dt) for every ID that exists now. IDs missing
    /// from it have gone, and fade out.
    public func update(_ phases: [String: (theta: Double, rate: Double)], at t: Double = HostClock.now()) {
        state.withLock { s in
            var byID: [String: Oscillator] = [:]
            for old in s.oscillators {
                if phases[old.id] == nil {
                    var gone = old
                    gone.gone = gone.gone ?? t
                    if t - gone.gone! < Self.fadeSeconds { byID[old.id] = gone }
                } else {
                    byID[old.id] = old
                }
            }
            for (id, phase) in phases {
                var o = byID[id] ?? Oscillator(
                    id: id, theta: phase.theta, rate: phase.rate, time: t, appeared: t,
                    pitch: pitchRatio(for: id), hue: hue(for: id)
                )
                if o.gone != nil { o.appeared = t; o.gone = nil; o.lastIndex = nil }
                o.theta = phase.theta
                o.rate = phase.rate
                o.time = t
                if !s.running, o.held == nil { o.held = phase.theta }
                byID[id] = o
            }
            s.oscillators = byID.values.sorted { $0.id < $1.id }
        }
    }

    /// One arm, as the display draws it.
    public struct Pendulum: Sendable, Equatable {
        public var id: String
        /// Unwrapped phase; the arm is at amplitude·sin θ.
        public var theta: Double
        /// Seconds since the arm last passed upright, for a flash on each click.
        public var sinceClick: Double
        /// 0 to 1: fading in when it appears and out when it goes.
        public var opacity: Double
        public var hue: Double
    }

    /// Every arm at time t, in ID order.
    public func pendulums(at t: Double) -> [Pendulum] {
        state.withLock { s in
            s.oscillators.map { o in
                let theta = o.theta(at: t)
                let past = theta - (theta / .pi).rounded(.down) * .pi
                let sinceClick = o.rate > 0 ? past / o.rate : .infinity
                let fadeIn = min(1, (t - o.appeared) / Self.fadeSeconds)
                let fadeOut = o.gone.map { max(0, 1 - (t - $0) / Self.fadeSeconds) } ?? 1
                return Pendulum(id: o.id, theta: theta, sinceClick: sinceClick, opacity: fadeIn * fadeOut, hue: o.hue)
            }.filter { $0.opacity > 0 }
        }
    }

    /// One click: when, at what pitch (a ratio to `Settings.pitchHz`), and
    /// whether it's a tick (θ a multiple of 2π) or a tock.
    public struct Click: Sendable, Equatable {
        public var time: Double
        public var pitch: Double
        public var tick: Bool
    }

    /// Appends the clicks due in [start, end) to `clicks`, at the exact time
    /// each arm passes upright. The audio calls this once per buffer, with
    /// `clicks` reserved ahead, so it doesn't allocate.
    ///
    /// Clicks only go forward: a new frame that moves θ back a little doesn't
    /// click twice. A jump of more than one swing, as after a reset, resyncs
    /// without clicking.
    public func collectClicks(from start: Double, to end: Double, into clicks: inout [Click]) {
        state.withLock { s in
            let perCycle = s.settings.ticksPerCycle
            for i in s.oscillators.indices {
                let o = s.oscillators[i]
                guard s.running, o.gone == nil else {
                    s.oscillators[i].lastIndex = nil
                    continue
                }
                let index = Int((o.theta(at: end) / .pi).rounded(.down))
                guard let last = o.lastIndex, index > last else {
                    if o.lastIndex == nil || index < (o.lastIndex ?? 0) - 1 {
                        s.oscillators[i].lastIndex = index
                    }
                    continue
                }
                s.oscillators[i].lastIndex = index
                guard index - last <= 2, perCycle > 0 else { continue }
                for k in (last + 1)...index {
                    let tick = k % 2 == 0
                    if perCycle == 1, !tick { continue }
                    var when = o.rate > 0 ? o.time + (Double(k) * .pi - o.theta) / o.rate : start
                    when = min(max(when, start), end)
                    clicks.append(Click(time: when, pitch: o.pitch, tick: tick))
                }
            }
        }
    }
}
