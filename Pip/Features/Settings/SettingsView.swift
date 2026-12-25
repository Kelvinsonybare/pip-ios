import SwiftUI

struct SettingsView: View {
    @Bindable var preferences: Preferences
    /// Whether the user turned notifications off for Pip.
    let remindersAreOff: Bool
    /// `nil` when there are no accounts.
    let account: AccountModel.Phase?
    /// `nil` if it couldn't be read.
    let export: HabitExport?
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    let openAccount: () -> Void

    var body: some View {
        PageLayout(minGap: 130) {
            HStack(alignment: .top) {
                PageHeading(title: "Settings", detail: "Whatever suits you.")
                RoundButton(symbol: "xmark", label: "Close", action: close)
            }
        } gap: {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        } panel: {
            VStack(alignment: .leading, spacing: PipSpacing.medium) {
                ChipRow(
                    choices: Preferences.Appearance.allCases, selection: preferences.appearance, title: \.title,
                    theme: { _ in .slate }
                ) { preferences.appearance = $0 }
                VStack(alignment: .leading, spacing: 0) {
                    toggle("Animations", "Off keeps Pip and the screens still.", isOn: $preferences.isAnimated)
                    toggle("Reminders", "For habits that have a time.", isOn: $preferences.isReminding)
                    if preferences.isReminding && remindersAreOff { NotificationsOffHint() }
                    if let account {
                        Button(action: openAccount) { accountRow(account) }
                            .buttonStyle(.pressable)
                            .accessibilityIdentifier("account")
                    }
                    if let export {
                        ShareLink(item: export, preview: SharePreview("Pip.json")) {
                            row("Save a copy", "All your habits and history, in one file.", symbol: "square.and.arrow.up")
                        }
                        .buttonStyle(.pressable)
                    }
                    if let privacy = URL(string: "https://github.com/Kelvinsonybare/pip-ios/blob/main/PRIVACY.md") {
                        Link(destination: privacy) {
                            row("Privacy", "What Pip keeps, and where.", symbol: "arrow.up.right")
                        }
                        .buttonStyle(.pressable)
                    }
                }
                Text("Pip \(version)")
                    .font(PipTypography.caption)
                    .foregroundStyle(PipColor.inkSoft)
            }
        }
    }

    private func toggle(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        // A toggle with this for its label doesn't grow with it.
        HStack(spacing: PipSpacing.small) {
            words(title, detail)
                .accessibilityHidden(true)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .tint(HabitTheme.water.strong)
                .accessibilityHint(detail)
        }
        .padding(.vertical, PipSpacing.small)
        .frame(minHeight: 60)
    }

    @ViewBuilder private func accountRow(_ phase: AccountModel.Phase) -> some View {
        switch phase {
        case .guest: row("Keep Pip safe", "Save your habits to an account.", symbol: "chevron.right")
        case .signedIn(let account): row("Your account", "\(account.label)", symbol: "chevron.right")
        case .expired: row("Your account", "You've been signed out.", symbol: "chevron.right")
        }
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, symbol: String) -> some View {
        HStack(spacing: PipSpacing.small) {
            words(title, detail)
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PipColor.inkSoft)
                .frame(width: 28)
                .accessibilityHidden(true)
        }
        .padding(.vertical, PipSpacing.small)
        .frame(minHeight: 60)
        .contentShape(.rect)
    }

    private func words(_ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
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

    /// So that somebody who reports a problem can say which one they have.
    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }
}

/// Only the phone's settings can turn them back on.
struct NotificationsOffHint: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            if let settings = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(settings) }
        } label: {
            Text("Notifications are off for Pip. \(Text("Turn on").underline())")
                .font(PipTypography.caption)
                .foregroundStyle(PipColor.inkSoft)
                .multilineTextAlignment(.leading)
                .wholeText()
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.pressable)
    }
}

private extension Preferences.Appearance {
    var title: String {
        switch self {
        case .automatic: "Like my iPhone"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}
