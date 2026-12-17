import Testing
import TributariesKit
import TributariesUI

@testable import MetronomeComponent

/// Records what's shown, as the shared app's tabs or the standalone's windows would.
@MainActor
final class RecordingSurfaces: SurfaceHost {
    var shown: [String: Surface.Role] = [:]
    func show(_ surface: Surface) { shown[surface.id] = surface.role }
    func remove(id: String) { shown[id] = nil }
}

@MainActor
struct SurfaceTests {
    @Test func anInstanceShowsItsViewUntilItExits() async throws {
        let surfaces = RecordingSurfaces()
        let spec = makeMetronomeSpec(surfaces: surfaces)
        #expect(spec.name == "metronome")
        let behavior = await spec.make("metronome#1")
        #expect(surfaces.shown == ["metronome#1": .content])
        await behavior.component.exit()
        #expect(surfaces.shown.isEmpty)
    }
}
