import SwiftUI

/// For somebody who has been away. No numbers and nothing to catch up on, only one
/// small thing they could do.
struct ComebackView: View {
    let step: StartAction
    let habit: Habit
    let companion: PipCompanion
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let start: () -> Void
    /// To other days or times, or a pause.
    let changePlan: () -> Void
    let close: () -> Void

    var body: some View {
        PageLayout {
            PageHeading(title: "Good to see you", detail: "No catching up. Everything you did still counts.")
        } gap: {
            PipArea(companion: companion, gapChanged: gapChanged)
        } panel: {
            Text("One little thing for \(habit.name)?")
                .font(PipTypography.body)
                .foregroundStyle(PipColor.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.bottom, 12)
            CapsuleButton(title: "\(step.title)", action: start)
            CapsuleButton(title: "Change the plan", isProminent: false, action: changePlan)
                .padding(.top, PipSpacing.small)
            QuietButton(title: "Just looking around", action: close)
                .padding(.top, PipSpacing.xSmall)
        }
        .onAppear { companion.welcomeBack() }
    }
}
