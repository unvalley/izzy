import XCTest
@testable import Izzy

final class ProOfferTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private func met(_ phrases: [Phrase]) -> [String: MemoryReview] {
        Dictionary(uniqueKeysWithValues: phrases.map { ($0.id, MemoryReview(due: now, introduced: now, lastReviewed: now)) })
    }

    func testCountsTheFreePlanInTheLearnersOwnNumbers() throws {
        let phrases = try Catalog.load()
        let free = phrases.filter { AccessPolicy.allows($0, purchased: false) }
        let offer = ProOffer(phrases: phrases, memory: met(Array(free.prefix(7))), kind: .all)
        XCTAssertEqual(offer.freeLearned, 7)
        XCTAssertEqual(offer.freeTotal, AccessPolicy.freeIDs.count)
    }

    func testNextIsWhatHomeWouldIntroduceWithPro() throws {
        let phrases = try Catalog.load()
        let offer = ProOffer(phrases: phrases, memory: [:], kind: .idioms, levels: PhraseLevelFilter(levels: [.a2]), count: 3)
        XCTAssertEqual(offer.next.count, 3)
        for phrase in offer.next {
            XCTAssertFalse(AccessPolicy.allows(phrase, purchased: false), "only Pro expressions are offered")
            XCTAssertTrue(phrase.isIdiom)
            XCTAssertEqual(phrase.difficulty, .a2, "a level the free plan lacks is still the learner's choice")
        }
        // The daily queue's order with Pro open and nothing met yet.
        let visible = HomeDerivation.visible(phrases, purchased: true, kind: .idioms, levels: PhraseLevelFilter(levels: [.a2]))
        let queue = MemoryScheduler.queue(phrases: visible, states: [:], focus: "", now: now, dailyNewLimit: 3)
        XCTAssertEqual(offer.next.map(\.id), queue.map(\.id))
    }

    func testMetProExpressionsAreNotOfferedAgain() throws {
        let phrases = try Catalog.load()
        let first = ProOffer(phrases: phrases, memory: [:], kind: .phrasalVerbs, count: 1).next
        let after = ProOffer(phrases: phrases, memory: met(first), kind: .phrasalVerbs, count: 1).next
        XCTAssertNotEqual(first.map(\.id), after.map(\.id), "a phrase met during a trial or before a refund is not news")
        XCTAssertEqual(ProOffer(phrases: phrases, memory: met(first), kind: .phrasalVerbs).paused, 1, "its reviews wait for Pro")
    }

    func testTheCardsShowBothKindsAtTheLearnersLevels() throws {
        let phrases = try Catalog.load()
        let offer = ProOffer(phrases: phrases, memory: [:], kind: .all, levels: PhraseLevelFilter(levels: [.b1]))
        XCTAssertEqual(offer.cards.count, ProOffer.cardCount)
        XCTAssertEqual(offer.cards.prefix(6).map(\.isIdiom), [false, true, false, true, false, true], "a few cards show the range")
        XCTAssertTrue(offer.cards.allSatisfy { $0.difficulty == .b1 && !AccessPolicy.allows($0, purchased: false) })
        XCTAssertEqual(Set(offer.cards.map(\.id)).count, offer.cards.count)
        let verbs = ProOffer(phrases: phrases, memory: [:], kind: .phrasalVerbs)
        XCTAssertEqual(verbs.cards.count, ProOffer.cardCount, "one kind alone still fills the pile")
        XCTAssertTrue(verbs.cards.allSatisfy { !$0.isIdiom })
    }

    func testTheDeckLeadsWithTheTappedExpression() throws {
        let phrases = try Catalog.load()
        let offer = ProOffer(phrases: phrases, memory: [:], kind: .all)
        let tapped = try XCTUnwrap(offer.cards.dropFirst(3).first)
        let deck = offer.deck(leading: tapped, phrases: phrases)
        XCTAssertEqual(deck.count, 7)
        XCTAssertEqual(deck.first?.id, tapped.id)
        XCTAssertEqual(Set(deck.map(\.id)).count, deck.count, "the tapped card is not in the pile twice")
        XCTAssertEqual(offer.deck(leading: nil, phrases: phrases).map(\.id), offer.cards.prefix(7).map(\.id))
        // Every expression at the learner's levels has been met: the pile falls back to the rest of Pro.
        let met = met(phrases.filter { $0.difficulty == .a1 })
        let emptied = ProOffer(phrases: phrases, memory: met, kind: .all, levels: PhraseLevelFilter(levels: [.a1]))
        XCTAssertTrue(emptied.cards.isEmpty)
        XCTAssertEqual(emptied.deck(leading: nil, phrases: phrases).count, 7)
    }

    func testTheExtraCardStaysForTheDayAndChangesTheNext() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let offer = ProOffer(phrases: try Catalog.load(), memory: [:], kind: .all)
        let morning = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 7)))
        let night = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 23, minute: 59)))
        XCTAssertEqual(offer.extraCard(on: morning, calendar: calendar)?.id, offer.extraCard(on: night, calendar: calendar)?.id)
        let month = try (0..<ProOffer.cardCount).map { try XCTUnwrap(calendar.date(byAdding: .day, value: $0, to: morning)) }
        let cards = Set(month.compactMap { offer.extraCard(on: $0, calendar: calendar)?.id })
        XCTAssertEqual(cards.count, ProOffer.cardCount, "a month of finished days without a repeat")
        XCTAssertNil(ProOffer(phrases: [], memory: [:], kind: .all).extraCard(on: morning, calendar: calendar))
    }

    func testEveryLevelFromA2HasFreeExpressionsToTry() throws {
        let free = try Catalog.load().filter { AccessPolicy.allows($0, purchased: false) }
        for level in [PhraseDifficulty.a2, .b1, .b2, .c1] {
            XCTAssertGreaterThanOrEqual(free.filter { $0.difficulty == level }.count, 5, "\(level.rawValue) has too little to try for free")
        }
    }

    func testTheTrialLastsTheDaysItStates() {
        XCTAssertEqual(AccessPolicy.trialEnd(startedAt: now).timeIntervalSince(now), TimeInterval(AccessPolicy.trialDays) * 86_400)
    }

    func testTheTrialNoticeComesTheDayBeforeAtTheReminderTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 24, hour: 8)))
        let end = AccessPolicy.trialEnd(startedAt: start)
        let notice = try XCTUnwrap(AccessPolicy.trialNotice(endingAt: end, hour: 21, minute: 0, now: start, calendar: calendar))
        XCTAssertEqual(calendar.dateComponents([.month, .day, .hour], from: notice), DateComponents(month: 10, day: 30, hour: 21))
        XCTAssertNil(AccessPolicy.trialNotice(endingAt: end, hour: 21, minute: 0, now: notice, calendar: calendar), "never in the past")
    }

    func testTheFreePlanFinishesOnlyWhenNothingNewIsLeft() throws {
        let phrases = try Catalog.load()
        let visible = HomeDerivation.visible(phrases, purchased: false, kind: .all)
        XCTAssertFalse(ProOffer.freePlanFinished(visible: visible, memory: met(Array(visible.dropLast())), purchased: false))
        XCTAssertTrue(ProOffer.freePlanFinished(visible: visible, memory: met(visible), purchased: false))
        XCTAssertFalse(ProOffer.freePlanFinished(visible: visible, memory: met(visible), purchased: true), "Pro has more to learn")
        XCTAssertFalse(ProOffer.freePlanFinished(visible: [], memory: [:], purchased: false), "an empty filter is not a finished plan")
    }
}
