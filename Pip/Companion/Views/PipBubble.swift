import SwiftUI

struct PipBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(PipTypography.bubble)
            // Beyond this it would cover Pip. VoiceOver reads the line as well.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .foregroundStyle(PipColor.ink)
            .multilineTextAlignment(.center)
            .contentTransition(.opacity)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(HabitTheme.water.soft, in: Capsule())
            .overlay(alignment: .bottomLeading) {
                Tail()
                    .fill(HabitTheme.water.soft)
                    .frame(width: 16, height: 14)
                    .offset(x: 22, y: 11)
            }
    }

    private struct Tail: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + 3, y: rect.minY))
            path.addQuadCurve(
                to: CGPoint(x: rect.minX, y: rect.maxY),
                control: CGPoint(x: rect.minX + 5, y: rect.midY))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY),
                control: CGPoint(x: rect.maxX - 2, y: rect.midY + 2))
            path.closeSubpath()
            return path
        }
    }
}
