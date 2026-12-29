import SwiftUI

struct SettingsView: View {
    @Bindable var preferences: Preferences
    /// Whether the user turned notifications off for Pip.
    let remindersAreOff: Bool
    /// Whether there is anybody to share with.
    let canShareUsage: Bool
    /// `nil` when there are no accounts.
    let account: AccountModel.Phase?
    /// `nil` if it couldn't be read.
    let export: HabitExport?
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    let openMe: () -> Void
    let openNotifications: () -> Void
    let openAccount: () -> Void

    var body: some View {
        PageLayout(minGap: 130) {
            HStack(alignment: .top) {
                PageHeading(title: "Settings", detail: "Whatever suits you.", isOneWord: true)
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
                    Button(action: openMe) { row("You and Pip", "Points, badges and Pip's coat.", symbol: "chevron.right") }
                        .buttonStyle(.pressable)
                        .accessibilityIdentifier("me")
                    Button(action: openNotifications) {
                        row("Notifications", remindersAreOff ? "Off for Pip on this iPhone." : "What Pip may say, and when.", symbol: "chevron.right")
                    }
                    .buttonStyle(.pressable)
                    .accessibilityIdentifier("notifications")
                    if let account {
                        Button(action: openAccount) { accountRow(account) }
                            .buttonStyle(.pressable)
                            .accessibilityIdentifier("account")
                    }
                    SettingToggle(
                        title: "Animations", detail: "Off keeps Pip and the screens still.", isOn: $preferences.isAnimated)
                    if canShareUsage {
                        SettingToggle(
                            title: "Help Pip get better", detail: "Counts which features are used. No names, no habits.",
                            isOn: $preferences.isSharingUsage)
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

    @ViewBuilder private func accountRow(_ phase: AccountModel.Phase) -> some View {
        switch phase {
        case .guest: row("Keep Pip safe", "Save your habits to an account.", symbol: "chevron.right")
        case .signedIn(let account): row("Your account", "\(account.label)", symbol: "chevron.right")
        case .expired: row("Your account", "You've been signed out.", symbol: "chevron.right")
        }
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, symbol: String) -> some View {
        HStack(spacing: PipSpacing.small) {
            SettingWords(title: title, detail: detail)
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
