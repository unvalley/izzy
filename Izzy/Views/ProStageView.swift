import SwiftUI

/// A background and a font tried on together. Home takes them on only once Pro is open.
struct ProLook: Equatable {
    var background: TodayBackground
    var typeface: PhraseTypeface
}

/// The top of the purchase screen: the learner's next Pro cards lying on the landscape they would have on Home.
struct ProStage: View {
    let cards: [Phrase]
    let look: ProLook
    @Bindable var voice: VoicePractice
    @Binding var isHeld: Bool
    /// The bar above the page; the landscape runs up behind it.
    let topInset: CGFloat
    /// The hint has done its work once someone has played with a pile, on this screen or an earlier one.
    @AppStorage("proDeck.played") private var hasPlayed = false
    @Environment(LearningStore.self) private var store
    private var japanese: Bool { store.data.meaningLanguage == .japanese }

    var body: some View {
        VStack(spacing: Spacing.md) {
            PhraseCardDeck(cards: cards, typeface: look.typeface, voice: voice, isHeld: $isHeld) {
                withAnimation(Motion.reducedFade) { hasPlayed = true }
            }.accessibilityIdentifier("purchaseNextUp")
            Text(japanese ? "スワイプで次へ、タップでめくる" : "Swipe for the next one, tap to turn over")
                .font(.caption).foregroundStyle(Palette.secondaryOnPhoto)
                .opacity(hasPlayed ? 0 : 1).accessibilityHidden(true)
        }
        .padding(.top, Spacing.xs).padding(.bottom, Spacing.xs)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) { StageLandscape(background: look.background).padding(.top, -topInset) }
    }
}

/// The landscape at full strength, fading into the page below it. Pulled down, it stretches instead of ending.
struct StageLandscape: View {
    let background: TodayBackground
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Only the picture changes hands. Faded along with it, the paper over its lower edge would let the
                // edge show for a moment.
                Group {
                    if let color = background.color {
                        color
                    } else if let name = background.imageName {
                        Image(name).resizable().scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                            .opacity(scheme == .dark ? 0.7 : 1)
                    }
                }.id(background).transition(.opacity)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(Palette.paper)
            // Enough paper for the bar's button and the caption; the middle stays as photographed.
            .overlay {
                LinearGradient(stops: [.init(color: Palette.paper.opacity(0.55), location: 0),
                                       .init(color: Palette.paper.opacity(0), location: 0.26),
                                       .init(color: Palette.paper.opacity(0), location: 0.55),
                                       .init(color: Palette.paper, location: 0.96)], startPoint: .top, endPoint: .bottom)
            }
        }
        .visualEffect { content, proxy in
            let pulled = max(0, proxy.frame(in: .scrollView).minY)
            return content.scaleEffect(1 + pulled / max(1, proxy.size.height), anchor: .bottom)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Every background and font, to try on the stage above.
struct LookPicker: View {
    @Binding var look: ProLook
    /// What a font is shown on where there is no stage.
    var sample: Phrase?
    @Environment(LearningStore.self) private var store
    @Environment(\.appAccent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var part = Part.background
    private enum Part: Hashable { case background, typeface }
    private var japanese: Bool { store.data.meaningLanguage == .japanese }
    private let tile = CGSize(width: 60, height: 80)

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            let heading = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                                                       : AnyLayout(HStackLayout(spacing: Spacing.md))
            heading {
                VStack(alignment: .leading, spacing: 2) {
                    Text(japanese ? "着せ替えてみる" : "Try a look").font(Typography.section)
                        .accessibilityAddTraits(.isHeader)
                    Group {
                        if part == .background { Text(LocalizedStringKey(look.background.title)) }
                        else { Text(verbatim: look.typeface.title) }
                    }.font(.caption).foregroundStyle(Palette.secondary).contentTransition(.opacity)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Picker(japanese ? "着せ替えるもの" : "What to try", selection: $part) {
                    Text(japanese ? "背景" : "Background").tag(Part.background)
                    Text(japanese ? "フォント" : "Font").tag(Part.typeface)
                }.pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityIdentifier("tryPart")
            }
            // At the larger reading sizes the cards are a list, not a stage, so the look is put on here as on Home.
            if typeSize.isAccessibilitySize, let sample {
                Text(sample.phrase).font(look.typeface.font(size: 44)).foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center).minimumScaleFactor(0.6)
                    .padding(Spacing.lg).frame(maxWidth: .infinity, minHeight: 200)
                    .background {
                        // One picture, veil and all, so its lower edge stays covered while it fades.
                        TodayLandscapeBackground(background: look.background).compositingGroup()
                            .id(look.background).transition(.opacity)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                    .overlay { RoundedRectangle(cornerRadius: Radius.large).strokeBorder(Palette.outline) }
                    .accessibilityHidden(true)
            }
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: Spacing.xs) {
                        if part == .background {
                            ForEach(TodayBackground.allCases, id: \.self) { background in
                                choice(isSelected: look.background == background, name: Text(LocalizedStringKey(background.title)),
                                       identifier: "try-background-\(background.rawValue)") { look.background = background } face: {
                                    LandscapeThumbnail(background: background)
                                }.id(background.rawValue)
                            }
                        } else {
                            ForEach(PhraseTypeface.allCases, id: \.self) { typeface in
                                choice(isSelected: look.typeface == typeface, name: Text(verbatim: typeface.title),
                                       identifier: "try-typeface-\(typeface.rawValue)") { look.typeface = typeface } face: {
                                    Palette.surface.overlay { Text(verbatim: "Aa").font(typeface.font(size: 26)).foregroundStyle(Palette.ink) }
                                }.id(typeface.rawValue)
                            }
                        }
                    }.padding(.horizontal, Spacing.lg).padding(.vertical, 3)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Spacing.lg)
                .onChange(of: part, initial: true) { _, part in
                    proxy.scrollTo(part == .background ? look.background.rawValue : look.typeface.rawValue, anchor: .center)
                }
            }
        }.sensoryFeedback(.selection, trigger: look)
    }

    private func choice(isSelected: Bool, name: Text, identifier: String, select: @escaping () -> Void,
                        @ViewBuilder face: () -> some View) -> some View {
        Button { withAnimation(Motion.look) { select() } } label: {
            face().frame(width: tile.width, height: tile.height)
                .clipShape(RoundedRectangle(cornerRadius: Radius.small))
                .overlay { RoundedRectangle(cornerRadius: Radius.small).strokeBorder(Palette.outline) }
                // The ring stands off the picture, so it reads on a white background and a black one alike.
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.small + 3).strokeBorder(accent.mark, lineWidth: 2)
                        .padding(-3).opacity(isSelected ? 1 : 0)
                }
        }.buttonStyle(PressStyle())
            .accessibilityLabel(name).accessibilityIdentifier(identifier)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// A background at the size of a stamp. The photographs are up to 1600 × 2844; decoding a dozen of those for
/// tiles would take well over 100 MB, so each is reduced once, off the main thread, and kept.
struct LandscapeThumbnail: View {
    let background: TodayBackground
    /// The longest side it is shown at, in pixels.
    var side: CGFloat = 320
    /// The picture on show, held here so the cache may let go of it, and whose it is: the background can change.
    @State private var shown: (background: TodayBackground, image: UIImage)?
    @MainActor private static let kept = NSCache<NSString, UIImage>()
    private var key: NSString { "\(background.rawValue)-\(Int(side))" as NSString }

    var body: some View {
        // The box, not the picture, decides the tile's size.
        Color.clear.overlay {
            if let color = background.color {
                color
            } else if let image = shown?.background == background ? shown?.image : Self.kept.object(forKey: key) {
                // The picture is larger than its box; clipping hides the rest of it but leaves it touchable.
                Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false).accessibilityHidden(true)
            } else {
                Palette.surface
            }
        }
        .clipped().contentShape(Rectangle())
        .task(id: background) {
            if let image = Self.kept.object(forKey: key) { shown = (background, image); return }
            guard let name = background.imageName, let full = UIImage(named: name) else { return }
            let scale = side / max(full.size.width, full.size.height)
            let size = CGSize(width: full.size.width * scale, height: full.size.height * scale)
            guard let small = await full.byPreparingThumbnail(ofSize: size) else { return }
            Self.kept.setObject(small, forKey: key)
            shown = (background, small)
        }
    }
}
