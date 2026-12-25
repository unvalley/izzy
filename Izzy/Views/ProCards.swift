import SwiftUI

/// Something with two sides, turned over around its vertical axis. The faces swap as it passes edge-on, so
/// neither is ever seen mirrored.
struct TurnOver<Front: View, Back: View>: View, Animatable {
    /// 0 shows the front, 180 the back.
    var angle: Double
    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }
    @ViewBuilder var front: Front
    @ViewBuilder var back: Back

    var body: some View {
        let showsBack = angle > 90
        ZStack {
            front.opacity(showsBack ? 0 : 1).allowsHitTesting(!showsBack)
            back.rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(showsBack ? 1 : 0).allowsHitTesting(showsBack)
        }.rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
    }
}

/// The paper a phrase is printed on, wherever a card can be held: the purchase screen and Home's extra card.
struct CardPaper: View {
    var lifted = true
    var body: some View {
        RoundedRectangle(cornerRadius: Radius.large).fill(Palette.card)
            .shadow(color: .black.opacity(lifted ? 0.16 : 0.08), radius: lifted ? 18 : 6, y: lifted ? 10 : 3)
            .overlay { RoundedRectangle(cornerRadius: Radius.large).strokeBorder(Palette.outline) }
    }
}

/// The side of a card that names the phrase.
struct PhraseCardFront: View {
    let phrase: Phrase
    let typeface: PhraseTypeface
    /// "3 / 7" where the card belongs to a pile.
    var counter: String? = nil
    /// 0 while the card lies behind another, where its top line would only be a cut-off scrap of text.
    var heading = 1.0
    @Environment(LearningStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                if let difficulty = phrase.difficulty { Text(verbatim: difficulty.label(for: store.data.difficultyDisplay)) }
                Spacer(minLength: Spacing.sm)
                if let counter { Text(verbatim: counter).monospacedDigit() }
            }.font(.caption).foregroundStyle(Palette.secondary).lineLimit(1).opacity(heading)
            Spacer(minLength: Spacing.xs)
            VStack(spacing: Spacing.xs) {
                Text(phrase.phrase).font(typeface.font(size: 36)).tracking(36 * typeface.displayTracking)
                    .foregroundStyle(Palette.ink).lineLimit(2).minimumScaleFactor(0.6)
                PhrasePronunciation(phrase: phrase).lineLimit(1).minimumScaleFactor(0.7)
            }.multilineTextAlignment(.center)
            Spacer(minLength: Spacing.xs)
        }
    }
}

/// The side that explains it: the meaning, then an example with the phrase picked out.
struct PhraseCardBack: View {
    let phrase: Phrase
    let typeface: PhraseTypeface
    @Environment(LearningStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(phrase.phrase).font(typeface.font(size: 22)).foregroundStyle(Palette.ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(phrase.lead(in: store.data.meaningLanguage) ?? phrase.explanation(in: store.data.meaningLanguage))
                    .font(.subheadline).foregroundStyle(Palette.ink).lineLimit(2).minimumScaleFactor(0.85)
            }
            if let example = phrase.examples.first {
                DashedRule()
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    PhraseExampleText(text: example, phrase: phrase, font: .subheadline)
                        .lineLimit(3).minimumScaleFactor(0.85)
                    if store.data.meaningLanguage == .japanese, let translation = phrase.exampleTranslations?[example] {
                        Text(translation).font(.caption).foregroundStyle(Palette.secondary).lineLimit(2).minimumScaleFactor(0.85)
                    }
                }
            }
            Spacer(minLength: 0)
        }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The line printed across receipts and tickets.
struct DashedRule: View {
    var body: some View {
        Line().stroke(Palette.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .frame(height: 1).accessibilityHidden(true)
    }
    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// A page that holds still while something on it is moved sideways. It keeps that state to itself, so the
/// touch that starts a drag never waits for the page to work out its figures again.
struct SteadyScroll<Content: View>: View {
    @State private var isHeld = false
    @ViewBuilder let content: (Binding<Bool>) -> Content
    var body: some View { ScrollView { content($isHeld) }.scrollDisabled(isHeld) }
}

/// A pile of cards to play with: swipe the front one to the back, turn it over for its meaning, hear it.
/// It goes round, so there is no last card to run into.
struct PhraseCardDeck: View {
    let cards: [Phrase]
    let typeface: PhraseTypeface
    @Bindable var voice: VoicePractice
    /// True while a card is being dragged sideways, so the page underneath holds still.
    @Binding var isHeld: Bool
    /// Called once, the first time someone plays with the pile.
    var onFirstPlay: () -> Void = {}

    @Environment(LearningStore.self) private var store
    @Environment(\.appAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduce(systemReduceMotion) }
    private var japanese: Bool { store.data.meaningLanguage == .japanese }
    /// Grows with the reading size, so a card's text always has the lines it needs.
    @ScaledMetric(relativeTo: .subheadline) private var scale = 1.0
    /// How many cards have gone to the back; the front card is this one, counted round the pile.
    @State private var dealt = 0
    @State private var drag = CGSize.zero
    @State private var direction: Direction?
    /// Falls back to false however the touch ends, also when the page takes it over to scroll.
    @GestureState private var isTouching = false
    @State private var turned = false
    @State private var played = false
    @State private var turns = 0
    private enum Direction { case sideways, upDown }

    static let width: CGFloat = 290
    private var height: CGFloat { 232 * min(max(scale, 1), 1.4) }
    private let reach: CGFloat = 96
    /// The way each card behind lies, front first.
    private let places: [(angle: Double, x: CGFloat, y: CGFloat)] = [(0, 0, 0), (4.5, 10, -20), (-4, -10, -34)]

    var body: some View {
        let shown = min(places.count, cards.count)
        // How far the front card has been pulled: the one behind comes up to meet it.
        let pull = min(abs(drag.width) / reach, 1)
        ZStack {
            // Counted by deals, not by phrase: a card that returns to the back is a new arrival there.
            ForEach((0..<shown).reversed().map { dealt + $0 }, id: \.self) { position in
                let depth = position - dealt
                let from = places[depth], to = places[max(depth - 1, 0)]
                let ease = depth == 0 || reduceMotion ? 0 : pull * 0.6
                card(cards[position % cards.count], isFront: depth == 0, counter: "\(position % cards.count + 1) / \(cards.count)",
                     heading: depth == 0 ? 1 : depth == 1 ? pull : 0)
                    .rotationEffect(.degrees(from.angle + (to.angle - from.angle) * ease))
                    .offset(x: from.x + (to.x - from.x) * ease, y: from.y + (to.y - from.y) * ease)
                    .rotationEffect(.degrees(depth == 0 ? Double(drag.width) / 22 : 0), anchor: .bottom)
                    .offset(depth == 0 ? CGSize(width: drag.width, height: drag.height * 0.25) : .zero)
                    // By position, so the card on its way out stays above the one coming up.
                    .zIndex(Double(-position))
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .scale(scale: 0.94).combined(with: .opacity),
                        removal: .modifier(active: DealtAway(progress: 1, side: drag.width > 0 ? 1 : -1),
                                           identity: DealtAway(progress: 0, side: drag.width > 0 ? 1 : -1))))
            }
        }
        .frame(width: Self.width, height: height + 34, alignment: .bottom)
        .contentShape(Rectangle())
        .simultaneousGesture(swipe)
        .onChange(of: isTouching) { _, touching in if !touching { letGo() } }
        .sensoryFeedback(.selection, trigger: dealt)
        .sensoryFeedback(.impact(weight: .light), trigger: turns)
        .task { await showItMoves() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(cards[dealt % cards.count]))
        .accessibilityValue(Text(verbatim: "\(dealt % cards.count + 1) / \(cards.count)"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { deal() }
        .accessibilityAction(named: Text(japanese ? "次のカード" : "Next card")) { deal() }
        .accessibilityAction(named: Text(japanese ? "発音を聞く" : "Hear phrase")) { speak(cards[dealt % cards.count]) }
    }

    private func card(_ phrase: Phrase, isFront: Bool, counter: String, heading: Double) -> some View {
        TurnOver(angle: isFront && turned ? 180 : 0) {
            face(phrase, isFront: isFront) { PhraseCardFront(phrase: phrase, typeface: typeface, counter: counter, heading: heading) }
        } back: {
            face(phrase, isFront: isFront) { PhraseCardBack(phrase: phrase, typeface: typeface) }
        }
        .contentShape(RoundedRectangle(cornerRadius: Radius.large))
        .onTapGesture { if isFront { turn() } }
        .allowsHitTesting(isFront)
    }

    private func face(_ phrase: Phrase, isFront: Bool, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) {
            content().frame(maxHeight: .infinity)
            HStack {
                Button { speak(phrase) } label: {
                    Image(systemName: "speaker.wave.2").font(.body)
                        .foregroundStyle(voice.isSpeaking(phrase.phrase) ? accent.mark : Palette.ink)
                        .frame(width: 44, height: 44)
                }.buttonStyle(PressStyle()).offset(x: -Spacing.sm)
                Spacer()
                Image(systemName: "arrow.triangle.2.circlepath").font(.subheadline)
                    .foregroundStyle(Palette.secondary)
            }.padding(.bottom, -Spacing.sm)
        }
        .padding(20)
        .frame(width: Self.width, height: height)
        .background { CardPaper(lifted: isFront) }
    }

    /// Sideways moves the card; up and down stays with the page. Which one it is gets decided once per touch.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                if direction == nil {
                    direction = abs(value.translation.width) > abs(value.translation.height) ? .sideways : .upDown
                    if direction == .sideways { isHeld = true }
                }
                guard direction == .sideways else { return }
                drag = value.translation
            }
            .onEnded { value in
                guard direction == .sideways,
                      abs(value.translation.width) > reach || abs(value.predictedEndTranslation.width) > reach * 2.4 else { return }
                deal()
            }
    }

    /// The end of every touch. A card that was not dealt slides back to the pile.
    private func letGo() {
        direction = nil
        isHeld = false
        guard drag != .zero else { return }
        withAnimation(reduceMotion ? Motion.reducedFade : Motion.deal) { drag = .zero }
    }

    private func deal() {
        playedOnce()
        voice.stopPlayback()
        withAnimation(reduceMotion ? Motion.reducedFade : Motion.deal) {
            dealt += 1
            drag = .zero
            turned = false
        }
    }

    private func turn() {
        playedOnce()
        turns += 1
        withAnimation(reduceMotion ? nil : Motion.turn) { turned.toggle() }
    }

    private func speak(_ phrase: Phrase) {
        playedOnce()
        if voice.isSpeaking(phrase.phrase) { voice.stopPlayback() }
        else { voice.speak(phrase.phrase, voiceIdentifier: store.data.speechVoiceID) }
    }

    private func playedOnce() {
        guard !played else { return }
        played = true
        onFirstPlay()
    }

    /// Once, a moment after the pile lands, the front card leans aside and back: it can be moved.
    private func showItMoves() async {
        guard !reduceMotion, cards.count > 1 else { return }
        try? await Task.sleep(for: .seconds(1.1))
        guard !played, direction == nil, !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.32)) { drag = CGSize(width: -34, height: 0) }
        try? await Task.sleep(for: .seconds(0.36))
        // Back again whatever was tapped meanwhile; only a finger that is moving the card keeps it.
        guard direction == nil else { return }
        withAnimation(.spring(duration: 0.6, bounce: 0.35)) { drag = .zero }
    }

    /// Everything on both sides, since a listener has no need to turn the card over.
    private func spoken(_ phrase: Phrase) -> Text {
        // The meaning and the example end like the sentences they are.
        let sentences = [phrase.explanation(in: store.data.meaningLanguage), phrase.examples.first ?? ""]
        return Text(verbatim: "\(phrase.phrase). " + sentences.filter { !$0.isEmpty }.joined(separator: " "))
    }
}

/// The front card on its way to the back of the pile: off to the side it was pulled, turning as it goes.
private struct DealtAway: ViewModifier {
    let progress: Double
    let side: Double
    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(14 * side * progress))
            .offset(x: 380 * side * progress, y: 30 * progress)
            .opacity(1 - progress * 0.6)
    }
}

/// The one more card a finished day ends with on the free plan. It lies face down, a landscape on its back;
/// turned over, it is a Pro expression with its meaning, an example and its sound.
struct ExtraCard: View {
    let phrase: Phrase
    /// The landscape printed on the back.
    let picture: TodayBackground
    let typeface: PhraseTypeface
    @Bindable var voice: VoicePractice
    let turned: Bool
    let turn: () -> Void

    @Environment(LearningStore.self) private var store
    @Environment(\.appAccent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduce(systemReduceMotion) }
    @ScaledMetric(relativeTo: .subheadline) private var scale = 1.0
    private var height: CGFloat { 212 * min(max(scale, 1), 1.5) }

    var body: some View {
        if typeSize.isAccessibilitySize, turned {
            // Print has one size; at the larger reading sizes the turned card is as tall as its text.
            face.background { CardPaper() }
        } else {
            TurnOver(angle: turned ? 180 : 0) {
                Button(action: turn) { back }
                    .buttonStyle(PressStyle()).accessibilityIdentifier("extraCard")
            } back: {
                face.frame(height: height).background { CardPaper() }
                    .accessibilityHidden(!turned)
            }
            .frame(height: height)
            .sensoryFeedback(.impact(weight: .light), trigger: turned)
        }
    }

    private var back: some View {
        LandscapeThumbnail(background: picture, side: 1_800) // a portrait photograph across a wide card
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .black.opacity(0.5), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: Spacing.sm) {
                    Text("One more card?").font(Typography.phraseRow).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.triangle.2.circlepath").font(.body.weight(.medium)).accessibilityHidden(true)
                }.foregroundStyle(.white).padding(20)
            }
            // A white border, like the edge of a printed photograph.
            .clipShape(RoundedRectangle(cornerRadius: Radius.large - 7))
            .padding(7)
            .frame(height: height)
            .background { CardPaper() }
    }

    private var face: some View {
        PhraseCardBack(phrase: phrase, typeface: typeface)
            .overlay(alignment: .topTrailing) {
                Button {
                    if voice.isSpeaking(phrase.phrase) { voice.stopPlayback() }
                    else { voice.speak(phrase.phrase, voiceIdentifier: store.data.speechVoiceID) }
                } label: {
                    Image(systemName: "speaker.wave.2").font(.body)
                        .foregroundStyle(voice.isSpeaking(phrase.phrase) ? accent.mark : Palette.ink)
                        .frame(width: 44, height: 44)
                }.buttonStyle(PressStyle()).offset(x: Spacing.sm, y: -Spacing.sm)
                    .accessibilityLabel("Hear phrase").accessibilityIdentifier("extraCardListen")
            }
            .padding(20)
    }
}

extension TodayBackground {
    /// The landscape on the back of the extra card: one that Pro opens, another each day.
    static func extraCardBack(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> TodayBackground {
        let scenes = allCases.filter { !$0.isFree && $0.imageName != nil }
        return scenes[calendar.turn(on: date, of: scenes.count)]
    }
}

/// A few cards lying loose, with something printed on the one in front.
struct CardPile<Print: View>: View {
    @ViewBuilder var print: Print
    @ScaledMetric(relativeTo: .title2) private var scale = 1.0
    var body: some View {
        let size = CGSize(width: 200 * min(scale, 1.4), height: 116 * min(scale, 1.8))
        ZStack {
            CardPaper(lifted: false).rotationEffect(.degrees(-6)).offset(x: -10, y: -8).accessibilityHidden(true)
            CardPaper(lifted: false).rotationEffect(.degrees(5)).offset(x: 10, y: -4).accessibilityHidden(true)
            print.foregroundStyle(Palette.ink).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                .padding(Spacing.md).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { CardPaper() }
        }.frame(width: size.width, height: size.height).padding(.top, Spacing.sm)
    }
}
