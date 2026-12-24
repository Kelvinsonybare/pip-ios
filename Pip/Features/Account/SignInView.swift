import AuthenticationServices
import SwiftUI

/// Signing in, and creating an account, which are the same thing: there is no
/// password, only Apple or a code by email.
struct SignInView: View {
    private enum Step { case method, email, code, fetching }

    let accounts: AccountModel
    /// Whether they came to get their habits back, rather than to save them.
    let isReturning: Bool
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    let done: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = Step.method
    @State private var email = ""
    @State private var code = ""
    @State private var nonce = AppleNonce()
    @State private var isWorking = false
    @State private var problem: String?

    private var address: String { email.trimmingCharacters(in: .whitespaces) }
    private var digits: String { code.filter(\.isNumber) }

    var body: some View {
        PageLayout {
            VStack(alignment: .leading, spacing: PipSpacing.small) {
                if step == .email || step == .code {
                    RoundButton(symbol: "chevron.left", label: "Back") { go(step == .code ? .email : .method) }
                }
                heading
            }
        } gap: {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        } panel: {
            VStack(spacing: 12) {
                if let problem {
                    Text(problem)
                        .font(PipTypography.body)
                        .foregroundStyle(PipColor.ink)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, PipSpacing.xSmall)
                        .accessibilityIdentifier("problem")
                }
                controls
            }
        }
        .onChange(of: problem) {
            if let problem { AccessibilityNotification.Announcement(problem).post() }
        }
    }

    @ViewBuilder private var heading: some View {
        switch step {
        case .method where isReturning:
            PageHeading(title: "Welcome back", detail: "Pip kept your habits for you.")
        case .method:
            PageHeading(title: "Keep Pip safe", detail: "An account saves your habits, so they're there on your next phone.")
        case .email:
            PageHeading(title: "What's your email?", detail: "We'll send you a code. No password.")
        case .code:
            PageHeading(title: "Check your email", detail: "We sent a code to \(address)")
        case .fetching:
            PageHeading(title: "One moment", detail: "Pip is getting your habits.")
        }
    }

    @ViewBuilder private var controls: some View {
        switch step {
        case .method:
            appleButton
            CapsuleButton(title: "Continue with email", isProminent: false) { go(.email) }
            QuietButton(title: isReturning ? "Go back" : "Not now", action: close)
        case .email:
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit(sendCode)
                .modifier(FieldStyle())
            CapsuleButton(title: "Send code", isWorking: isWorking, action: sendCode)
                .disabled(!address.contains("@"))
        case .code:
            TextField("Code", text: $code)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .modifier(FieldStyle())
            CapsuleButton(title: "Sign in", isWorking: isWorking) {
                attempt {
                    try await accounts.signIn(email: address, code: digits)
                    try await fetch()
                }
            }
            .disabled(digits.count < 6)
        case .fetching:
            if problem == nil {
                ProgressView().frame(minHeight: 58)
            } else {
                CapsuleButton(title: "Try again", isWorking: isWorking) { attempt(fetch) }
                QuietButton(title: "Later", action: close)
            }
        }
    }

    private var appleButton: some View {
        SignInWithAppleButton(.continue) { request in
            nonce = AppleNonce()
            request.requestedScopes = [.email]
            request.nonce = nonce.hash
        } onCompletion: { result in
            switch result {
            case .success(let authorization):
                guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else { return }
                attempt {
                    try await accounts.signIn(with: credential, nonce: nonce.value)
                    try await fetch()
                }
            case .failure(let error):
                // Changing your mind is not a problem.
                if (error as? ASAuthorizationError)?.code != .canceled { problem = AccountError.unknown.message }
            }
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        // The button does not follow a change of style by itself.
        .id(colorScheme)
        .frame(height: 58)
        .clipShape(Capsule())
    }

    private func sendCode() {
        attempt {
            try await accounts.sendCode(to: address)
            code = ""
            go(.code)
        }
    }

    private func fetch() async throws {
        go(.fetching)
        try await accounts.fetchHabits()
        done()
    }

    private func go(_ next: Step) {
        problem = nil
        withAnimation(PipMotion.reaction(reduceMotion: reduceMotion)) { step = next }
    }

    private func attempt(_ work: @escaping @MainActor () async throws -> Void) {
        guard !isWorking else { return }
        isWorking = true
        problem = nil
        Task {
            defer { isWorking = false }
            do {
                try await work()
            } catch {
                problem = (error as? AccountError ?? .unknown).message
            }
        }
    }
}

/// A large, quiet field that is ready to type in as soon as it appears.
private struct FieldStyle: ViewModifier {
    @FocusState private var isTyping: Bool

    func body(content: Content) -> some View {
        content
            .font(PipTypography.button)
            .foregroundStyle(PipColor.ink)
            .multilineTextAlignment(.center)
            .focused($isTyping)
            .padding(.horizontal, PipSpacing.page)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(PipColor.track, in: Capsule())
            .contentShape(.capsule)
            .onTapGesture { isTyping = true }
            .onAppear { isTyping = true }
    }
}
