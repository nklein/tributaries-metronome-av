import AppKit
import MetronomeCore
import SwiftUI
import Testing

@testable import MetronomeComponent

@MainActor
struct MetronomeViewTests {
    /// Renders the view offscreen, so the drawing can be checked without a screen.
    private func render(_ board: PhaseBoard, to name: String) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: MetronomeView(id: "metronome#1", board: board).frame(width: 800, height: 450))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["METRONOME_TEST_IMAGES"] {
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
        return bitmap
    }

    private func brightPixels(_ bitmap: NSBitmapImageRep) -> Int {
        var count = 0
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
                if let c = bitmap.colorAt(x: x, y: y), c.brightnessComponent > 0.3 { count += 1 }
            }
        }
        return count
    }

    @Test func startsBlank() throws {
        let board = PhaseBoard()
        board.setRunning(true, at: 0)
        #expect(brightPixels(try render(board, to: "blank.png")) == 0)
    }

    @Test func drawsAnArmForEachID() throws {
        let board = PhaseBoard()
        board.setRunning(true)
        // Appeared a second ago, so fully faded in.
        board.update(["w1": (0, 6.3), "w2": (1, 6.3), "w3": (2, 6.3)], at: HostClock.now() - 1)
        let bitmap = try render(board, to: "three.png")
        #expect(brightPixels(bitmap) > 300)
    }
}
