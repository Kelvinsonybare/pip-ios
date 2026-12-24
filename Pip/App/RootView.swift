import SwiftUI

/// Placeholder until onboarding (Sprint 2) and the dashboard (Sprint 6).
struct RootView: View {
    var body: some View {
        VStack(spacing: PipSpacing.medium) {
            Text("Pip")
                .font(PipTypography.display)
                .foregroundStyle(PipColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Small steps. Better days. A little Pip along the way.")
                .font(PipTypography.body)
                .foregroundStyle(PipColor.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(PipSpacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PipColor.background)
    }
}

/// Shown instead of crashing, and without deleting anything, when the local
/// database or the app's configuration cannot be loaded.
struct LaunchFailedView: View {
    var body: some View {
        ContentUnavailableView(
            "Pip couldn't open",
            systemImage: "exclamationmark.triangle",
            description: Text("Nothing has been deleted. Try closing the app and opening it again.")
        )
    }
}

#Preview("Light") { RootView() }
#Preview("Dark") { RootView().preferredColorScheme(.dark) }
