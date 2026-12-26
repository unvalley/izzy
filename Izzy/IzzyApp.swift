import SwiftUI

@main
struct IzzyApp: App {
    @State private var purchases = PurchaseStore()
    @State private var referrals = ReferralCenter()
    @State private var listening = ListeningPlayer()
    @State private var reminders: ReviewReminderCenter
    @State private var store: LearningStore
    init() {
        let reminderCenter = ReviewReminderCenter()
        reminderCenter.installDelegate()
        _reminders = State(initialValue: reminderCenter)
        // Left to itself, iOS 26's bar draws the other tabs in black, and in gray once a sheet has closed over it.
        if #available(iOS 26, *) { UITabBar.appearance().unselectedItemTintColor = UIColor(Palette.ink) }
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        let testFile = URL.applicationSupportDirectory.appending(path: "Izzy-UI-tests/learning.json")
        if args.contains("--reset-ui-tests") {
            try? FileManager.default.removeItem(at: testFile)
            // What Home's completion was told to put off lives in defaults, outside the test store.
            for key in [CompletionNextStep.reminderSnoozedKey, CompletionNextStep.extraCardSnoozedKey, CompletionNextStep.extraCardTurnedKey, RatingPrompt.lastAskedKey] {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        let learningStore = LearningStore(file: args.contains("--ui-tests") ? testFile : nil)
        // The UI-test store keeps its Japanese default unless a test opts into the device language.
        if !args.contains("--ui-tests") || args.contains("--locale-language") {
            learningStore.configureDefaultLanguage(japanese: Self.prefersJapanese)
        }
        if args.contains("--ui-tests"), !args.contains("--choose-daily-goal"), !args.contains("--show-onboarding"), learningStore.data.dailyNewGoal == nil {
            learningStore.configureDailyGoal(5)
        }
        if args.contains("--ui-tests"), args.contains("--reset-ui-tests"), args.contains("--stats-fixture") {
            Self.seedStats(in: learningStore)
        }
        if args.contains("--ui-tests"), args.contains("--reset-ui-tests"), args.contains("--pack-fixture") {
            Self.seedPack(in: learningStore)
        }
        if args.contains("--ui-tests"), args.contains("--reset-ui-tests"), args.contains("--free-finished-fixture") {
            Self.seedFreePlanFinished(in: learningStore)
        }
        _store = State(initialValue: learningStore)
        #else
        let learningStore = LearningStore()
        learningStore.configureDefaultLanguage(japanese: Self.prefersJapanese)
        _store = State(initialValue: learningStore)
        #endif
    }
    /// Japanese devices start with Japanese explanations; every other language starts with Easy English.
    private static var prefersJapanese: Bool { Bundle.main.preferredLocalizations.first == "ja" }
    #if DEBUG
    /// Test-only records in the isolated UI-test store; never touches real progress.
    private static func seedStats(in store: LearningStore) {
        let now = Date.now
        let calendar = Calendar.current
        let phrases = Array(store.phrases.prefix(10))
        guard phrases.count == 10 else { return }
        // The days before today are practiced at eight in the evening, so a store image taken earlier in the day
        // announces the next review for an hour someone would pick.
        func date(_ offset: Int) -> Date {
            let day = calendar.date(byAdding: .day, value: offset, to: now)!
            return offset < 0 ? calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day)! : now
        }
        for offset in -6...0 {
            let phrase = phrases[offset + 6]
            store.rateMemory(phrase, .good, now: date(offset))
            if offset.isMultiple(of: 2) { store.rate(phrase, .effort, mode: "spoken", now: date(offset)) }
        }
        for offset in [-40, -39, -33, -18] { store.rateMemory(phrases[7], .good, now: date(offset)) }
        store.rateMemory(phrases[8], .easy, now: date(-2))
        if let idiom = store.phrases.first(where: \.isIdiom) { store.rateMemory(idiom, .good, now: now) }
        store.finishRehearsal(now: date(-3))
        store.finishRehearsal(now: date(-1))
    }
    /// Test-only: practice four days ago and yesterday, with two days between left without any, so the
    /// pack prototype has finished days and empty ones to show.
    private static func seedPack(in store: LearningStore) {
        let phrases = store.phrases.prefix(6)
        guard phrases.count == 6 else { return }
        func date(_ offset: Int) -> Date { Calendar.current.date(byAdding: .day, value: offset, to: .now)! }
        for phrase in phrases.prefix(4) { store.rateMemory(phrase, .good, now: date(-4)) }
        for phrase in phrases.suffix(2) { store.rateMemory(phrase, .good, now: date(-1)) }
    }
    /// Test-only: every free expression met two days ago and remembered with Easy (due in two more days),
    /// so Home has nothing new or due and the free plan's end shows on its completion.
    private static func seedFreePlanFinished(in store: LearningStore) {
        guard let met = Calendar.current.date(byAdding: .day, value: -2, to: .now) else { return }
        for phrase in store.phrases where AccessPolicy.allows(phrase, purchased: false) {
            store.rateMemory(phrase, .easy, now: met)
        }
    }
    #endif
    private var preferredColorScheme: ColorScheme? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--design-dark") { return .dark }
        #endif
        return store.data.themeChoice.colorScheme
    }
    var body: some SwiftUI.Scene {
        WindowGroup {
            RootView().environment(listening).environment(store).environment(purchases).environment(reminders).environment(referrals)
                .task { await purchases.start() }
                .task { await referrals.loadProgram() }
                .preferredColorScheme(preferredColorScheme)
                #if DEBUG
                // iOS draws the line of the home indicator in some of a UI test's captures and not in others.
                .persistentSystemOverlays(ProcessInfo.processInfo.arguments.contains("--ui-tests") ? .hidden : .automatic)
                #endif
        }
    }
}

private struct TrialNoticeInput: Equatable {
    let end: Date?
    let preferences: ReviewReminderPreferences
    let japanese: Bool
}

struct RootView: View {
    @Environment(PurchaseStore.self) private var purchases
    @Environment(\.scenePhase) private var scenePhase
    @Environment(LearningStore.self) private var store
    @Environment(ReviewReminderCenter.self) private var reminders
    @Environment(ListeningPlayer.self) private var listening
    @Environment(ReferralCenter.self) private var referrals
    @State private var listeningDetails = false
    @State private var inviteFromLink = false
    @State private var proFromNotice = false
    @State private var tab = 0
    /// The first daily goal is asked once Home has been seen, not in the same moment as a purchase screen closes.
    @State private var asksDailyGoal = false
    /// Tall enough for the first daily goal and its two buttons; larger text takes more, up to the full screen.
    @ScaledMetric private var dailyGoalHeight = 390.0
    private var reminderInput: ReviewReminderInput {
        .init(preferences: store.data.reminderPreferences,
              reviews: store.data.memoryReviews ?? [:],
              allowedIDs: Set(store.phrases.filter { purchases.allows($0) }.map(\.id)),
              japanese: store.data.meaningLanguage == .japanese)
    }
    var body: some View {
        Group {
            if store.data.needsOnboarding && !choosingDailyGoal {
                OnboardingView()
            } else {
                mainTabs
            }
        }
        // The introduction's purchase screen; each tab presents its own.
        .presentsPro()
        .environment(\.appAccent, store.data.accentColor)
            .environment(\.phraseTypeface, store.data.typeface(fullAccess: purchases.hasFullAccess))
            .onOpenURL { url in
                if url == WidgetSharing.todayURL { tab = 0 }
                if let code = ReferralCode.code(in: url) { openInvitation(code) }
            }
            .sheet(isPresented: $inviteFromLink) { NavigationStack { InviteView(from: "link", showsDone: true) } }
            // A purchase by someone who entered a code counts for the friend who sent it, once.
            .onChange(of: purchases.isPurchased, initial: true) { _, purchased in
                if purchased { Task { await referrals.reportPurchase() } }
            }
            // A cold launch never crosses into .active, so the first open is recorded here.
            .task { openedApp() }
    }
    /// An invitation link opens Invite friends with its code ready to use, once the program is known to be on.
    private func openInvitation(_ code: String) {
        referrals.pendingCode = code
        Task {
            if !referrals.isEnabled { await referrals.loadProgram() }
            if referrals.isEnabled { inviteFromLink = true }
        }
    }
    /// One open per foreground, with the configuration it ran under recorded once a day
    /// so retention can be read against the settings someone actually chose.
    private func openedApp() {
        Analytics.shared.record(.appOpen)
        Analytics.shared.recordSettings(Analytics.settingsProperties(store.data, fullAccess: purchases.hasFullAccess))
        Analytics.shared.flush()
    }
    private var choosingDailyGoal: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--choose-daily-goal")
        #else
        false
        #endif
    }
    #if DEBUG
    private static var showsPack: Bool {
        let args = ProcessInfo.processInfo.arguments
        return !args.contains("--ui-tests") || args.contains("--pack-fixture")
    }
    #endif
    /// Tabs show only their icon. The tab button reads its name from the image, so the image carries it.
    private static func tabIcon(_ symbol: String, _ name: String.LocalizationValue) -> Image {
        let image = UIImage(systemName: symbol) ?? UIImage()
        image.accessibilityLabel = String(localized: name)
        return Image(uiImage: image)
    }
    private var mainTabs: some View {
        TabView(selection: $tab) {
            NavigationStack { TodayView() }.presentsPro().safeAreaInset(edge: .bottom, spacing: 0) { ListeningMiniPlayer { listeningDetails = true } }.tint(Palette.ink).tabItem { Self.tabIcon("house.fill", "Home") }.tag(0)
            NavigationStack { LibraryView() }.presentsPro().safeAreaInset(edge: .bottom, spacing: 0) { ListeningMiniPlayer { listeningDetails = true } }.tint(Palette.ink).tabItem { Self.tabIcon("rectangle.stack.fill", "Phrases") }.tag(1)
            SettingsView(inTab: true).safeAreaInset(edge: .bottom, spacing: 0) { ListeningMiniPlayer { listeningDetails = true } }.tint(Palette.ink).tabItem { Self.tabIcon("gearshape.fill", "Settings") }.tag(2)
            #if DEBUG
            // Prototype of today's learning as a pack to open and solve; see TodayPackView. UI tests, and the store
            // images they take, see the tabs that ship unless they ask for the pack.
            if Self.showsPack {
                NavigationStack { TodayPackView() }.presentsPro().tint(Palette.ink).tabItem { Self.tabIcon("shippingbox.fill", "Pack") }.tag(3)
            }
            #endif
        }.tint(store.data.accentColor.color)
            .environment(\.appAccent, store.data.accentColor)
            .environment(\.phraseTypeface, store.data.typeface(fullAccess: purchases.hasFullAccess))
            .task {
                try? await Task.sleep(for: .seconds(0.6))
                asksDailyGoal = true
            }
            .sheet(isPresented: Binding(get: { asksDailyGoal && store.data.needsDailyGoal }, set: { _ in })) {
                NavigationStack { DailyGoalView(isInitial: true) }.interactiveDismissDisabled()
                    .presentationDetents([.height(dailyGoalHeight)])
            }
            .sheet(isPresented: $listeningDetails) { ListeningView() }
            .onChange(of: purchases.hasFullAccess) { _, _ in
                listening.restrict(to: Set(store.phrases.filter { purchases.allows($0) }.map(\.id)))
            }
            .onChange(of: reminderInput, initial: true) { _, input in reminders.update(input) }
            .onChange(of: WidgetInput(store: store, purchased: purchases.hasFullAccess), initial: true) { _, _ in
                WidgetBridge.update(store: store, purchased: purchases.hasFullAccess)
            }
            .onChange(of: reminders.reviewRequest) { _, request in if request != nil { tab = 0 } }
            // The day-before notice of the trial's end, kept in step with the trial and the reminder settings.
            .task(id: TrialNoticeInput(end: purchases.isTrialing ? purchases.trialEnds : nil,
                                       preferences: store.data.reminderPreferences,
                                       japanese: store.data.meaningLanguage == .japanese)) {
                await reminders.updateTrialNotice(endingAt: purchases.isTrialing ? purchases.trialEnds : nil,
                                                  preferences: store.data.reminderPreferences,
                                                  japanese: store.data.meaningLanguage == .japanese)
            }
            .onChange(of: reminders.proRequest) { _, request in if request != nil { proFromNotice = true } }
            .sheet(isPresented: $proFromNotice) { PurchaseView(from: "trialEndingNotice") }
            .closesForReviewRequest($listeningDetails)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    reminders.update(reminderInput)
                    Task { await purchases.refresh() }
                    openedApp()
                }
                // Leaving the foreground is the moment a session's events are complete.
                if phase == .background { Analytics.shared.flush() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in reminders.update(reminderInput) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in reminders.update(reminderInput) }
            .alert("Progress needs attention", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
                Button("Try saving again") { store.errorMessage = nil; store.persist() }
                Button("Dismiss", role: .cancel) { store.errorMessage = nil }
            } message: { Text(LocalizedStringKey(store.errorMessage ?? "")) }
    }
}
