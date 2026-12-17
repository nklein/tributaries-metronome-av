import AppKit
import MetronomeCore
import SwiftUI

/// Every arm on a PhaseBoard, redrawn each display frame. Starts blank: an arm
/// fades in when its ID appears and out when it goes.
struct MetronomeView: View {
    let id: String
    let board: PhaseBoard

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                // timeline.date is when this frame will be shown. Reading it is also
                // what makes SwiftUI redraw the canvas on every tick.
                let t = HostClock.now() + timeline.date.timeIntervalSinceNow
                draw(in: &context, size: size, at: t)
            }
        }
        .background(.black)
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, at t: Double) {
        let pendulums = board.pendulums(at: t)
        let amplitude = board.settings.amplitudeDegrees * .pi / 180

        if !board.isRunning {
            context.draw(
                Text("\(id) · paused").font(.caption).foregroundStyle(.gray),
                at: CGPoint(x: 8, y: 8), anchor: .topLeading
            )
        }
        guard !pendulums.isEmpty else { return }

        // A grid about as wide as the window, in ID order.
        let count = pendulums.count
        let columns = max(1, Int((Double(count) * size.width / max(1, size.height)).squareRoot().rounded(.up)))
        let rows = Int((Double(count) / Double(columns)).rounded(.up))
        let cell = CGSize(width: size.width / CGFloat(columns), height: size.height / CGFloat(rows))
        let length = min(cell.height * 0.62, cell.width * 0.45 / max(0.2, sin(min(amplitude, .pi / 2))))

        for (n, p) in pendulums.enumerated() {
            let origin = CGPoint(x: CGFloat(n % columns) * cell.width, y: CGFloat(n / columns) * cell.height)
            let pivot = CGPoint(x: origin.x + cell.width / 2, y: origin.y + cell.height * 0.85)
            let angle = amplitude * sin(p.theta)
            let bob = CGPoint(x: pivot.x + length * sin(angle), y: pivot.y - length * cos(angle))
            let color = Color(hue: p.hue, saturation: idSaturation, brightness: idBrightness)
            let flash = max(0, 1 - p.sinceClick / 0.12)  // brightest just after a click

            var arm = Path()
            arm.move(to: pivot)
            arm.addLine(to: bob)
            context.stroke(arm, with: .color(.white.opacity(0.6 * p.opacity)), lineWidth: 3)

            let radius = length * (0.08 + 0.03 * flash)
            context.fill(
                Path(ellipseIn: CGRect(x: bob.x - radius, y: bob.y - radius, width: 2 * radius, height: 2 * radius)),
                with: .color(color.opacity(p.opacity * (0.75 + 0.25 * flash)))
            )
            context.draw(
                Text(p.id).font(.caption).foregroundStyle(.gray.opacity(p.opacity)),
                at: CGPoint(x: pivot.x, y: pivot.y + 6), anchor: .top
            )
        }
    }
}
