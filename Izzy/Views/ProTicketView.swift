import SwiftUI

/// Izzy Pro as something to keep. The landscape and font are the ones Home wears, so the picture is the
/// learner's own choice; the stub is what the App Store recorded. The same ticket is printed when Pro is
/// bought or the trial starts, and opens from Settings for as long as Pro does.
struct ProTicketFace: View {
    let ticket: ProTicket
    let background: TodayBackground
    let typeface: PhraseTypeface
    let facts: CatalogFacts
    var now = Date.now
    /// 0 before the stamp has come down, 1 once it has.
    var stamped = true
    @Environment(\.appAccent) private var accent
    @Environment(LearningStore.self) private var store
    private var japanese: Bool { store.data.meaningLanguage == .japanese }

    /// Drawn at one size and scaled to fit where it is shown, like any printed thing.
    static let size = CGSize(width: 300, height: 440)
    static let tear: CGFloat = 256

    var body: some View {
        VStack(spacing: 0) {
            TicketPicture(words: ticket.words.phrase, background: background, typeface: typeface)
                .frame(height: Self.tear)
            stub.frame(maxHeight: .infinity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Palette.card)
        .clipShape(TicketShape(tear: Self.tear))
        .overlay { TicketShape(tear: Self.tear).stroke(Palette.outline) }
        .background { TicketShape(tear: Self.tear).fill(Palette.card).shadow(color: .black.opacity(0.18), radius: 22, y: 12) }
    }

    private var stub: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "Izzy Pro").font(.system(size: 28, design: .serif)).foregroundStyle(Palette.ink)
                Spacer(minLength: Spacing.xs)
                if case .trial = ticket {
                    Text(japanese ? "無料体験" : "Free trial").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.secondary)
                }
            }
            Spacer(minLength: 0)
            switch ticket {
            case .owned(let since, let paid):
                HStack(alignment: .top) {
                    field(japanese ? "表現" : "Expressions", "\(CatalogFacts.openEnded(facts.expressions).formatted())+")
                    field(japanese ? "背景" : "Backgrounds", facts.backgrounds.formatted())
                    field(japanese ? "フォント" : "Fonts", facts.fonts.formatted())
                }
                if since != nil || paid != nil {
                    HStack(alignment: .top) {
                        if let since { field(japanese ? "購入日" : "Since", since.formatted(date: .abbreviated, time: .omitted)) }
                        if let paid { field(japanese ? "お支払い額" : "Paid", paid) }
                    }
                }
            case .trial(let starts, let ends):
                TrialDayMarks(begun: ProTicket.daysBegun(starts: starts, ends: ends, now: now), size: 24)
                HStack(alignment: .top) {
                    field(japanese ? "開始" : "From", starts.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                    field(japanese ? "終了" : "Until", ends.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, Spacing.md).padding(.bottom, 18)
        .overlay(alignment: .top) { DashedRule().padding(.horizontal, Spacing.md) }
        .overlay(alignment: .topTrailing) {
            if case .owned = ticket {
                PaidStamp().rotationEffect(.degrees(-9))
                    .scaleEffect(stamped ? 1 : 1.5).opacity(stamped ? 1 : 0)
                    .padding(.trailing, 14).padding(.top, 10)
            }
        }
    }

    private func field(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).font(.system(size: 11)).foregroundStyle(Palette.secondary)
            Text(value).font(.system(size: 15, weight: .medium)).monospacedDigit().foregroundStyle(Palette.ink)
        }.lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension ProTicket {
    /// What is printed over the landscape: an expression that says what the ticket is, and its meaning.
    var words: (phrase: String, english: String, japanese: String) {
        switch self {
        case .owned: ("all yours", "for you to keep", "全部、あなたのもの")
        case .trial: ("on the house", "free of charge", "お店のおごりで")
        }
    }
}

/// The landscape Home wears, whole and unveiled, with the ticket's words in the learner's font.
private struct TicketPicture: View {
    let words: String
    let background: TodayBackground
    let typeface: PhraseTypeface

    var body: some View {
        // The picture's own size is ignored: an overlay on a clear box cannot push the ticket wider.
        Color.clear.overlay {
            if let color = background.color { color } else if let name = background.imageName {
                Image(name).resizable().scaledToFill()
            }
        }
        .overlay {
            // White words need the photograph darker under them, whichever photograph it is.
            if background.imageName != nil {
                LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.5), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .overlay(alignment: .bottomLeading) {
            Text(verbatim: words).font(typeface.font(size: 38)).tracking(38 * typeface.displayTracking)
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(background.imageName == nil ? Palette.ink : .white)
                .padding(.horizontal, 20).padding(.bottom, 18)
        }
        .clipped()
    }
}

/// A card with a half-circle bitten out of each side where the stub would tear off.
struct TicketShape: Shape {
    /// How far down the perforation runs.
    let tear: CGFloat
    var radius: CGFloat = Radius.large
    var notch: CGFloat = 9
    func path(in rect: CGRect) -> Path {
        let card = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        let notches = Path { path in
            for x in [rect.minX, rect.maxX] {
                path.addEllipse(in: CGRect(x: x - notch, y: rect.minY + tear - notch, width: notch * 2, height: notch * 2))
            }
        }
        return card.subtracting(notches)
    }
}

/// The rubber stamp. Its ink is the learner's accent, worn thin in places the way stamps print.
private struct PaidStamp: View {
    @Environment(\.appAccent) private var accent
    var body: some View {
        Text(verbatim: "PAID IN FULL")
            .font(.system(size: 14, weight: .heavy, design: .serif)).tracking(1.1)
            .foregroundStyle(accent.color)
            .padding(.horizontal, 9).padding(.vertical, 6)
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(accent.color, lineWidth: 2) }
            .padding(3)
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(accent.color, lineWidth: 0.8) }
            .mask { Self.wear }
            .fixedSize()
            .accessibilityHidden(true)
    }

    /// Solid, less a scatter of specks. The positions come from a fixed sequence, so the stamp never changes.
    private static var wear: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            context.blendMode = .destinationOut
            var seed: UInt64 = 0x1ED
            func next() -> CGFloat {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
            }
            for _ in 0..<110 {
                let point = CGPoint(x: next() * size.width, y: next() * size.height)
                let side = 0.5 + next() * 1.3
                context.fill(Path(ellipseIn: CGRect(x: point.x, y: point.y, width: side * 1.4, height: side)), with: .color(.black.opacity(0.75)))
            }
        }
    }
}

/// The trial's days, one mark each: filled from the moment a day begins.
struct TrialDayMarks: View {
    let begun: Int
    var size: CGFloat = 10
    @Environment(\.appAccent) private var accent
    var body: some View {
        HStack(spacing: size * 0.45) {
            ForEach(1...AccessPolicy.trialDays, id: \.self) { day in
                Circle().fill(day <= begun ? accent.fill : .clear)
                    .overlay { Circle().strokeBorder(day <= begun ? accent.fill : Palette.secondary.opacity(0.5), lineWidth: 1.2) }
                    .frame(width: size, height: size)
            }
        }.accessibilityHidden(true)
    }
}

/// The back of the ticket: what has been learned with it so far.
struct ProTicketBack: View {
    private static let lines = 4
    /// Pro expressions met so far, newest first.
    let learned: [Phrase]
    let typeface: PhraseTypeface
    @Environment(LearningStore.self) private var store
    private var japanese: Bool { store.data.meaningLanguage == .japanese }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Image("LaunchMark").resizable().scaledToFit().frame(width: 64, height: 64)
                    .offset(x: -Spacing.xs)
                Spacer(minLength: 0)
                if learned.isEmpty {
                    Text(japanese ? "最初の表現は、ホームで待っています。" : "Your first one is waiting on Home.")
                        .font(.system(size: 22, design: .serif)).foregroundStyle(Palette.ink)
                } else {
                    Text(verbatim: learned.count.formatted()).font(.system(size: 72, design: .serif)).monospacedDigit()
                        .foregroundStyle(Palette.ink).lineLimit(1).minimumScaleFactor(0.5)
                    Text(japanese ? "Izzy Proで学んだ表現" : learned.count == 1 ? "expression learned with Izzy Pro" : "expressions learned with Izzy Pro")
                        .font(.system(size: 14)).foregroundStyle(Palette.secondary)
                }
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: ProTicketFace.tear)
            // Ruled like a library card: the newest four, and lines still to be filled in.
            VStack(spacing: 0) {
                ForEach(0..<Self.lines, id: \.self) { line in
                    Text(verbatim: line < learned.count ? learned[line].phrase : " ")
                        .font(typeface.font(size: 19)).foregroundStyle(Palette.ink)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(.bottom, 6)
                        .overlay(alignment: .bottom) { Rectangle().fill(Palette.outline).frame(height: 1) }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
            .overlay(alignment: .top) { DashedRule().padding(.horizontal, Spacing.md) }
        }
        .frame(width: ProTicketFace.size.width, height: ProTicketFace.size.height)
        .background(Palette.card)
        .clipShape(TicketShape(tear: ProTicketFace.tear))
        .overlay { TicketShape(tear: ProTicketFace.tear).stroke(Palette.outline) }
        .background { TicketShape(tear: ProTicketFace.tear).fill(Palette.card).shadow(color: .black.opacity(0.18), radius: 22, y: 12) }
    }
}

/// The ticket with what is printed on it, worked out here so that holding it costs nothing but motion.
struct ProTicketView: View {
    let ticket: ProTicket
    let look: ProLook
    var stamped = true
    /// True while the ticket is being tilted, so the page underneath holds still.
    @Binding var isHeld: Bool
    @Environment(LearningStore.self) private var store

    var body: some View {
        let memory = store.data.memoryReviews ?? [:]
        let learned = store.phrases.filter { memory[$0.id] != nil && !AccessPolicy.allows($0, purchased: false) }
            .sorted { memory[$0.id]!.introduced > memory[$1.id]!.introduced }
        HeldTicket(ticket: ticket, look: look, stamped: stamped, facts: CatalogFacts(phrases: store.phrases), learned: learned, isHeld: $isHeld)
    }
}

/// The ticket in someone's hands: it follows a finger a little, and turns over when tapped.
private struct HeldTicket: View {
    let ticket: ProTicket
    let look: ProLook
    let stamped: Bool
    let facts: CatalogFacts
    /// Pro expressions met so far, newest first.
    let learned: [Phrase]
    @Binding var isHeld: Bool
    @Environment(LearningStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduce(systemReduceMotion) }
    @State private var turned = false
    @State private var turns = 0
    @State private var tilt = CGSize.zero
    /// Whether this touch tilts the ticket (it began sideways) or belongs to the page.
    @State private var tilts: Bool?
    @GestureState private var isTouching = false
    private var japanese: Bool { store.data.meaningLanguage == .japanese }

    var body: some View {
        TurnOver(angle: turned ? 180 : 0) {
            ProTicketFace(ticket: ticket, background: look.background, typeface: look.typeface, facts: facts, stamped: stamped)
                .overlay { sheen }
        } back: {
            ProTicketBack(learned: learned, typeface: look.typeface)
        }
        .rotation3DEffect(.degrees(tilt.width / 9), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .rotation3DEffect(.degrees(-tilt.height / 9), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        .contentShape(TicketShape(tear: ProTicketFace.tear))
        .onTapGesture { turn() }
        .simultaneousGesture(reduceMotion ? nil : tilting)
        .onChange(of: isTouching) { _, touching in
            guard !touching else { return }
            tilts = nil
            isHeld = false
            withAnimation(.spring(duration: 0.55, bounce: 0.35)) { tilt = .zero }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: turns)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("proTicket")
        .accessibilityLabel(Text(verbatim: turned ? spokenBack : ticket.spoken(japanese: japanese)))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(japanese ? "裏返します" : "Turns the ticket over")
        .accessibilityAction { turn() }
    }

    /// Light across the paper, only while it is tilted into it.
    private var sheen: some View {
        LinearGradient(colors: [.white.opacity(0), .white.opacity(0.24), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
            .frame(width: 130, height: ProTicketFace.size.height * 1.4)
            .rotationEffect(.degrees(18))
            .offset(x: tilt.width * 2.4)
            .opacity(min(1, abs(tilt.width) / 40))
            .frame(width: ProTicketFace.size.width, height: ProTicketFace.size.height)
            .clipShape(TicketShape(tear: ProTicketFace.tear))
            .blendMode(.plusLighter).allowsHitTesting(false)
    }

    private var tilting: some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                if tilts == nil {
                    tilts = abs(value.translation.width) > abs(value.translation.height)
                    isHeld = tilts == true
                }
                guard tilts == true else { return }
                func eased(_ distance: CGFloat) -> CGFloat { 130 * tanh(distance / 160) }
                withAnimation(.interactiveSpring(duration: 0.18)) {
                    tilt = CGSize(width: eased(value.translation.width), height: eased(value.translation.height))
                }
            }
    }

    private func turn() {
        turns += 1
        withAnimation(reduceMotion ? nil : Motion.turn) { turned.toggle() }
    }

    private var spokenBack: String {
        guard !learned.isEmpty else { return japanese ? "最初の表現は、ホームで待っています。" : "Your first one is waiting on Home." }
        let names = learned.prefix(4).map(\.phrase).joined(separator: ", ")
        return japanese ? "Izzy Proで学んだ表現、\(learned.count)。\(names)" : "Expressions learned with Izzy Pro: \(learned.count). \(names)"
    }
}

extension ProTicket {
    /// What is printed on it for this learner alone, one fact at a time.
    func facts(japanese: Bool) -> [String] {
        switch self {
        case .owned(let since, let paid):
            return [since.map { (japanese ? "購入日 " : "Since ") + $0.formatted(date: .long, time: .omitted) },
                    paid.map { (japanese ? "お支払い額 " : "Paid ") + $0 }].compactMap { $0 }
        case .trial(_, let ends):
            let until = ends.formatted(date: .long, time: .shortened)
            return [japanese ? "\(until)まで" : "Until \(until)"]
        }
    }

    func spoken(japanese: Bool) -> String {
        let name = switch self {
        case .owned: [japanese ? "Izzy Proのチケット" : "Izzy Pro ticket", "Paid in full"]
        case .trial: [japanese ? "Izzy Proの無料体験パス" : "Izzy Pro trial pass"]
        }
        return (name + facts(japanese: japanese)).joined(separator: japanese ? "。" : ". ")
    }
}

/// The page a ticket is on: at the moment Pro arrives, where it is printed and stamped, and afterwards, whenever
/// its owner opens it from Settings.
struct ProTicketPage<Footer: View>: View {
    let ticket: ProTicket
    let look: ProLook
    /// Feeds the ticket out of the slot instead of simply showing it.
    var prints = false
    /// Pro came back with a restore: the words under the ticket say that first.
    var restored = false
    /// The Pro expression that led here, when there was one.
    var phrase: Phrase? = nil
    var start: () -> Void
    @ViewBuilder var footer: Footer

    @Environment(LearningStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduce(systemReduceMotion) }
    @State private var step = 0
    @State private var stamped = false
    @State private var settled = false
    @State private var started = false
    @State private var isHeld = false
    @AccessibilityFocusState private var readsResult: Bool
    private static var steps: Int { 6 }
    private var japanese: Bool { store.data.meaningLanguage == .japanese }
    private var isPass: Bool { if case .trial = ticket { true } else { false } }

    var body: some View {
        GeometryReader { geometry in
            // As large as fits with the words under it and, once it is kept, the buttons under those.
            let scale = min(1.12, max(0.74, (geometry.size.height - (prints ? 215 : 280)) / ProTicketFace.size.height))
            ScrollView {
                VStack(spacing: Spacing.lg) {
                    Spacer(minLength: Spacing.xs)
                    printer(scale: scale)
                    words.opacity(settled ? 1 : 0).offset(y: settled || reduceMotion ? 0 : 8)
                    Spacer(minLength: 0)
                    footer
                }
                .padding(.horizontal, Spacing.lg).padding(.bottom, Spacing.md)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize).scrollDisabled(isHeld)
        }
        .interactiveDismissDisabled(isHeld)
        .background { TodayLandscapeBackground(background: look.background) }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if prints {
                PrimaryButton(title: startTitle, action: start)
                    .accessibilityIdentifier("startLearning")
                    .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.sm)
                    .frame(maxWidth: 480).frame(maxWidth: .infinity)
                    .opacity(settled ? 1 : 0).disabled(!settled)
            }
        }
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: step) { _, _ in prints && !reduceMotion }
        .sensoryFeedback(.impact(flexibility: .rigid), trigger: stamped) { _, now in prints && now }
        // Apple's own confirmation covers the app for a moment; the ticket waits until it can be seen.
        .task(id: scenePhase) { if scenePhase == .active { await arrive() } }
    }

    /// What the ticket's words mean, set like an entry in the collection, then what it opened.
    private var words: some View {
        VStack(spacing: Spacing.xs) {
            (typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 0))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))) {
                Text(verbatim: ticket.words.phrase).font(look.typeface.font(.title3)).foregroundStyle(Palette.ink)
                Text(verbatim: japanese ? ticket.words.japanese : ticket.words.english)
                    .font(.subheadline).foregroundStyle(Palette.secondary)
            }.accessibilityElement(children: .combine)
            Text(opened).font(.subheadline).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(isPass ? "trialStarted" : "purchaseUnlocked")
                .accessibilityFocused($readsResult)
            if typeSize.isAccessibilitySize {
                // The ticket is print, at one size; at the larger reading sizes the same facts follow as text.
                Text(verbatim: ticket.facts(japanese: japanese).joined(separator: "\n"))
                    .font(.subheadline).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.multilineTextAlignment(.center)
    }

    private var startTitle: String {
        if let phrase { return japanese ? "「\(phrase.phrase)」を学ぶ" : "Learn “\(phrase.phrase)”" }
        return japanese ? "学習をはじめる" : "Start learning"
    }

    private var opened: String {
        if isPass {
            return japanese ? "すべての表現・背景・フォントを、\n\(AccessPolicy.trialDays)日間使えます。"
                : "Every expression, background and font is open for \(AccessPolicy.trialDays) days."
        }
        if restored {
            return japanese ? "購入を復元しました。\nすべての表現・背景・フォントを使えます。"
                : "Your purchase has been restored. Every expression, background and font is open."
        }
        return japanese ? "すべての表現・背景・フォントを、\nこれからずっと使えます。" : "Every expression, background and font is yours from now on."
    }

    private func printer(scale: CGFloat) -> some View {
        let size = CGSize(width: ProTicketFace.size.width * scale, height: ProTicketFace.size.height * scale)
        let fed = prints && !reduceMotion ? CGFloat(step) / CGFloat(Self.steps) : 1
        return ProTicketView(ticket: ticket, look: look, stamped: stamped || !prints, isHeld: $isHeld)
            .scaleEffect(scale).frame(width: size.width, height: size.height)
            // Stamped down onto, it gives a little.
            .scaleEffect(prints && !reduceMotion && stamped && !settled ? 0.985 : 1)
            .offset(y: size.height * (1 - fed))
            // Paper still inside the slot is out of sight; the mask is wide enough for the shadow beside it.
            .mask(alignment: .bottom) {
                Rectangle().padding(.horizontal, -60).padding(.top, -60).padding(.bottom, settled || !prints ? -60 : 0)
            }
            .overlay(alignment: .bottom) {
                if prints, !reduceMotion {
                    Capsule().fill(Palette.ink).frame(width: size.width + 28, height: 6)
                        .offset(y: 3).opacity(settled ? 0 : 1).accessibilityHidden(true)
                }
            }
            .opacity(prints && reduceMotion && !settled ? 0 : 1)
            .allowsHitTesting(!prints || settled)
    }

    private func arrive() async {
        guard !started else { return }
        started = true
        guard prints else { settled = true; return }
        if reduceMotion {
            withAnimation(Motion.reducedFade) { stamped = true; settled = true }
        } else {
            try? await Task.sleep(for: .seconds(0.45))
            for next in 1...Self.steps {
                withAnimation(.easeOut(duration: 0.16)) { step = next }
                try? await Task.sleep(for: .seconds(0.19))
            }
            if !isPass {
                try? await Task.sleep(for: .seconds(0.28))
                withAnimation(.easeIn(duration: 0.22)) { stamped = true }
                try? await Task.sleep(for: .seconds(0.24))
            }
            withAnimation(Motion.entrance) { settled = true; stamped = true }
        }
        readsResult = true
    }
}

/// The ticket the size of a stamp, for the row in Settings that opens it.
struct MiniTicket: View {
    let background: TodayBackground
    private let size = CGSize(width: 38, height: 54)
    private let tear: CGFloat = 33

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LandscapeThumbnail(background: background).frame(height: tear)
            VStack(alignment: .leading, spacing: 3) {
                Capsule().fill(Palette.ink).frame(width: 14, height: 2.5)
                Capsule().fill(Palette.secondary.opacity(0.5)).frame(width: 22, height: 2)
            }.padding(.leading, 6).padding(.top, 6)
            Spacer(minLength: 0)
        }
        .frame(width: size.width, height: size.height)
        .background(Palette.card)
        .clipShape(TicketShape(tear: tear, radius: 6, notch: 2.5))
        .overlay { TicketShape(tear: tear, radius: 6, notch: 2.5).stroke(Palette.outline) }
        .rotationEffect(.degrees(-4))
        .accessibilityHidden(true)
    }
}
