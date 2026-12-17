# tributaries-metronome-av

A Tributaries sink, in Swift, that shows and sounds a metronome for each ID. It takes
(θ, dθ/dt) per ID, as the `kuramoto` model in
[tributaries-base-components](https://github.com/nklein/tributaries-base-components)
outputs. Each instance opens its own window. An arm swings at amplitude·sin θ, and
clicks each time it passes upright, where θ crosses a multiple of π. The clicks
alternate between tick and tock.

The window starts blank. An arm fades in when its ID appears and fades out when the ID
goes. Between frames, each arm moves on at its last dθ/dt. The audio uses the same
phases, so each click lands on the exact sample where its arm passes upright.

It is also a library, `MetronomeComponent`, which
[tributaries-app](https://github.com/nklein/tributaries-app) shows as a tab on macOS
and iPadOS: `makeMetronomeSpec(surfaces:)` gives the factory.

## Running it

You need macOS 15 or later and Xcode or its command-line tools. You don't need an Xcode
project: it's a Swift package.

```sh
swift run metronome-av --registry localhost:5700
```

The first build downloads the dependencies, including the generated protocol code from
the Buf Schema Registry. `.swiftpm/configuration/registries.json` tells SwiftPM where to
find packages whose names start with `buf.`. SwiftPM warns that the Buf archives are
"not signed". That's expected: the BSR doesn't sign them.

| Flag | Environment variable | Default |
|---|---|---|
| `--registry` | `TRIBUTARIES_REGISTRY` | `localhost:5700` |
| `--listen` | `TRIBUTARIES_LISTEN` | `[::]:0` (any free port) |
| `--advertise-host` | `TRIBUTARIES_ADVERTISE_HOST` | `localhost` |
| `--log-level` | `TRIBUTARIES_LOG_LEVEL` | `info` |

Ctrl-C, or Quit from its menu, unregisters the factory and closes every window.

## From the tributaries-ctrl REPL

```ts
const [walk, dist, weights, kura, metro] = await registry.createInstances(
  ["random-walk", "distances/single/2", "inverse-square/symmetric/1", "kuramoto/symmetric/1", "metronome"], 30)
await walk.configure({ count: 4 })
await dist.connect(walk)
await weights.connect(dist)
await kura.connect(weights)
await metro.connect(kura)
await Promise.all([walk, dist, weights, kura, metro].map((i) => i.start()))
await kura.configure({ coupling: 2 })    // hear them fall into step
```

## Configuration

| Setting | Default | |
|---|---|---|
| `amplitude_deg` | 30 | How far each arm swings either side of upright. |
| `volume` | 0.5 | 0 (silent) to 1. |
| `pitch_hz` | 660 | The lowest pitch. Each ID gets a note of a pentatonic scale over the two octaves above it, the same note every time. Tocks sound a fourth below ticks. |
| `click_ms` | 40 | How long each click rings. |
| `ticks_per_cycle` | 2 | 2 clicks on every pass, tick and tock; 1 only on ticks; 0 is silent. |

When paused, the arms hold still and nothing clicks. If no frame arrives for half a
second, the arms stop and fall silent too, rather than swinging on with no data behind
them.

## Layout

```
Sources/
  MetronomeCore/       phases, click timing, and click synthesis: no UI, no gRPC
  MetronomeComponent/  the component: its spec, view, and audio output (macOS and iOS)
  MetronomeAV/         the standalone app: the command line, and a window per instance
Tests/              one directory per target
```

The protocol plumbing comes from
[tributaries-swift-kit](https://github.com/nklein/tributaries-swift-kit).

`swift test` runs the tests. They include one test that runs the audio callback on the
real output device, with the output muted.
