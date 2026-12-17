import CoreGraphics
import MetronomeCore
import TributariesKit
import TributariesUI

/// The configuration schema. `settings(from:)` reads it into `Settings`.
let schema: JSONValue = [
    "type": "object",
    "additionalProperties": false,
    "properties": [
        "amplitude_deg": [
            "type": "number", "exclusiveMinimum": 0, "maximum": 90, "default": 30,
            "description": "How far each arm swings either side of upright, in degrees.",
        ],
        "volume": [
            "type": "number", "minimum": 0, "maximum": 1, "default": 0.5,
            "description": "Output level, from 0 (silent) to 1.",
        ],
        "pitch_hz": [
            "type": "number", "minimum": 50, "maximum": 4000, "default": 660,
            "description": .string(
                "The lowest click pitch. Each ID gets a note of a pentatonic scale "
                    + "over the two octaves above it, the same note every time."
            ),
        ],
        "click_ms": [
            "type": "number", "minimum": 5, "maximum": 1000, "default": 40,
            "description": "How long each click rings, in milliseconds.",
        ],
        "ticks_per_cycle": [
            "type": "integer", "enum": [0, 1, 2], "default": 2,
            "description": .string(
                "2 clicks each time an arm passes upright, alternating tick and tock; "
                    + "1 clicks only the ticks, once per cycle; 0 is silent."
            ),
        ],
    ],
]

/// Reads a configuration, already checked against `schema`, into `Settings`.
func settings(from config: [String: JSONValue]) -> Settings {
    var s = Settings()
    s.amplitudeDegrees = config["amplitude_deg"]?.doubleValue ?? s.amplitudeDegrees
    s.volume = config["volume"]?.doubleValue ?? s.volume
    s.pitchHz = config["pitch_hz"]?.doubleValue ?? s.pitchHz
    s.clickMilliseconds = config["click_ms"]?.doubleValue ?? s.clickMilliseconds
    s.ticksPerCycle = config["ticks_per_cycle"]?.doubleValue.map { Int($0) } ?? s.ticksPerCycle
    return s
}

/// The metronome factory. Each instance shows its view as a `.content` surface
/// on `surfaces`: a window of its own in the standalone app, a tab in the shared one.
public func makeMetronomeSpec(surfaces: any SurfaceHost) -> FactorySpec {
    FactorySpec(
        name: "metronome",
        description: "Shows a metronome for each ID, in its own window, and clicks each time an arm "
            + "passes upright. Takes (θ, dθ/dt) per ID, such as kuramoto's output; the arm is at "
            + "amplitude·sin θ, so it clicks whenever θ crosses a multiple of π.",
        input: PortSpec(.single, 2),
        configSchema: schema,
        make: { id in await MetronomeSink.make(id: id, surfaces: surfaces) }
    )
}

/// One instance: a view and an audio output, both drawing on one PhaseBoard.
final class MetronomeSink: Sink {
    let id: String
    let board = PhaseBoard()
    private let audio: AudioOutput
    private let surfaces: any SurfaceHost

    @MainActor
    static func make(id: String, surfaces: any SurfaceHost) -> MetronomeSink {
        let sink = MetronomeSink(id: id, surfaces: surfaces)
        surfaces.show(Surface(id: id, preferredSize: CGSize(width: 800, height: 450)) {
            MetronomeView(id: id, board: sink.board)
        })
        return sink
    }

    private init(id: String, surfaces: any SurfaceHost) {
        self.id = id
        self.surfaces = surfaces
        self.audio = AudioOutput(board: board)
    }

    func configure(_ config: [String: JSONValue]) throws {
        board.settings = settings(from: config)
    }

    func reset() {
        board.reset()
    }

    func receive(_ snapshot: Snapshot) {
        var phases: [String: (theta: Double, rate: Double)] = [:]
        for (key, values) in snapshot.entries {
            if case let .single(id) = key { phases[id] = (values[0], values[1]) }
        }
        board.update(phases)
    }

    func runStateChanged(_ state: RunState) {
        board.setRunning(state == .running)
        if state == .running { audio.start() }  // stays running while paused, silent
    }

    func exit() async {
        audio.stop()
        await MainActor.run { [surfaces, id] in surfaces.remove(id: id) }
    }
}
