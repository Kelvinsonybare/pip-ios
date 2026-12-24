import SwiftUI

struct HabitTile: View {
    let name: String
    let goal: HabitGoal
    let theme: HabitTheme
    let progress: Double
    var isTinted = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(PipTypography.headline)
                .foregroundStyle(PipColor.ink)
            Text(goal.summary)
                .font(PipTypography.caption)
                .foregroundStyle(PipColor.inkSoft)
            Spacer(minLength: 14)
            Squiggle(theme: theme, progress: progress)
                .frame(height: 24)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        .background(isTinted ? theme.soft : PipColor.track, in: .rect(cornerRadius: 26, style: .continuous))
        .contentShape(.rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

extension HabitGoal {
    /// "3,000 Steps"
    var summary: String {
        switch self {
        case .once: "Once"
        case .amount(let target, let unit): "\(target.formatted()) \(target == 1 ? Self.singular(unit) : unit)"
        }
    }

    /// "2 of 6 Glasses"
    func progress(_ value: Int) -> String {
        switch self {
        case .once: value > 0 ? "Done" : "Not done yet"
        case .amount: "\(value.formatted()) of \(summary)"
        }
    }

    private static func singular(_ unit: String) -> String {
        switch unit {
        case "Minutes": "Minute"
        case "Times": "Time"
        case "Pages": "Page"
        case "Glasses": "Glass"
        case "Steps": "Step"
        default: unit
        }
    }
}
