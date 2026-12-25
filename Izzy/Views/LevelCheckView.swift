import SwiftUI

/// The onboarding's level check: an invitation, eight meaning questions, then the levels it recommends.
/// The onboarding owns the stage, so its title, text and buttons follow along: they start the check, take
/// its levels, and leave skipping one tap away throughout.
struct LevelCheckView: View {
    enum Stage: Equatable {
        case invitation, asking
        case result(Set<PhraseDifficulty>, correct: [PhraseDifficulty: Int], asked: [PhraseDifficulty: Int])
    }

    @Environment(LearningStore.self) private var store
    @Environment(\.appAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduce(systemReduceMotion) }
    @Binding var stage: Stage
    /// On a small iPhone the cards lie closer to the edges of their panel.
    var isShort = false
    /// Free expressions, so the learner meets them again without Pro; a missing one gives way to its level's first.
    private static let samples: [PhraseDifficulty: String] = [
        .a2: "25-look-for", .b1: "20-figure-out", .b2: "09-reach-out", .c1: "idiom-turn-a-blind-eye",
    ]
    @State private var check: LevelCheck?
    @State private var index = 0
    /// The current question has been answered; its answer shows for a moment before the next one.
    @State private var answered = false
    /// The choice made, nil for “not sure”.
    @State private var picked: Int?
    @State private var correct: [PhraseDifficulty: Int] = [:]
    @State private var asked: [PhraseDifficulty: Int] = [:]
    /// The recommended cards have slid out of the file, a moment after the result appears.
    @State private var isDrawn = false
    /// Moves on from an answered question; skipping the check in that moment leaves it behind.
    @State private var moveOn: Task<Void, Never>?
    private var japanese: Bool { store.data.meaningLanguage == .japanese }

    var body: some View {
        Group {
            switch stage {
            case .invitation: invitation
            case .asking: if let check, check.questions.indices.contains(index) { question(check.questions[index], of: check.questions.count) }
            case .result(let recommended, let correct, let asked): result(recommended, correct: correct, asked: asked)
            }
        }.onChange(of: stage) { _, stage in if stage == .asking { start() } }
            .onDisappear { moveOn?.cancel() }
    }

    /// What a level is, shown rather than explained: a card for each, with an expression that belongs there.
    private var invitation: some View {
        VStack(spacing: Spacing.sm) {
            cardFile(LevelCheck.levels) { level in
                let name = Text(sample(level)?.phrase ?? "").phraseFont(.title2)
                let label = Text(verbatim: level.label(for: store.data.difficultyDisplay)).font(.caption).foregroundStyle(Palette.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) { name; Spacer(minLength: Spacing.sm); label }.lineLimit(1)
                    VStack(alignment: .leading, spacing: Spacing.xxs) { label; name.fixedSize(horizontal: false, vertical: true) }
                }
            }.accessibilityElement(children: .combine)
                .accessibilityIdentifier("levelCheckInvitation")
            Text(japanese ? "結果は、設定の「学習するレベル」でいつでも変えられます。" : "Change it any time in Settings, under Levels to learn.")
                .font(.caption).foregroundStyle(Palette.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func sample(_ level: PhraseDifficulty) -> Phrase? {
        store.phrases.first { $0.id == Self.samples[level] }
            ?? store.phrases.first { $0.difficulty == level && AccessPolicy.freePhraseIDs.contains($0.id) }
    }

    /// Cards filed from the easiest level at the back to the hardest in front, over Home's landscape. The next
    /// card covers only the blank foot of this one, at every text size. Drawn cards slide out to the side.
    private func cardFile<Print: View>(_ levels: [PhraseDifficulty], drawn: Set<PhraseDifficulty> = [],
                                       @ViewBuilder print: @escaping (PhraseDifficulty) -> Print) -> some View {
        VStack(spacing: -Spacing.xl) {
            ForEach(Array(levels.enumerated()), id: \.element) { place, level in
                let isDrawn = drawn.contains(level)
                print(level).foregroundStyle(Palette.ink).opacity(drawn.isEmpty || isDrawn ? 1 : 0.5)
                    .padding(.horizontal, Spacing.lg).padding(.top, Spacing.md)
                    .padding(.bottom, place == levels.count - 1 ? Spacing.lg : Spacing.md + Spacing.xl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background { CardPaper(lifted: isDrawn) }
                    .overlay { RoundedRectangle(cornerRadius: Radius.large).strokeBorder(accent.mark, lineWidth: 2).opacity(isDrawn ? 1 : 0) }
                    .rotationEffect(.degrees([-1.4, 0.9, -0.7, 0.5][place % 4]))
                    .offset(x: isDrawn ? 14 : 0)
            }
        }.padding(.horizontal, Spacing.lg).padding(.vertical, isShort ? Spacing.lg : Spacing.xl)
            .frame(maxWidth: .infinity, minHeight: isShort ? 300 : 360, maxHeight: .infinity)
            .background { TodayLandscapeBackground(background: store.data.background(fullAccess: false)) }
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
            .overlay { RoundedRectangle(cornerRadius: Radius.large).strokeBorder(Palette.secondary.opacity(0.15)) }
            .contentShape(.accessibility, RoundedRectangle(cornerRadius: Radius.large))
    }

    private func question(_ question: LevelCheck.Question, of total: Int) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(verbatim: "\(index + 1) / \(total)").font(.caption.monospacedDigit()).foregroundStyle(Palette.secondary)
                .accessibilityLabel(japanese ? "全\(total)問中\(index + 1)問目" : "Question \(index + 1) of \(total)")
            Text(question.phrase.phrase).phraseFont(.largeTitle).lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityIdentifier("levelCheckPhrase")
            VStack(spacing: Spacing.xs) {
                ForEach(Array(question.choices.enumerated()), id: \.offset) { choice, text in
                    Button { answer(choice, for: question) } label: {
                        HStack(spacing: Spacing.sm) {
                            Text(text).font(.subheadline).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if answered, choice == question.answer {
                                Image(systemName: "checkmark").accessibilityLabel(japanese ? "正解" : "Correct")
                            } else if answered, picked == choice {
                                Image(systemName: "xmark").accessibilityLabel(japanese ? "不正解" : "Incorrect")
                            }
                        }.padding(Spacing.md).frame(minHeight: 48)
                            .selectionSurface(answered && choice == question.answer, cornerRadius: Radius.medium)
                            .opacity(answered && choice != question.answer && picked != choice ? 0.5 : 1)
                    }.buttonStyle(PressStyle()).disabled(answered)
                        .accessibilityIdentifier("levelCheckChoice-\(choice)")
                }
            }
            Button(japanese ? "わからない" : "Not sure") { answer(nil, for: question) }
                .font(Typography.control).frame(minHeight: 44).buttonStyle(PressStyle()).disabled(answered)
                .accessibilityIdentifier("levelCheckNotSure")
        }.frame(maxWidth: .infinity, alignment: .leading)
            .id(question.id)
            .sensoryFeedback(.selection, trigger: index)
    }

    /// How each level went, marked on its card, with the levels to start from drawn out of the file. The
    /// onboarding's title and text name the recommendation.
    private func result(_ recommended: Set<PhraseDifficulty>, correct: [PhraseDifficulty: Int], asked: [PhraseDifficulty: Int]) -> some View {
        cardFile(Set(LevelCheck.levels).union(recommended).sorted(), drawn: isDrawn ? recommended : []) { level in
            let right = correct[level] ?? 0, total = asked[level] ?? 0
            HStack(spacing: Spacing.sm) {
                Text(verbatim: level.label(for: store.data.difficultyDisplay)).font(Typography.section)
                Spacer(minLength: 0)
                HStack(spacing: Spacing.xs) {
                    ForEach(0..<total, id: \.self) { dot in
                        Image(systemName: dot < right ? "circle.fill" : "circle")
                            .foregroundStyle(dot < right ? accent.mark : Palette.secondary)
                    }
                }.font(.subheadline)
            }.accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: level.label(for: store.data.difficultyDisplay)))
                .accessibilityValue(total == 0 ? "" : japanese ? "\(total)問中\(right)問正解" : "\(right) of \(total) right")
                .accessibilityAddTraits(recommended.contains(level) ? .isSelected : [])
        }.accessibilityIdentifier("levelCheckResult")
            .sensoryFeedback(.success, trigger: isDrawn)
            .onAppear { withAnimation(reduceMotion ? nil : Motion.deal.delay(0.35)) { isDrawn = true } }
    }

    private func start() {
        var generator = SystemRandomNumberGenerator()
        let made = LevelCheck(phrases: store.phrases, language: store.data.meaningLanguage, using: &generator)
        check = made
        index = 0
        answered = false
        correct = [:]
        asked = [:]
        if made.questions.isEmpty { stage = .result([], correct: [:], asked: [:]) }
    }

    private func answer(_ choice: Int?, for question: LevelCheck.Question) {
        guard !answered, let check else { return }
        answered = true
        picked = choice
        asked[question.level, default: 0] += 1
        if choice == question.answer { correct[question.level, default: 0] += 1 }
        // Long enough to see the right answer, short enough that eight questions take about a minute.
        let pause: Duration = reduceMotion ? .milliseconds(600) : .milliseconds(choice == question.answer ? 500 : 900)
        moveOn = Task {
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            answered = false
            picked = nil
            if index + 1 < check.questions.count {
                index += 1
            } else {
                stage = .result(LevelCheck.recommendation(correct: correct, asked: asked), correct: correct, asked: asked)
            }
        }
    }
}
