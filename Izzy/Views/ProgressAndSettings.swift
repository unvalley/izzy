import SwiftUI

struct SettingsView: View {
    /// Presented as the Settings tab rather than a sheet: no Done button, large title.
    var inTab = false
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    @Environment(PurchaseStore.self) private var purchases
    @Environment(ReferralCenter.self) private var referrals
    @State private var purchase = false
    @Environment(LearningStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                if purchases.isPurchased {
                    Section {
                        Button { purchase = true } label: { ProTicketRow(ticket: purchases.ticket, background: store.data.backgroundChoice) }
                            .accessibilityIdentifier("completeSettings")
                        Button { Task { await purchases.restore(); purchase = purchases.notice != nil } } label: { // a cancelled sign-in opens nothing
                            HStack { Text("Restore purchases"); Spacer(); if purchases.request == .restore { ProgressView().accessibilityHidden(true) } }
                        }.disabled(purchases.isBusy).accessibilityIdentifier("settingsRestore")
                    }
                } else {
                    // One row, sized like the rest of Settings; restoring lives on the Pro screen it opens.
                    Section {
                        Button { purchase = true } label: {
                            ProInvitation(expressions: store.phrases.count, trialEnds: purchases.isTrialing ? purchases.trialEnds : nil,
                                          trialOffered: purchases.canStartTrial)
                        }
                            .accessibilityIdentifier("completeSettings")
                    }
                }
                // Intent-based groups: what you learn, reminders, looks, and about.
                Section {
                    // The daily goal is changed from Home's progress count, where it is used; the collection and its levels are chosen here.
                    Picker("Phrases to learn", selection: Binding(get: { store.data.homeKindFilter }, set: { store.configure(homeKind: $0) })) {
                        ForEach(PhraseKindFilter.allCases, id: \.self) { Text(LocalizedStringKey($0.title)).tag($0) }
                    }.pickerStyle(.menu).accessibilityIdentifier("phrasesToLearn")
                        .accessibilityValue(Text(LocalizedStringKey(store.data.homeKindFilter.title)))
                    NavigationLink { LevelSettingsView() } label: {
                        LabeledContent("Levels to learn") { LevelChoiceSummary() }
                    }.accessibilityIdentifier("levelsToLearn")
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("Explain phrases in").font(.subheadline).foregroundStyle(Palette.secondary)
                        Picker("Explain phrases in", selection: Binding(get: { store.data.meaningLanguage }, set: { store.configure(meaningLanguage: $0) })) {
                            ForEach(MeaningLanguage.allCases, id: \.self) { language in
                                Text(LocalizedStringKey(language.title)).tag(language)
                            }
                        }.pickerStyle(.segmented).labelsHidden()
                    }.padding(.vertical, Spacing.xxs)
                    NavigationLink { DifficultySettingsView() } label: {
                        LabeledContent("Difficulty display") { Text(LocalizedStringKey(store.data.difficultyDisplay.title)) }
                    }.accessibilityIdentifier("difficultySettings")
                    NavigationLink("Reading voice") { SpeechSettingsView() }
                        .accessibilityIdentifier("speechSettings")
                    // The interface language is a per-app choice in iOS Settings; the app only links there.
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        Link(destination: url) {
                            LabeledContent("App language") {
                                HStack(spacing: Spacing.xs) {
                                    Text(Locale.current.localizedString(forLanguageCode: Bundle.main.preferredLocalizations.first ?? "en") ?? "")
                                    LeavesAppMark()
                                }
                            }
                        }.accessibilityIdentifier("appLanguage")
                    }
                } header: {
                    Text("Learning")
                }
                ReviewReminderSettingsSection()
                Section("Appearance") {
                    Picker("Theme", selection: Binding(get: { store.data.themeChoice }, set: { store.configure(theme: $0) })) {
                        ForEach(AppTheme.allCases, id: \.self) { choice in
                            Text(LocalizedStringKey(choice.title)).tag(choice)
                        }
                    }.pickerStyle(.menu).accessibilityIdentifier("appTheme")
                        .accessibilityValue(Text(LocalizedStringKey(store.data.themeChoice.title)))
                    NavigationLink { TodayBackgroundSettingsView() } label: {
                        LabeledContent("Home background") { Text(LocalizedStringKey(store.data.background(fullAccess: purchases.hasFullAccess).title)) }
                    }.accessibilityIdentifier("todayBackground")
                    NavigationLink { PhraseTypefaceSettingsView() } label: {
                        LabeledContent("Phrase font") { Text(verbatim: store.data.typeface(fullAccess: purchases.hasFullAccess).title) }
                    }.accessibilityIdentifier("phraseTypeface")
                    Picker("Accent color", selection: Binding(get: { store.data.accentColor }, set: { store.configure(accent: $0) })) {
                        ForEach(AppAccent.allCases, id: \.self) { choice in
                            Label { Text(LocalizedStringKey(choice.title)) } icon: {
                                Image(uiImage: choice.swatch(in: scheme))
                            }.tag(choice)
                        }
                    }.pickerStyle(.menu).accessibilityIdentifier("accentColor")
                        .accessibilityValue(Text(LocalizedStringKey(store.data.accentColor.title)))
                }
                Section {
                    Toggle("Share anonymous usage", isOn: Binding(get: { Analytics.shared.isEnabled },
                                                                  set: { Analytics.shared.setEnabled($0) }))
                        .tint(accent.mark).accessibilityIdentifier("shareUsage")
                } header: {
                    Text("Usage data")
                } footer: {
                    Text("Which screens and settings get used, so Izzy can be improved. Sent without an account and with nothing you have written — no phrases, notes or searches.")
                }
                Section {
                    // An invitation is the way to share Izzy once the program is on: it carries the friend price.
                    if referrals.isEnabled {
                        NavigationLink { InviteView(from: "settings") } label: { Text("Invite friends") }
                            .accessibilityIdentifier("inviteFriends")
                    } else {
                        // No preview of our own: the share sheet shows the landing page's social card.
                        ShareLink(item: AppSupport.shareURL) { Text("Share Izzy") }
                            .accessibilityIdentifier("shareIzzy")
                    }
                    NavigationLink("Privacy policy") { PrivacyView() }
                    Link(destination: AppSupport.termsURL) { HStack { Text("Terms of use"); Spacer(); LeavesAppMark() } }
                        .accessibilityIdentifier("settingsTerms")
                    NavigationLink("Contact support") { SupportView() }
                        .accessibilityIdentifier("contactSupport")
                    NavigationLink("Learning approach") { MethodView() }
                    NavigationLink("Licenses") { LicensesView() }
                        .accessibilityIdentifier("licenses")
                    LabeledContent("Version", value: AppSupport.versionDescription)
                        .accessibilityIdentifier("appVersion")
                } header: {
                    Text("About")
                }
                #if DEBUG
                DeveloperSection()
                #endif
            }.scrollContentBackground(.hidden).background { ReadingBackground() }
                .sheet(isPresented: $purchase) { PurchaseView(from: "settings") }
                .closesForReviewRequest($purchase)
                .tint(Palette.ink).foregroundStyle(Palette.ink).navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if !inTab { ToolbarItem(placement: .confirmationAction) { Button("Done") { store.finishOnboarding(); dismiss() } } }
                }
        }
    }
}

#if DEBUG
/// Debug builds only: Pro without a purchase, and the moment a purchase prints its ticket, to look at without paying.
private struct DeveloperSection: View {
    @Environment(PurchaseStore.self) private var purchases
    @Environment(LearningStore.self) private var store
    @Environment(\.appAccent) private var accent
    @State private var printed: ProTicket?

    var body: some View {
        Section("Developer") {
            Toggle("Unlock Pro on this device", isOn: Binding(get: { purchases.debugUnlocked }, set: { purchases.setDebugUnlocked($0) }))
                .tint(accent.mark).accessibilityIdentifier("debugUnlockPro")
            // The sheet belongs to one row: on the section, every row would try to present it.
            Button { printed = .owned(since: .now, paid: ProTicket.paid(1_900, currencyCode: "JPY")) } label: { Text(verbatim: "Print a Pro ticket") }
                .accessibilityIdentifier("debugPrintTicket")
                .sheet(isPresented: Binding(get: { printed != nil }, set: { if !$0 { printed = nil } })) {
                    if let printed {
                        ProTicketPage(ticket: printed, look: ProLook(background: store.data.backgroundChoice, typeface: store.data.typefaceChoice),
                                      prints: true) { self.printed = nil } footer: { EmptyView() }
                    }
                }
            Button { printed = .trial(starts: .now, ends: AccessPolicy.trialEnd(startedAt: .now)) } label: { Text(verbatim: "Print a trial pass") }
                .accessibilityIdentifier("debugPrintPass")
        }
    }
}
#endif

/// A mark beside its text, and above it at the larger reading sizes, where a column beside a mark is a few letters wide.
private func leadingStack(_ typeSize: DynamicTypeSize, spacing: CGFloat, @ViewBuilder content: () -> some View) -> some View {
    (typeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
        : AnyLayout(HStackLayout(spacing: spacing)))(content)
}

/// The top of Settings for an owner: their ticket at the size of a stamp, which opens the ticket itself.
private struct ProTicketRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let ticket: ProTicket?
    let background: TodayBackground
    private var since: String? {
        if case .owned(let since?, _) = ticket { return since.formatted(date: .abbreviated, time: .omitted) }
        return nil
    }
    var body: some View {
        HStack(spacing: Spacing.md) {
            leadingStack(typeSize, spacing: Spacing.md) {
                MiniTicket(background: background)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Izzy Pro").font(.body.weight(.semibold))
                    Group {
                        if let since { Text("Purchased on \(since)") } else { Text("Purchased") }
                    }.font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondary)
        }
        .padding(.vertical, Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Purchased")
        .accessibilityValue(Text(verbatim: since ?? ""))
    }
}

/// The top of Settings on the free plan: one row led by an ink "PRO" label, the only filled mark on the screen.
private struct ProInvitation: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let expressions: Int
    /// While the trial runs, the row says until when; before it starts, that it exists.
    var trialEnds: Date? = nil
    var trialOffered = false
    var body: some View {
        HStack(spacing: Spacing.sm) {
            leadingStack(typeSize, spacing: Spacing.sm) {
                Text(verbatim: "PRO")
                    .font(.caption.weight(.bold)).tracking(1.2)
                    .foregroundStyle(Palette.paper)
                    .padding(.horizontal, Spacing.xs).padding(.vertical, Spacing.xxs)
                    .background(Palette.ink, in: Capsule())
                    .accessibilityHidden(true) // the name beside it says the same
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Izzy Pro").font(.body.weight(.semibold))
                    Group {
                        if let trialEnds {
                            Text("Free trial until \(trialEnds.formatted(date: .abbreviated, time: .shortened))")
                        } else if trialOffered {
                            Text("Try every expression free for \(AccessPolicy.trialDays) days.")
                        } else {
                            Text("Make \(CatalogFacts.openEnded(expressions).formatted())+ expressions yours.")
                        }
                    }.font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                .foregroundStyle(Palette.secondary).accessibilityHidden(true)
        }
        .padding(.vertical, Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .onAppear { Analytics.shared.record(.proLockShown, ["place": "settings"]) }
    }
}

/// The arrow on a row that opens something outside Izzy: iOS Settings or the browser.
private struct LeavesAppMark: View {
    var body: some View { Image(systemName: "arrow.up.right").font(.caption.weight(.semibold)).accessibilityHidden(true) }
}

struct DailyGoalView: View {
    var isInitial = false
    @Environment(LearningStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appAccent) private var accent
    @State private var count = 5
    /// Set once the stored goal has loaded, so opening the screen does not buzz.
    @State private var loaded = false
    /// Three paces cover the range learners actually pick; older custom values stay valid until changed.
    private let presets = [5, 10, 20]

    var body: some View {
        PaperPage {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(spacing: Spacing.xs) {
                    ForEach(presets, id: \.self) { option in
                        Button { count = option } label: {
                            // One weight in both states; the surface and color carry the choice.
                            Text("\(option)").font(.title3.monospacedDigit().weight(.medium))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .selectionSurface(count == option, cornerRadius: Radius.medium)
                        }.buttonStyle(PressStyle())
                            .accessibilityLabel("\(option) new phrases per day")
                            .accessibilityAddTraits(count == option ? [.isSelected] : [])
                            .accessibilityIdentifier("dailyGoal-\(option)")
                    }
                }
                Stepper("Custom: \(count)", value: $count.animation(Motion.snappy), in: 1...50)
                    .font(.subheadline).monospacedDigit().accessibilityIdentifier("dailyGoalCount")
                Text("New expressions per day, phrasal verbs and idioms together. Reviews are added on top.")
                    .font(.footnote).foregroundStyle(Palette.secondary)
                PrimaryButton(title: isInitial ? String(localized: "Set daily goal") : String(localized: "Save daily goal")) {
                    store.configureDailyGoal(count)
                    dismiss()
                }.accessibilityIdentifier("saveDailyGoal")
                if isInitial {
                    Button("Decide later") { store.skipDailyGoal(); dismiss() }
                        .font(Typography.control).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(PressStyle())
                        .accessibilityIdentifier("skipDailyGoal")
                }
            }
        }.foregroundStyle(Palette.ink).tint(accent.color)
            .navigationTitle("Daily learning").navigationBarTitleDisplayMode(.inline)
            .onAppear { count = store.data.newPhrasesPerDay; loaded = true }
            // The trigger only exists once the stored goal has loaded, so loading it is not a "change".
            .sensoryFeedback(.selection, trigger: loaded ? count : nil) { old, _ in old != nil }
    }
}


/// Notices for third-party material the app ships; the licence text stays in English, as published.
struct LicensesView: View {
    var body: some View {
        PaperPage {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(verbatim: "CMU Pronouncing Dictionary").font(Typography.section).accessibilityAddTraits(.isHeader)
                Text("The pronunciations under each phrase are based on the CMU Pronouncing Dictionary.")
                    .font(.body).foregroundStyle(Palette.secondary)
                Text(verbatim: Self.cmudict).font(.caption).foregroundStyle(Palette.secondary)
            }
        }.navigationTitle("Licenses").navigationBarTitleDisplayMode(.inline)
    }

    // scripts/data/cmudict-LICENSE.txt, with its fixed line breaks joined so paragraphs wrap to the screen.
    static let cmudict = """
        Copyright (C) 1993-2015 Carnegie Mellon University. All rights reserved.

        Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

        1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer. The contents of this file are deemed to be source code.

        2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.

        This work was supported in part by funding from the Defense Advanced Research Projects Agency, the Office of Naval Research and the National Science Foundation of the United States of America, and by member companies of the Carnegie Mellon Sphinx Speech Consortium. We acknowledge the contributions of many volunteers to the expansion and improvement of this dictionary.

        THIS SOFTWARE IS PROVIDED BY CARNEGIE MELLON UNIVERSITY ``AS IS'' AND ANY EXPRESSED OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED.  IN NO EVENT SHALL CARNEGIE MELLON UNIVERSITY NOR ITS EMPLOYEES BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
        """
}

struct MethodView: View {
    var body: some View {
        PaperPage {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                item("Retrieve before you reveal", "Trying to produce a reply gives you a retrieval opportunity. Reading an example and recognizing it is a different task.", "Karpicke & Roediger, 2008", "https://doi.org/10.1126/science.1152408")
                item("Review the meaning", "On Home, recall the meaning before you open it, then rate how well you remembered. Again brings a phrase back in 10 minutes; Hard, Good and Easy space it farther apart. Each button shows the next interval. Choose 1–50 new phrases a day in Daily learning. Due reviews come first and are counted separately.", "Anki: answer buttons", "https://docs.ankiweb.net/studying.html#answer-buttons")
                item("Intervals that adapt", "Meaning reviews use an SM-2-derived schedule: successful recall lengthens the interval, while difficulty reduces future growth. This is not Anki’s FSRS model or an individual prediction of when you will forget.", "SuperMemo: SM-2 algorithm", "https://super-memory.com/english/ol/sm2.htm")
                item("Come back after a gap", "Reviews are spaced using your own recall ratings. The spacing principle has research support; this app’s exact intervals are a simple design choice, not a validated optimum.", "Kim & Webb, 2022", "https://doi.org/10.1111/lang.12479")
                item("Learn a meaning in a situation", "A phrase can have several meanings. Each entry focuses on one sense, its word order, and its conversational use. Examples and explanations were written for Izzy; this is not a reproduction of the PHaVE list.", "Garnier & Schmitt, 2015", "https://doi.org/10.1177/1362168814559798")
                Text("This is guided solo practice. Try one phrase in a real conversation, and notice how the other person responds.").font(.body).foregroundStyle(Palette.secondary)
            }
        }.navigationTitle("Learning approach").navigationBarTitleDisplayMode(.inline)
    }
    private func item(_ title: LocalizedStringKey, _ body: LocalizedStringKey, _ source: String, _ url: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title).font(Typography.section).accessibilityAddTraits(.isHeader)
            Text(body).font(.body).foregroundStyle(Palette.secondary)
            if let link = URL(string: url) { Link(source, destination: link).font(.caption).frame(minHeight: 44) }
        }
    }
}
