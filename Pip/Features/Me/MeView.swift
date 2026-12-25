import SwiftUI

/// What the two of them have done together: points, badges, and what Pip wears.
struct MeView: View {
    let profile: Profile
    let points: Int
    let badges: Set<Badge>
    let companion: PipCompanion
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    let save: (Profile) -> Void

    @Environment(\.reduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var name: String
    @FocusState private var isTyping: Bool

    init(
        profile: Profile, points: Int, badges: Set<Badge>, companion: PipCompanion, gapChanged: @escaping (CGRect) -> Void,
        close: @escaping () -> Void, save: @escaping (Profile) -> Void
    ) {
        self.profile = profile
        self.points = points
        self.badges = badges
        self.companion = companion
        self.gapChanged = gapChanged
        self.close = close
        self.save = save
        _name = State(initialValue: profile.name)
    }

    var body: some View {
        PageLayout(minGap: 150) {
            HStack(alignment: .top) {
                PageHeading(title: "You and Pip", detail: "Every little thing earns points.")
                RoundButton(symbol: "xmark", label: "Close") {
                    saveName()
                    close()
                }
            }
        } gap: {
            PipArea(companion: companion, gapChanged: gapChanged)
        } panel: {
            VStack(alignment: .leading, spacing: PipSpacing.medium) {
                score
                coats
                nameField
                badgeGrid
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: isTyping) { if !isTyping { saveName() } }
    }

    // MARK: Points

    private var score: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(points.formatted())
                .font(PipTypography.value)
                .foregroundStyle(PipColor.ink)
                .accessibilityLabel("\(points) points")
                .accessibilityIdentifier("points")
            Text(next)
                .font(PipTypography.caption)
                .foregroundStyle(PipColor.inkSoft)
        }
        .wholeText()
    }

    private var next: String {
        guard let coat = Coat.allCases.first(where: { $0.points > points }) else {
            return String(localized: "points together. Every coat is yours.")
        }
        return String(localized: "points together. \(coat.points - points) more for the \(coat.title.lowercased()) coat.")
    }

    // MARK: Coats

    private var coats: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: 0, alignment: .top), count: typeSize.isAccessibilitySize ? 2 : 4)
        return LazyVGrid(columns: columns, spacing: PipSpacing.medium) {
            ForEach(Coat.allCases, id: \.self) { swatch($0) }
        }
        .sensoryFeedback(.selection, trigger: profile.coat)
    }

    private func swatch(_ coat: Coat) -> some View {
        let isWorn = profile.coat == coat
        // Whatever Pip already wears stays theirs.
        let isOpen = points >= coat.points || isWorn
        return Button {
            guard !isWorn else { return }
            var new = profile
            new.coat = coat
            save(new)
            companion.dressUp()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle().fill(coat.colour.opacity(isOpen ? 1 : 0.22))
                    if !isOpen {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(PipColor.ink)
                    }
                }
                .frame(width: 48, height: 48)
                .padding(4)
                .overlay { if isWorn { Circle().stroke(PipColor.ink, lineWidth: 2) } }
                Text(isOpen ? coat.title : "\(coat.points)")
                    .font(isWorn ? PipTypography.captionButton : PipTypography.caption)
                    .foregroundStyle(isWorn ? PipColor.ink : PipColor.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .disabled(!isOpen)
        .accessibilityLabel(isOpen ? "\(coat.title) coat" : "\(coat.title) coat, from \(coat.points) points")
        .accessibilityAddTraits(isWorn ? .isSelected : [])
    }

    // MARK: Name

    private var nameField: some View {
        TextField("Your name", text: $name, prompt: Text("What shall Pip call you?").foregroundStyle(PipColor.inkSoft))
            .font(PipTypography.button)
            .foregroundStyle(PipColor.ink)
            .multilineTextAlignment(.center)
            .textContentType(.givenName)
            .submitLabel(.done)
            .focused($isTyping)
            .padding(.horizontal, PipSpacing.page)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(HabitTheme.water.soft, in: Capsule())
            .contentShape(.capsule)
            .onTapGesture { isTyping = true }
            .accessibilityLabel("Your name")
    }

    private func saveName() {
        var new = profile
        new.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while !new.isValid { new.name.removeLast() }
        guard new != profile else { return }
        save(new)
    }

    // MARK: Badges

    private var badgeGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Badge.allCases, id: \.self) { badge in
                let isEarned = badges.contains(badge)
                VStack(alignment: .leading, spacing: 2) {
                    Text(badge.name)
                        .font(PipTypography.headline)
                        .foregroundStyle(PipColor.ink)
                    Text(badge.meaning)
                        .font(PipTypography.caption)
                        .foregroundStyle(PipColor.inkSoft)
                    Spacer(minLength: 12)
                    Squiggle(theme: badge.theme, progress: isEarned ? 1 : 0)
                        .frame(height: 20)
                }
                .multilineTextAlignment(.leading)
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 122, maxHeight: .infinity, alignment: .leading)
                .background(isEarned ? badge.theme.soft : PipColor.track, in: .rect(cornerRadius: 26, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityValue(isEarned ? "Earned" : "Still to come")
            }
        }
    }
}

extension Coat {
    var title: String {
        switch self {
        case .blue: "Blue"
        case .violet: "Violet"
        case .mint: "Mint"
        case .peach: "Peach"
        }
    }

    /// Roughly what the fur looks like.
    fileprivate var colour: Color {
        switch self {
        case .blue: Color(red: 0.29, green: 0.45, blue: 0.87)
        case .violet: Color(red: 0.58, green: 0.35, blue: 0.76)
        case .mint: Color(red: 0.23, green: 0.62, blue: 0.42)
        case .peach: Color(red: 0.95, green: 0.45, blue: 0.16)
        }
    }
}

extension Badge {
    var name: String {
        switch self {
        case .firstStep: "First step"
        case .gettingStarted: "Getting started"
        case .littleByLittle: "Little by little"
        case .consistencyClub: "Consistency club"
        }
    }

    var meaning: String {
        switch self {
        case .firstStep: "One habit, done"
        case .gettingStarted: "Something on three days"
        case .littleByLittle: "Ten habits done"
        case .consistencyClub: "A week that went to plan"
        }
    }

    fileprivate var theme: HabitTheme {
        switch self {
        case .firstStep: .water
        case .gettingStarted: .green
        case .littleByLittle: .violet
        case .consistencyClub: .peach
        }
    }
}
