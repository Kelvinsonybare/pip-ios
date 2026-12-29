import SwiftUI

/// Everything that Pip may say while the app is closed.
struct NotificationsView: View {
    @Bindable var preferences: Preferences
    /// Whether the user turned notifications off for Pip.
    let isOff: Bool
    let gapChanged: (CGRect) -> Void
    let close: () -> Void

    var body: some View {
        PageLayout(minGap: 130) {
            HStack(alignment: .top) {
                PageHeading(title: "Notifications", detail: "Few, and always friendly.", isOneWord: true)
                RoundButton(symbol: "chevron.left", label: "Back", action: close)
            }
        } gap: {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        } panel: {
            VStack(alignment: .leading, spacing: 0) {
                if isOff { NotificationsOffHint() }
                SettingToggle(title: "Reminders", detail: "For habits that have a time.", isOn: $preferences.isReminding)
                SettingToggle(
                    title: "Evening summary", detail: "At nine, on days when you did something.",
                    isOn: $preferences.isSummingUp)
                SettingToggle(
                    title: "Our week", detail: "On Sunday, what it all came to.", isOn: $preferences.isCelebrating)
                SettingToggle(
                    title: "A gentle hello", detail: "Once, after a few days without Pip.", isOn: $preferences.isInviting)
            }
        }
    }
}

struct SettingToggle: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { SettingWords(title: title, detail: detail) }
            .tint(HabitTheme.water.strong)
            .padding(.vertical, PipSpacing.small)
            .frame(minHeight: 60)
    }
}

struct SettingWords: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(PipTypography.button)
                .foregroundStyle(PipColor.ink)
            Text(detail)
                .font(PipTypography.caption)
                .foregroundStyle(PipColor.inkSoft)
        }
        .multilineTextAlignment(.leading)
        .wholeText()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
