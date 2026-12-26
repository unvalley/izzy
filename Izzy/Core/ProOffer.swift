import Foundation

/// What the free plan has given a learner so far and what Izzy Pro would give them next, worked out
/// from the catalog and their own reviews. Every Pro invitation speaks in these numbers and phrases
/// rather than in general claims, so the offer is the learner's next step, not an advertisement.
struct ProOffer: Sendable {
    /// Free expressions already met in meaning recall.
    let freeLearned: Int
    /// Expressions the free plan opens in this catalog.
    let freeTotal: Int
    /// Pro expressions already met, during a trial or before a refund: their reviews wait for Pro.
    let paused: Int
    /// The first Pro expressions Home would introduce, in the order it would introduce them.
    let next: [Phrase]
    /// Pro expressions to turn over and hear: phrasal verbs and idioms by turns, each in the order Home would
    /// bring them, so a few cards show what the collection is like rather than one corner of it.
    let cards: [Phrase]
    /// Enough for a month of finished days without the same extra card twice.
    static let cardCount = 30

    init(phrases: [Phrase], memory: [String: MemoryReview], kind: PhraseKindFilter,
         levels: PhraseLevelFilter = .all, focus: String = "", count: Int = 3) {
        var freeLearned = 0, freeTotal = 0, paused = 0
        var locked: [Phrase] = []
        // The level choice as Pro would apply it: a level the free plan has nothing in is still the learner's choice.
        let levels = levels.applied(phrases: phrases, purchased: true, kind: kind)
        for phrase in phrases {
            if AccessPolicy.allows(phrase, purchased: false) {
                freeTotal += 1
                if memory[phrase.id] != nil { freeLearned += 1 }
            } else if memory[phrase.id] != nil {
                paused += 1
            } else if kind.allows(phrase), levels.allows(phrase) {
                locked.append(phrase)
            }
        }
        self.freeLearned = freeLearned
        self.freeTotal = freeTotal
        self.paused = paused
        // The same order the daily queue picks new phrases in: the conversation focus first, then by ID.
        func precedes(_ a: Phrase, _ b: Phrase) -> Bool {
            if (a.scene == focus) != (b.scene == focus) { return a.scene == focus }
            return a.id < b.id
        }
        next = locked.smallest(count, by: precedes)
        cards = Self.byTurns(locked.filter { !$0.isIdiom }.smallest(Self.cardCount, by: precedes),
                             locked.filter(\.isIdiom).smallest(Self.cardCount, by: precedes))
    }

    /// One from each list by turns; when one runs out, the other carries on alone.
    private static func byTurns(_ a: [Phrase], _ b: [Phrase]) -> [Phrase] {
        var turns: [Phrase] = []
        for index in 0..<max(a.count, b.count) where turns.count < cardCount {
            if index < a.count { turns.append(a[index]) }
            if index < b.count, turns.count < cardCount { turns.append(b[index]) }
        }
        return turns
    }

    /// The cards the purchase screen lets someone play with: the expression they tapped first, then the
    /// learner's own. When nothing at their levels is left to offer, any Pro expression will do, so the pile
    /// is never empty.
    func deck(leading tapped: Phrase?, phrases: [Phrase], count: Int = 7) -> [Phrase] {
        var deck = tapped.map { [$0] } ?? []
        let rest = cards.isEmpty ? Array(phrases.lazy.filter { !AccessPolicy.allows($0, purchased: false) }.prefix(count + 1)) : cards
        for phrase in rest where deck.count < count && phrase.id != tapped?.id { deck.append(phrase) }
        return deck
    }

    /// The one more card a finished day ends with on the free plan: the same all day, another the day after.
    func extraCard(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> Phrase? {
        cards.isEmpty ? nil : cards[calendar.turn(on: date, of: cards.count)]
    }

    /// Whether Home's free deck has nothing new left: every free expression the filters show has been met.
    /// Reviews continue; only new expressions have run out, which is the moment Pro is worth mentioning.
    static func freePlanFinished(visible: [Phrase], memory: [String: MemoryReview], purchased: Bool) -> Bool {
        !purchased && !visible.isEmpty && visible.allSatisfy { memory[$0.id] != nil }
    }
}

extension Calendar {
    /// Which of `count` things is a day's, going round: the same from one midnight to the next where the learner
    /// is. `ordinality(of: .day, in: .era, for:)` moves on at midnight in GMT, which is nine in the morning in Japan.
    func turn(on date: Date, of count: Int) -> Int {
        let start = startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
        return abs(dateComponents([.day], from: start, to: startOfDay(for: date)).day ?? 0) % count
    }
}
