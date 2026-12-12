import Testing

@testable import MetronomeCore

/// Feeds a board frames of θ = θ₀ + rate·t every `framePeriod`, and collects
/// clicks one audio buffer at a time, as the app does.
private func run(
    _ board: PhaseBoard, from start: Double = 0, until end: Double, rate: Double, theta0: Double = 0.5,
    id: String = "a", framePeriod: Double = 0.1, buffer: Double = 0.01
) -> [PhaseBoard.Click] {
    var clicks: [PhaseBoard.Click] = []
    var nextFrame = start
    var t = start
    while t < end - 1e-12 {
        if t >= nextFrame - 1e-12 {
            board.update([id: (theta0 + rate * t, rate)], at: t)
            nextFrame += framePeriod
        }
        board.collectClicks(from: t, to: t + buffer, into: &clicks)
        t += buffer
    }
    return clicks
}

struct PhaseBoardTests {
    @Test func clicksExactlyWhenTheArmPassesUpright() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        let clicks = run(board, until: 3, rate: .pi)  // one swing a second
        // θ = 0.5 + πt crosses kπ at t = k − 0.5/π.
        let expected = [1.0, 2.0, 3.0].map { $0 - 0.5 / .pi }
        #expect(clicks.count == 3)
        for (click, when) in zip(clicks, expected) {
            #expect(abs(click.time - when) < 1e-9)
        }
    }

    @Test func alternatesTickAndTock() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        let clicks = run(board, until: 4, rate: .pi)
        // k = 1, 2, 3, 4: odd multiples of π are tocks, even ones ticks.
        #expect(clicks.map(\.tick) == [false, true, false, true])
    }

    @Test func oneTickPerCycleOrNone() {
        let once = PhaseBoard()
        once.settings.ticksPerCycle = 1
        once.setRunning(true, at: 0)
        #expect(run(once, until: 4, rate: .pi).map(\.tick) == [true, true])

        let silent = PhaseBoard()
        silent.settings.ticksPerCycle = 0
        silent.setRunning(true, at: 0)
        #expect(run(silent, until: 4, rate: .pi).isEmpty)
    }

    @Test func eachIDHasItsOwnStablePitch() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        let clicks = run(board, until: 2, rate: .pi, id: "w1")
        #expect(Set(clicks.map(\.pitch)) == [pitchRatio(for: "w1")])
        #expect((1.0...(2 * 5.0 / 3)).contains(pitchRatio(for: "w1")))
    }

    @Test func doesNotClickWhenAnArmFirstAppearsOnTheLine() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        board.update(["a": (.pi, 1)], at: 0)  // exactly upright
        var clicks: [PhaseBoard.Click] = []
        board.collectClicks(from: 0, to: 0.01, into: &clicks)
        #expect(clicks.isEmpty)
    }

    @Test func silentAndStillWhilePaused() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        _ = run(board, until: 0.5, rate: .pi)
        let before = board.pendulums(at: 0.5)[0].theta
        board.setRunning(false, at: 0.5)
        let clicks = run(board, from: 0.5, until: 3, rate: .pi)
        #expect(clicks.isEmpty)
        #expect(board.pendulums(at: 3)[0].theta == before)
    }

    @Test func resumingDoesNotClickForTheSwingsMissed() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        _ = run(board, until: 0.5, rate: .pi)
        board.setRunning(false, at: 0.5)
        _ = run(board, from: 0.5, until: 2.5, rate: .pi)
        board.setRunning(true, at: 2.5)
        // Next crossing after resuming: θ = 0.5 + πt reaches 3π at t ≈ 2.84.
        let clicks = run(board, from: 2.5, until: 3.5, rate: .pi)
        #expect(clicks.count == 1)
        #expect(abs((clicks.first?.time ?? 0) - (3 - 0.5 / .pi)) < 1e-9)
    }

    @Test func aSmallStepBackDoesNotClickTwice() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        var clicks: [PhaseBoard.Click] = []
        board.update(["a": (.pi - 0.05, 1)], at: 0)
        board.collectClicks(from: 0, to: 0.01, into: &clicks)  // first look: no click
        board.collectClicks(from: 0.01, to: 0.1, into: &clicks)  // passes π at t = 0.05
        #expect(clicks.count == 1)
        // A new frame says θ was a little behind, back across π...
        board.update(["a": (.pi - 0.02, 1)], at: 0.1)
        board.collectClicks(from: 0.1, to: 0.11, into: &clicks)
        // ...and it crosses π again going forward: still only the one click.
        board.collectClicks(from: 0.11, to: 0.2, into: &clicks)
        #expect(clicks.count == 1)
    }

    @Test func aJumpOfSeveralSwingsResyncsWithoutClicking() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        var clicks: [PhaseBoard.Click] = []
        board.update(["a": (0.1, 1)], at: 0)
        board.collectClicks(from: 0, to: 0.01, into: &clicks)
        board.update(["a": (20, 1)], at: 0.01)  // as after the model resets
        board.collectClicks(from: 0.01, to: 0.02, into: &clicks)
        board.update(["a": (0.1, 1)], at: 0.02)  // and back again
        board.collectClicks(from: 0.02, to: 0.03, into: &clicks)
        #expect(clicks.isEmpty)
    }

    @Test func holdsStillAndFallsSilentWithoutFrames() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        board.update(["a": (0, .pi)], at: 0)
        var clicks: [PhaseBoard.Click] = []
        var t = 0.0
        while t < 3 {
            board.collectClicks(from: t, to: t + 0.01, into: &clicks)
            t += 0.01
        }
        // θ stops at π·0.5 after extrapolationLimit, short of the first crossing.
        #expect(clicks.isEmpty)
        #expect(board.pendulums(at: 3)[0].theta == .pi * PhaseBoard.extrapolationLimit)
    }

    @Test func goneIDsFadeOutSilently() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        board.update(["a": (0, 1), "b": (0, 1)], at: 0)
        board.update(["a": (0.1, 1)], at: 1)
        let fading = board.pendulums(at: 1.2)
        #expect(fading.map(\.id) == ["a", "b"])
        #expect(fading.count == 2 && fading[1].opacity < 1 && fading[1].opacity > 0)
        board.update(["a": (0.2, 1)], at: 2)
        #expect(board.pendulums(at: 2).map(\.id) == ["a"])
    }

    @Test func emptyFrameMeansNobody() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        board.update(["a": (0, 1)], at: 0)
        board.update([:], at: 1)
        board.update([:], at: 2)
        #expect(board.pendulums(at: 2).isEmpty)
    }

    @Test func resetForgetsEveryone() {
        let board = PhaseBoard()
        board.update(["a": (0, 1)], at: 0)
        board.reset()
        #expect(board.pendulums(at: 1).isEmpty)
    }

    @Test func armsFadeIn() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        board.update(["a": (0, 1)], at: 0)
        #expect(board.pendulums(at: PhaseBoard.fadeSeconds / 2).first?.opacity == 0.5)
        #expect(board.pendulums(at: 1).first?.opacity == 1)
    }

    @Test func flashMeasuresTimeSinceTheLastPass() {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        board.update(["a": (.pi - 0.1, 1)], at: 0)
        // At t = 0.2, θ = π + 0.1: it passed upright 0.1 s ago.
        #expect(abs((board.pendulums(at: 0.2).first?.sinceClick ?? 0) - 0.1) < 1e-12)
    }
}
