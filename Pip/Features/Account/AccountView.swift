import AuthenticationServices
import SwiftUI

struct AccountView: View {
    private enum Question { case unsaved(Int), delete }

    let accounts: AccountModel
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    let signIn: () -> Void
    /// The habits are no longer on this device.
    let left: () -> Void

    @Environment(\.authorizationController) private var authorization
    @State private var isWorking = false
    @State private var question: Question?
    @State private var problem: String?

    var body: some View {
        let phase = accounts.phase
        PageLayout {
            HStack(alignment: .top) {
                PageHeading(title: "Your account", detail: detail(phase))
                RoundButton(symbol: "xmark", label: "Close", action: close)
            }
        } gap: {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        } panel: {
            VStack(spacing: 12) {
                if phase == .expired {
                    CapsuleButton(title: "Sign in again", action: signIn)
                    CapsuleButton(title: "Remove from this iPhone", isProminent: false, isWorking: isWorking, action: leave)
                } else {
                    SyncStatusRow(status: accounts.syncer.status) { accounts.syncer.start(fetching: true) }
                        .padding(.bottom, PipSpacing.small)
                    CapsuleButton(title: "Sign out", isProminent: false, isWorking: isWorking, action: leave)
                    QuietButton(title: "Delete account") { question = .delete }
                }
            }
            .disabled(isWorking)
        }
        .alert(title, isPresented: isAsking, presenting: question) { question in
            switch question {
            case .unsaved: Button("Leave without saving", role: .destructive) { attempt { try await accounts.signOut() } }
            case .delete: Button("Delete everything", role: .destructive) { attempt(delete) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { question in
            switch question {
            case .unsaved(let count): Text("^[\(count) change](inflect: true) couldn't be saved to your account yet, and would be lost.")
            case .delete: Text("Your habits and their history will be gone, on every device. This can't be undone.")
            }
        }
        .alert("That didn't work", isPresented: hasProblem, presenting: problem) { _ in
            Button("OK") {}
        } message: {
            Text($0)
        }
    }

    private func detail(_ phase: AccountModel.Phase) -> LocalizedStringKey {
        switch phase {
        case .signedIn(let account): "\(account.label)"
        case .expired: "You've been signed out. Your habits are still here, but new ones aren't being saved to your account."
        case .guest: ""
        }
    }

    private var title: LocalizedStringKey {
        if case .delete = question { "Delete your account?" } else { "Leave without saving?" }
    }
    private var isAsking: Binding<Bool> {
        Binding { question != nil } set: { if !$0 { question = nil } }
    }
    private var hasProblem: Binding<Bool> {
        Binding { problem != nil } set: { if !$0 { problem = nil } }
    }

    private func leave() {
        attempt {
            let unsaved = try await accounts.unsavedChanges()
            if unsaved > 0 { question = .unsaved(unsaved) } else { try await accounts.signOut() }
        }
    }

    /// Apple wants to know, and for that somebody has to sign in once more.
    private func delete() async throws {
        var code: String?
        if case .signedIn(let account) = accounts.phase, account.usesApple {
            do {
                let request = ASAuthorizationAppleIDProvider().createRequest()
                if case .appleID(let credential) = try await authorization.performRequest(request) {
                    code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
                }
            } catch let error as ASAuthorizationError where error.code == .canceled {
                return
            } catch {
                // Apple being out of reach must not keep anybody from leaving.
            }
        }
        try await accounts.deleteAccount(appleCode: code)
    }

    private func attempt(_ work: @escaping @MainActor () async throws -> Void) {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await work()
                if accounts.phase == .guest { left() }
            } catch {
                problem = (error as? AccountError ?? .unknown).message
            }
        }
    }
}

/// Says exactly how far the changes got, and never more than the server confirmed.
private struct SyncStatusRow: View {
    let status: Syncer.Status
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(HabitTheme.water.strong)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 46, height: 46)
                .background(HabitTheme.water.soft, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(PipTypography.headline)
                    .foregroundStyle(PipColor.ink)
                Text(detail)
                    .font(PipTypography.caption)
                    .foregroundStyle(PipColor.inkSoft)
            }
            .wholeText()
            .frame(maxWidth: .infinity, alignment: .leading)
            if case .waiting = status {
                RoundButton(symbol: "arrow.clockwise", label: "Try now", action: retry)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var symbol: String {
        switch status {
        case .saved: "checkmark"
        case .syncing: "arrow.up.arrow.down"
        case .waiting, .signedOut: "icloud.slash"
        }
    }

    private var title: LocalizedStringKey {
        switch status {
        case .saved: "Everything is saved"
        case .syncing: "Saving"
        case .waiting(0), .signedOut: "Can't reach your account"
        case .waiting(let count): "^[\(count) change](inflect: true) waiting"
        }
    }

    private var detail: LocalizedStringKey {
        switch status {
        case .saved: "Pip remembers it all."
        case .syncing: "This only takes a moment."
        case .waiting, .signedOut: "Safe on this iPhone. Pip will keep trying."
        }
    }
}
