import SwiftUI

/// For a milestone: the habits' own squiggles come fluttering down around Pip.
/// Decorative; Pip says what it is for.
struct Cheer: View {
    /// Starts anew whenever this goes up.
    let trigger: Int

    @Environment(\.reduceMotion) private var reduceMotion
    @State private var started: Date?

    private static let length = 3.2

    var body: some View {
        TimelineView(.animation(paused: started == nil)) { timeline in
            Canvas { canvas, size in
                guard let started else { return }
                draw(canvas, size, timeline.date.timeIntervalSince(started))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { if !reduceMotion { started = .now } }
        .task(id: started) {
            guard started != nil else { return }
            try? await Task.sleep(for: .seconds(Self.length))
            if !Task.isCancelled { started = nil }
        }
    }

    private func draw(_ canvas: GraphicsContext, _ size: CGSize, _ time: Double) {
        let themes = HabitTheme.allCases
        for index in 0..<26 {
            // Spread out, but the same every time.
            let (a, b, c) = (scatter(index, 1), scatter(index, 2), scatter(index, 3))
            let age = time - a * 0.7
            let fall = age / (1.5 + b * 0.9)
            guard age > 0, fall < 1 else { continue }
            var piece = canvas
            piece.opacity = min(1, (1 - fall) * 4)
            piece.translateBy(
                x: size.width * (0.04 + 0.92 * c) + 14 * sin(age * 3 + b * 6),
                y: -20 + size.height * 0.62 * fall)
            piece.rotate(by: .radians(a * 6 + age * (b > 0.5 ? 1.6 : -1.6)))
            piece.stroke(
                Self.squiggle, with: .color(themes[index % themes.count].strong),
                style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
        }
    }

    private func scatter(_ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(index * 37 + salt * 101)) * 43_758.5453
        return value - value.rounded(.down)
    }

    private static let squiggle = Path { path in
        path.move(to: CGPoint(x: -13, y: 0))
        for x in stride(from: -13.0, through: 13, by: 1) {
            path.addLine(to: CGPoint(x: x, y: 5 * sin((x + 13) / 26 * 3 * .pi)))
        }
    }
}
