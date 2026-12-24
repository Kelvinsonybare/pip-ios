import SwiftUI

/// A habit's progress as a line being drawn. Each theme has its own handwriting.
struct Squiggle: View {
    let theme: HabitTheme
    /// 0 to 1.
    let progress: Double

    var body: some View {
        let style = StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
        ZStack {
            SquiggleShape(theme: theme).stroke(theme.strong.opacity(0.18), style: style)
            SquiggleShape(theme: theme)
                .trim(from: 0, to: progress)
                .stroke(theme.strong, style: style)
                // A round cap would leave a dot at zero.
                .opacity(progress > 0 ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}

private struct SquiggleShape: Shape {
    let theme: HabitTheme

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: 2, dy: 2)
        var path = Path()
        for i in 0...160 {
            let t = Double(i) / 160
            let (lean, height) = wave(t)
            let point = CGPoint(
                x: rect.minX + rect.width * min(max(t + lean, 0), 1),
                y: rect.midY - rect.height / 2 * height)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    /// How far the pen leans sideways and rises at `t`.
    private func wave(_ t: Double) -> (lean: Double, height: Double) {
        let turn = 2 * Double.pi * t
        switch theme {
        case .water: return (0, sin(turn * 2.5) * 0.7)
        case .slate: return (0.022 * sin(turn * 4.5 + 1), sin(turn * 4.5))
        case .violet: return (0, tanh(2.4 * sin(turn * 2)) * 0.75)
        case .green: return (0, sin(turn * 8) * (0.35 + 0.6 * abs(sin(turn * 1.3 + 0.4))))
        case .peach: return (0.05 * sin(turn * 3), cos(turn * 3) * 0.8)
        }
    }
}
