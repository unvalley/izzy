import SwiftUI

/// Opens Izzy Pro over the tab or sheet that applies `presentsPro()`.
@MainActor @Observable final class ProPresenter {
    struct Request: Identifiable {
        let id = UUID()
        /// The screen it was opened from, and the Pro expression that was tapped, when there was one.
        let from: String, phrase: Phrase?
        /// What was asked for and had to wait for Pro. Done as Pro arrives.
        let onArrival: () -> Void
    }
    fileprivate var request: Request?
    func open(from: String, phrase: Phrase? = nil, onArrival: @escaping () -> Void = {}) {
        request = Request(from: from, phrase: phrase, onArrival: onArrival)
    }
}

/// A sheet closes with the view that presents it, and Pro arriving removes the lock, the limit or even the card that
/// was tapped. So none of those presents the purchase screen itself: its ticket would be gone as it printed.
private struct PresentsPro: ViewModifier {
    @State private var pro = ProPresenter()
    func body(content: Content) -> some View {
        @Bindable var pro = pro
        content.environment(pro)
            .sheet(item: $pro.request) { PurchaseView(from: $0.from, phrase: $0.phrase, onArrival: $0.onArrival) }
            .closesForReviewRequest($pro.request)
    }
}

extension View {
    /// For the introduction, a tab or a sheet that leads to Izzy Pro.
    func presentsPro() -> some View { modifier(PresentsPro()) }
}

struct ProLockView: View {
    /// Where this card sits, so the funnel can show which one people act on.
    var place = "list"
    /// The Pro expression behind this lock, when there is one; the purchase screen leads with it.
    var phrase: Phrase? = nil
    @Environment(PurchaseStore.self) private var purchases
    @Environment(LearningStore.self) private var store
    @Environment(ProPresenter.self) private var pro
    var body: some View {
        VStack(spacing: Spacing.lg) {
            CardPile {
                if let phrase {
                    Text(phrase.phrase).phraseFont(.title2)
                } else {
                    VStack(spacing: 2) {
                        Text(verbatim: "\(CatalogFacts.openEnded(store.phrases.count).formatted())+").font(Typography.family).monospacedDigit()
                        Text("expressions").font(.caption).foregroundStyle(Palette.secondary)
                    }
                }
            }
            // One line does the explaining and the inviting.
            SecondaryButton(title: purchases.canStartTrial ? String(localized: "Try every phrase free for \(AccessPolicy.trialDays) days")
                                                           : String(localized: "Unlock every phrase with Pro"),
                            identifier: "unlockPro") { pro.open(from: place, phrase: phrase) }
        }.multilineTextAlignment(.center).padding(Spacing.lg)
            .frame(maxWidth: 400).frame(maxWidth: .infinity)
            .onAppear { Analytics.shared.record(.proLockShown, ["place": place]) }
    }
}

/// iPad presents a sheet as a form, which is shorter than this screen and left the price button
/// below the fold. A page-sized sheet shows the whole screen at once; iPhone is unaffected, and on
/// iOS 17 the sheet keeps the size it had.
private struct PageSizedSheet: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18, *) { content.presentationSizing(.page) } else { content }
    }
}

struct PurchaseView: View {
    /// The screen this was opened from: the step before it in the funnel.
    var from = "unknown"
    /// The Pro expression that was tapped, when there was one: the screen leads with it.
    var phrase: Phrase? = nil
    /// Opens that expression's page, from a list that only names it.
    var openPhrase: ((Phrase) -> Void)? = nil
    var onArrival: () -> Void = {}

    @Environment(\.appAccent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(PurchaseStore.self) private var purchases
    @Environment(LearningStore.self) private var store
    @Environment(ReferralCenter.self) private var referrals
    @Environment(ReviewReminderCenter.self) private var reminders
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { MotionPreference.reduce(systemReduceMotion) }
    private static let looks = "looks"
    @State private var redeemSheet = false
    @State private var voice = VoicePractice()
    /// The look tried on here. Until something is tried it is the one the learner chose for Home, a Pro choice
    /// kept from an earlier trial included.
    @State private var tried: ProLook?
    /// Pro or the trial arrived while this screen was open, so its ticket is printed rather than shown.
    @State private var arrived = false
    /// It came back with a restore rather than a purchase, which its ticket then says.
    @State private var restored = false
    /// The App Store was asked for something while this screen was open. The request itself ends in the same moment
    /// as its answer takes effect, too soon to be looked up then.
    @State private var asked = false
    private var japanese: Bool { store.data.meaningLanguage == .japanese }
    private var look: ProLook { tried ?? ProLook(background: store.data.backgroundChoice, typeface: store.data.typefaceChoice) }
    /// The friend price is open to this learner: an invitation code, or friends who bought Pro.
    private var friendPriceOpen: Bool { referrals.isEnabled && referrals.status?.canBuyAtFriendPrice == true }
    private var friendPriceTitle: String {
        let price = referrals.friendPriceText
        return japanese ? "友達価格\(price.map { "（\($0)）" } ?? "")で購入" : "Buy at the friend price\(price.map { " (\($0))" } ?? "")"
    }
    private var facts: CatalogFacts { CatalogFacts(phrases: store.phrases) }
    /// The learner's own free-plan progress and the Pro expressions Home would bring them next.
    private var offer: ProOffer {
        ProOffer(phrases: store.phrases, memory: store.data.memoryReviews ?? [:], kind: store.data.homeKindFilter,
                 levels: store.data.homeLevelFilter, focus: store.data.focus)
    }
    /// What Pro access rests on, to tell an arrival from the first check after launch.
    private struct Access: Equatable { var checking: Bool, purchased: Bool, trialing: Bool }
    private var access: Access { Access(checking: purchases.isChecking, purchased: purchases.isPurchased, trialing: purchases.isTrialing) }

    var body: some View {
        // A purchase always shows its ticket; the trial's pass appears as it starts, and buying stays open after that.
        let ticket = purchases.isPurchased || arrived ? purchases.ticket : nil
        return NavigationStack {
            Group {
                if let ticket { ticketPage(ticket).transition(.opacity) } else { shop.transition(.opacity) }
            }
            .animation(reduceMotion ? Motion.reducedFade : Motion.look, value: ticket != nil)
            .navigationBarTitleDisplayMode(.inline)
            // A sheet inherits its presenter's alignment; Home's save button would center this copy.
            .multilineTextAlignment(.leading)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(japanese ? "閉じる" : "Done") { dismiss() } } }
        }.modifier(PageSizedSheet()).modifier(OfferCodeSheet(isPresented: $redeemSheet))
            .onChange(of: purchases.isBusy) { _, busy in if busy { asked = true } }
            .onChange(of: access) { old, new in
                // The first check after launch only finds what was already there, unless it was asked for here.
                guard !old.checking || asked,
                      new.purchased && !old.purchased || new.trialing && !old.trialing else { return }
                if let tried { store.configure(background: tried.background, typeface: tried.typeface) }
                voice.stopPlayback()
                if !arrived { onArrival() }
                restored = purchases.notice == .restored
                arrived = true
            }
            .onDisappear { voice.stopPlayback() }
            .task {
                Analytics.shared.record(.proScreenOpened, purchases.canStartTrial ? ["from": from, "offer": "trial"] : ["from": from])
                if purchases.product == nil { await purchases.loadProduct() }
            }.task {
                // Someone already in the program sees where they stand now; no one else is asked anything.
                if referrals.isEnabled, referrals.status != nil, !purchases.isPurchased { await referrals.refresh() }
            }
    }

    /// The stage first, then the reasons, with the price pinned under both.
    private var shop: some View {
        let facts = facts, offer = offer, cards = offer.deck(leading: phrase, phrases: store.phrases)
        return GeometryReader { geometry in
            ScrollViewReader { page in SteadyScroll { isHeld in
                VStack(spacing: Spacing.md) {
                    // The cards are held at one size; at the larger reading sizes the same expressions are a list.
                    // There are none when the collection could not be loaded.
                    if !typeSize.isAccessibilitySize, !cards.isEmpty {
                        ProStage(cards: cards, look: look, voice: voice, isHeld: isHeld, topInset: geometry.safeAreaInsets.top)
                    }
                    VStack(alignment: .leading, spacing: Spacing.lg) {
                        headline(facts).staggeredEntrance(0)
                        if purchases.isTrialing, let ends = purchases.trialEnds { trialStatus(ends).staggeredEntrance(1) }
                        if typeSize.isAccessibilitySize { actions(facts).staggeredEntrance(1) }
                        if typeSize.isAccessibilitySize, phrase == nil, !offer.next.isEmpty { nextUp(offer).staggeredEntrance(1) }
                        LookPicker(look: Binding(get: { look }, set: { tryOn($0); showStage(on: page) }), sample: cards.first)
                            // Where the page stops: a little below the tiles.
                            .background { Color.clear.id(Self.looks).padding(.bottom, -Spacing.sm) }
                            .staggeredEntrance(1)
                        if offer.freeLearned > 0 || offer.paused > 0 { progress(offer).staggeredEntrance(2) }
                        comparison(facts).staggeredEntrance(3)
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Label(japanese ? "買い切り。自動更新はありません" : "One purchase. No subscription.", systemImage: "checkmark.seal")
                            Label(japanese ? "オフラインで使えます" : "Works offline", systemImage: "wifi.slash")
                            Label(japanese ? "学習履歴は端末の中だけ" : "Your history stays on your device", systemImage: "lock")
                        }.labelStyle(ColumnLabelStyle()).font(.subheadline).foregroundStyle(Palette.secondary)
                            .staggeredEntrance(4)
                        Text(japanese
                             ? "無料のままでも、\(facts.freeExpressions)表現の学習・復習、コアイメージ\(facts.coreImages)種、練習、連続リスニング、背景\(facts.freeBackgrounds)種とフォント\(facts.freeFonts)種、保存とメモ各\(AccessPolicy.freeKeepLimit)件は続けて使えます。"
                             : "The free plan keeps its \(facts.freeExpressions) expressions, all \(facts.coreImages) core images, practice, continuous listening, \(facts.freeBackgrounds) backgrounds, \(facts.freeFonts) fonts, and up to \(AccessPolicy.freeKeepLimit) saved phrases and notes.")
                            .font(.caption).foregroundStyle(Palette.secondary)
                            .staggeredEntrance(5)
                        restoreAndTerms
                    }
                    .frame(maxWidth: 680, alignment: .leading).padding(.horizontal, Spacing.lg).frame(maxWidth: .infinity)
                }.padding(.top, typeSize.isAccessibilitySize ? Spacing.md : 0).padding(.bottom, Spacing.xl)
            } }
        }
        .background { ReadingBackground() }
        // The way forward stays in reach however far the reasons above it scroll. At the larger reading sizes the
        // trial's terms alone can fill a small screen, so there it follows the headline and scrolls with the rest.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !typeSize.isAccessibilitySize {
                // Capped before its margins, like the page above, so both keep one left edge on an iPad.
                actions(facts).frame(maxWidth: 680).padding(.horizontal, Spacing.lg).padding(.top, Spacing.md).padding(.bottom, Spacing.sm)
                    .frame(maxWidth: .infinity)
                    .background(Palette.paper)
                    .overlay(alignment: .top) { Divider() }
            }
        }
    }

    /// A look goes on the stage at once, and on Home only while Pro is open.
    private func tryOn(_ look: ProLook) {
        tried = look
        if purchases.hasFullAccess { store.configure(background: look.background, typeface: look.typeface) }
    }

    /// On a small iPhone the stage has left the screen by the time the looks are in reach. The page moves until they
    /// sit just above the price, which leaves the stage in view with what was put on it.
    private func showStage(on page: ScrollViewProxy) {
        guard !typeSize.isAccessibilitySize else { return }
        withAnimation(reduceMotion ? nil : Motion.look) { page.scrollTo(Self.looks, anchor: .bottom) }
    }

    private func ticketPage(_ ticket: ProTicket) -> some View {
        ProTicketPage(ticket: ticket, look: look, prints: arrived, restored: restored, phrase: phrase, start: startLearning) {
            VStack(spacing: 0) {
                // On a small iPhone the button under a new ticket would cover it.
                if !restored { notice }
                if !arrived { restoreAndTerms }
            }
        }
    }

    /// The way on from a new ticket: the expression that was tapped, now open, or today's cards on Home, and with
    /// those done the first card from the pile.
    private func startLearning() {
        dismiss()
        if let phrase { openPhrase?(phrase) } else { reminders.openLearning(orElse: offer.cards.first?.id) }
    }

    private var restoreAndTerms: some View {
        VStack(alignment: purchases.isPurchased ? .center : .leading, spacing: 0) {
            quietButton(japanese ? "購入を復元" : "Restore purchases", .restore) { await purchases.restore() }
                .accessibilityIdentifier("restorePurchases")
            HStack(spacing: Spacing.lg) {
                NavigationLink(japanese ? "プライバシー" : "Privacy") { PrivacyView() }
                Link(japanese ? "利用規約" : "Terms", destination: AppSupport.termsURL)
            }.font(.caption).frame(minHeight: 44)
        }
    }

    /// The outcome of the last request, beside the buttons that made it.
    @ViewBuilder private var notice: some View {
        if let notice = purchases.notice {
            Text(message(notice)).font(.subheadline).foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("purchaseNotice")
        }
    }

    private func trialStatus(_ ends: Date) -> some View {
        let until = ends.formatted(date: .abbreviated, time: .shortened)
        return HStack(spacing: Spacing.sm) {
            TrialDayMarks(begun: ProTicket.daysBegun(starts: ends.addingTimeInterval(-TimeInterval(AccessPolicy.trialDays) * 86_400), ends: ends, now: .now))
            Text(japanese ? "無料体験は\(until)まで" : "Free trial until \(until)")
                .font(.subheadline.weight(.medium)).foregroundStyle(accent.color)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("trialStatus")
        }
    }

    /// The tapped expression when there is one, then the collection as an open-ended claim.
    private func headline(_ facts: CatalogFacts) -> some View {
        let claim = CatalogFacts.openEnded(facts.expressions).formatted()
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            // The name wears the font being tried on: on a small iPhone the word on the card has left the screen by
            // then. New York keeps the room, so nothing below moves from one font to the next.
            Text(verbatim: "Izzy Pro").font(Typography.phrase).hidden()
                .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                    Text(verbatim: "Izzy Pro").font(look.typeface.font(.largeTitle)).fixedSize()
                        .accessibilityAddTraits(.isHeader)
                }
            if let phrase {
                Text(japanese ? "「\(phrase.phrase)」は、Izzy\u{A0}Proで学べます。" : "Learn “\(phrase.phrase)” with Izzy\u{A0}Pro.")
                    .font(.title3).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("purchasePhrase")
            }
            Text(japanese ? "\(claim)以上の表現を、使える言葉に。" : "Make \(claim)+ expressions yours.")
                .font(phrase == nil ? .title3 : .subheadline).foregroundStyle(phrase == nil ? Palette.ink : Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// How far the free plan has taken this learner, and any reviews that are waiting for Pro.
    private func progress(_ offer: ProOffer) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            (typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))) {
                Text(japanese ? "学んだ無料の表現" : "Free expressions learned")
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(verbatim: "\(offer.freeLearned.formatted()) / \(offer.freeTotal.formatted())")
                    .monospacedDigit().foregroundStyle(Palette.secondary)
            }.font(.subheadline)
            ProgressView(value: Double(offer.freeLearned), total: Double(max(1, offer.freeTotal))).tint(accent.mark)
            if offer.paused > 0 {
                Text(japanese ? "学習済みのPro表現\(offer.paused.formatted())個の復習は、Proで再開します。"
                     : "Reviews for the \(offer.paused.formatted()) Pro expressions you've learned resume with Pro.")
                    .font(.caption).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            } else if offer.freeLearned >= offer.freeTotal {
                Text(japanese ? "無料の表現は、すべて学びました。" : "You've learned every free expression.")
                    .font(.caption).foregroundStyle(Palette.secondary)
            }
        }.accessibilityElement(children: .combine).accessibilityIdentifier("purchaseProgress")
    }

    /// The first Pro expressions Home would bring this learner, at their levels, with their meanings:
    /// the pile on the stage as a list, for the larger reading sizes.
    private func nextUp(_ offer: ProOffer) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(japanese ? "Proで次に学ぶ表現" : "Next with Pro").font(Typography.metadata).foregroundStyle(Palette.secondary)
            ForEach(offer.next) { phrase in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(phrase.phrase).phraseFont(.title3)
                    if let difficulty = phrase.difficulty { PhraseDifficultyLabel(difficulty: difficulty) }
                    PhraseMeaning(phrase: phrase, language: store.data.meaningLanguage, font: .subheadline, leadOnly: true, color: Palette.secondary)
                }
            }
        }.padding(Spacing.lg).frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.large))
            .accessibilityElement(children: .combine).accessibilityIdentifier("purchaseNextUp")
    }

    /// The trial when this Apple Account still has one, with everything App Review asks a trial to say
    /// before it starts; otherwise the purchase. Buying stays one tap away in both.
    private func actions(_ facts: CatalogFacts) -> some View {
        VStack(spacing: Spacing.sm) {
            notice.frame(maxWidth: .infinity, alignment: .leading)
            if purchases.isChecking || purchases.isLoading {
                SwiftUI.ProgressView(japanese ? "購入情報を確認中…" : "Checking purchase information…").font(.caption)
            }
            if purchases.canStartTrial, let product = purchases.product {
                PrimaryButton(title: japanese ? "\(AccessPolicy.trialDays)日間、無料で試す" : "Try it free for \(AccessPolicy.trialDays) days",
                              isWorking: purchases.request == .trial) { Task { await purchases.startTrial() } }
                    .disabled(purchases.isBusy).accessibilityValue(status(of: .trial)).accessibilityIdentifier("startTrial")
                Text(japanese
                     ? "\(AccessPolicy.trialDays)日間、すべての表現・背景・フォントを使えます。終わると自動で無料プラン（\(facts.freeExpressions)表現）に戻り、料金はかかりません。Proを続けるには\(product.displayPrice)の買い切りで購入します。"
                     : "Every expression, background and font for \(AccessPolicy.trialDays) days. When it ends you're back on the free plan (\(facts.freeExpressions) expressions) and nothing is charged; keeping Pro is a one-time \(product.displayPrice).")
                    .font(.caption).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if friendPriceOpen {
                    Button(friendPriceTitle) { Task { await buyAtFriendPrice() } }
                        .font(Typography.control).frame(minHeight: 44).buttonStyle(PressStyle())
                        .disabled(referrals.isWorking || purchases.isChecking).accessibilityIdentifier("buyFriendPrice")
                }
                quietButton(japanese ? "\(product.displayPrice)で購入する" : "Buy now for \(product.displayPrice)", .purchase) { await purchases.purchase() }
                    .font(Typography.control).disabled(purchases.isChecking).accessibilityIdentifier("buyComplete")
            } else if friendPriceOpen, let product = purchases.product {
                // The friend price leads; the regular price stays one tap away.
                PrimaryButton(title: friendPriceTitle, symbol: "arrow.up.right") { Task { await buyAtFriendPrice() } }
                    .disabled(referrals.isWorking || purchases.isChecking).accessibilityIdentifier("buyFriendPrice")
                quietButton(japanese ? "通常価格\(product.displayPrice)で購入" : "Buy at the regular \(product.displayPrice)", .purchase) { await purchases.purchase() }
                    .font(Typography.control).disabled(purchases.isChecking).accessibilityIdentifier("buyComplete")
            } else if let product = purchases.product {
                PrimaryButton(title: japanese ? "\(product.displayPrice)で全表現を解放" : "Unlock everything for \(product.displayPrice)",
                              isWorking: purchases.request == .purchase) { Task { await purchases.purchase() } }
                    .disabled(purchases.isBusy || purchases.isChecking).accessibilityValue(status(of: .purchase)).accessibilityIdentifier("buyComplete")
                Text(japanese ? "買い切り・自動更新なし" : "One-time purchase · no subscription")
                    .font(.caption).foregroundStyle(Palette.secondary).multilineTextAlignment(.center)
            } else if !purchases.isLoading {
                Button(japanese ? "価格を再読み込み" : "Reload price") { Task { await purchases.loadProduct() } }.frame(minHeight: 44).buttonStyle(PressStyle()).accessibilityIdentifier("reloadPrice")
            }
            if friendPriceOpen, referrals.problem == .noCodes {
                Text(japanese ? "友達価格のコードを準備しています。少し時間をおいて、もう一度お試しください。" : "Friend-price codes are being prepared. Please try again a little later.")
                    .font(.caption).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if referrals.isEnabled, !friendPriceOpen, purchases.product != nil {
                NavigationLink { InviteView(from: "purchase") } label: {
                    Text(japanese ? "友達を招待すると、友達価格に" : "Invite friends for the friend price")
                }.font(.caption).frame(minHeight: 44).accessibilityIdentifier("purchaseInvite")
            }
        }
    }

    /// What VoiceOver adds to the button whose request the App Store is answering.
    private func status(of request: PurchaseStore.Request) -> String {
        guard purchases.request == request else { return "" }
        return japanese ? "処理中" : "Processing"
    }

    /// A text button that waits in its own place, so the buttons around it stay where they are.
    private func quietButton(_ title: String, _ request: PurchaseStore.Request, action: @escaping () async -> Void) -> some View {
        let isWorking = purchases.request == request
        return Button { Task { await action() } } label: { Text(title).working(isWorking) }
            .frame(minHeight: 44).buttonStyle(PressStyle(dimsWhenDisabled: !isWorking)).disabled(purchases.isBusy)
            .accessibilityLabel(title).accessibilityValue(status(of: request))
    }

    /// The friend price is an App Store offer code on Izzy Pro: the App Store opens with it filled in, shows the
    /// price and sells Pro, and the purchase arrives through `Transaction.updates` like any other.
    private func buyAtFriendPrice() async {
        Analytics.shared.record(.proPurchaseStarted, ["offer": "friend"])
        switch await referrals.route(.friend) {
        case .appStore(let url): openURL(url)
        case .redeemSheet: redeemSheet = true
        case nil: break
        }
    }

    /// Free beside Pro, in the learner's own numbers: the difference is the collection, not the features.
    /// Every figure comes from the catalog; the full collection is open-ended so it stays true as it grows.
    private func comparison(_ facts: CatalogFacts) -> some View {
        let all = "\(CatalogFacts.openEnded(facts.expressions).formatted())+"
        let examples = "\(CatalogFacts.openEnded(facts.examples).formatted())+"
        let keep = AccessPolicy.freeKeepLimit
        let rows: [(String, String, String)] = japanese
            ? [("学べる表現", "\(facts.freeExpressions)", all), ("例文と日本語訳", "\(facts.freeExamples)", examples), ("間隔をあけた復習", "\(facts.freeExpressions)表現", "すべて"), ("背景", "\(facts.freeBackgrounds)種", "\(facts.backgrounds)種"), ("フレーズのフォント", "\(facts.freeFonts)種", "\(facts.fonts)種"), ("フレーズの保存とメモ", "各\(keep)件", "無制限")]
            : [("Expressions", "\(facts.freeExpressions)", all), ("Examples with meanings", "\(facts.freeExamples)", examples), ("Spaced reviews", "\(facts.freeExpressions)", "All"), ("Backgrounds", "\(facts.freeBackgrounds)", "\(facts.backgrounds)"), ("Phrase fonts", "\(facts.freeFonts)", "\(facts.fonts)"), ("Saved phrases and notes", "\(keep) each", "Unlimited")]
        // Each figure with its plan's name: the larger reading sizes show it, and VoiceOver reads it at every size.
        let free: (String) -> String = { japanese ? "無料：\($0)" : "Free: \($0)" }
        let pro: (String) -> String = { japanese ? "Izzy Pro：\($0)" : "Izzy Pro: \($0)" }
        return VStack(spacing: 0) {
            if !typeSize.isAccessibilitySize {
                HStack {
                    Text(verbatim: " ").frame(maxWidth: .infinity, alignment: .leading)
                    Text(japanese ? "無料" : "Free").frame(width: 72)
                    Text(verbatim: "Izzy Pro").frame(width: 72)
                }.font(Typography.metadata).foregroundStyle(Palette.secondary)
                    .padding(.bottom, Spacing.xs).accessibilityHidden(true)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Divider() }
                Group {
                    if typeSize.isAccessibilitySize {
                        // Two columns would break these figures in the middle, so each plan takes its own line.
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(verbatim: row.0)
                            Text(verbatim: free(row.1)).foregroundStyle(Palette.secondary)
                            Text(verbatim: pro(row.2)).foregroundStyle(accent.color).fontWeight(.medium)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        HStack {
                            Text(verbatim: row.0).frame(maxWidth: .infinity, alignment: .leading)
                            Text(verbatim: row.1).foregroundStyle(Palette.secondary).frame(width: 72)
                            Text(verbatim: row.2).foregroundStyle(accent.color).fontWeight(.medium).frame(width: 72)
                        }
                    }
                }.font(.subheadline.monospacedDigit()).padding(.vertical, Spacing.sm)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: [row.0, free(row.1), pro(row.2)].joined(separator: japanese ? "、" : ", ")))
            }
        }.padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.sm)
            .frame(maxWidth: .infinity)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Radius.large))
    }

    private func message(_ notice: PurchaseStore.Notice) -> String {
        switch notice {
        case .unavailable: return japanese ? "価格を取得できませんでした。接続を確認して再読み込みしてください。" : "The price is unavailable. Check your connection and reload."
        case .failed: return japanese ? "手続きを完了できませんでした。時間をおいて再試行してください。" : "The request couldn't be completed. Please try again."
        case .pending: return japanese ? "購入は承認待ちです。承認されると自動で解放されます。" : "Your purchase is awaiting approval. Access unlocks when approved."
        case .cancelled: return japanese ? "キャンセルしました。" : "Cancelled."
        case .restored: return japanese ? "購入を復元しました。" : "Your purchase has been restored."
        case .nothingToRestore: return japanese ? "このApple Accountには復元できる購入が見つかりませんでした。" : "No purchase was found for this Apple Account."
        case .unverified: return japanese ? "購入を検証できませんでした。購入の復元をお試しください。" : "The purchase couldn't be verified. Try restoring purchases."
        }
    }
}

/// Speaking is free; the selected lesson content follows catalog access.
struct SpeakingSessionView: View {
    @Environment(PurchaseStore.self) private var purchases
    let phrases: [Phrase]
    var primedIDs: Set<String> = []
    var body: some View {
        let available = phrases.filter { purchases.allows($0) }
        PracticeView(phrases: available, primedIDs: primedIDs)
            .id(available.map(\.id))
    }
}

struct PrivacyView: View {
    var body: some View {
        PaperPage {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Text("Privacy").font(Typography.phrase) // page titles are serif, as on the purchase screen
                Text("Izzy does not require an account and has no advertising, and no third-party analytics SDK. The developer does not receive your notes, your saved phrases, what you search for, or which expressions you study.")
                Text("Izzy sends anonymous usage to izzy.unvalley.me, a server the developer runs: which screens are opened, that a review was rated and with which of the four ratings, whether it was a phrasal verb or an idiom, the settings in use, and the steps of the Izzy Pro purchase flow. It is identified only by a random value created when the app is installed and gone when it is deleted. No IP address is stored and nothing is shared with anyone else. Turn it off in Settings under Usage data.")
                Text("Progress, saved phrases, and personal notes are stored in the app's local storage. Your device backup settings may include this data. Deleting the app removes its local data; restoring a device backup may restore it.")
                Text("Apple processes purchases. Izzy checks Apple-verified purchase records on your device to unlock access. Restoring a purchase does not restore learning history from another device.")
                Text("Review reminders are scheduled on this device from your review dates and the time you choose. Turning them off in Settings cancels any scheduled reminders.")
                Text("Invitations: only when you open Invite friends, enter an invitation code, receive an offer code, open Izzy Pro while taking part, or buy Izzy Pro after entering a code, Izzy sends izzy.unvalley.me the record Apple signs for your copy of Izzy, which includes a number Apple issues for each Apple Account, and in the last case your Izzy Pro purchase record. When an Izzy Pro purchase is refunded, Apple notifies the same server. The server keeps these only as keyed hashes, and uses them only to keep track of codes and of friends who bought Izzy Pro.")
                Text("Example speech uses installed system voices. Your voice choice is saved on this device. Japanese meanings for every example are bundled in the app; no text is sent for translation.")
                Text("External reference links open their respective websites and follow those sites' privacy policies.")
                Link("Read privacy policy online", destination: AppSupport.privacyURL)
                    .frame(minHeight: 44).accessibilityIdentifier("onlinePrivacyPolicy")
                Link(AppSupport.email, destination: AppSupport.emailURL).frame(minHeight: 44)
                Text("Updated 11 December 2026").font(.caption).foregroundStyle(Palette.secondary)
            }
        }.navigationBarTitleDisplayMode(.inline)
    }
}
