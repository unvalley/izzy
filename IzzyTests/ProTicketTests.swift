import XCTest
@testable import Izzy

final class ProTicketTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)
    private let day: TimeInterval = 86_400

    func testEachDayOfThePassIsMarkedFromItsFirstMoment() {
        let ends = AccessPolicy.trialEnd(startedAt: start)
        func begun(_ offset: TimeInterval) -> Int { ProTicket.daysBegun(starts: start, ends: ends, now: start.addingTimeInterval(offset)) }
        XCTAssertEqual(begun(-1), 0, "a pass that has not started has no day behind it")
        XCTAssertEqual(begun(0), 1, "the first day counts as it starts")
        XCTAssertEqual(begun(day - 1), 1)
        XCTAssertEqual(begun(day), 2)
        XCTAssertEqual(begun(ends.timeIntervalSince(start) - 1), AccessPolicy.trialDays, "every mark is filled on the last day")
        XCTAssertEqual(begun(ends.timeIntervalSince(start) + 30 * day), AccessPolicy.trialDays, "and stays filled after it")
    }

    func testTheAmountIsTheOneTheAppStoreRecorded() {
        let japan = Locale(identifier: "ja_JP")
        XCTAssertEqual(ProTicket.paid(1_900, currencyCode: "JPY", locale: japan)?.filter(\.isNumber), "1900")
        XCTAssertEqual(ProTicket.paid(1_500, currencyCode: "JPY", locale: Locale(identifier: "en_US")), "¥1,500",
                       "an offer code's price is printed as it was paid")
        XCTAssertNil(ProTicket.paid(0, currencyCode: "JPY", locale: japan), "a free transaction has no payment to print")
        XCTAssertNil(ProTicket.paid(nil, currencyCode: "JPY", locale: japan))
        XCTAssertNil(ProTicket.paid(1_900, currencyCode: nil, locale: japan))
    }

    func testARecordOpensProForGoodWhenBoughtAndUntilItsEndWhenTried() {
        let ends = AccessPolicy.trialEnd(startedAt: start)
        XCTAssertFalse(ProRecord().opensPro(at: start))

        let trial = ProRecord(trialStarted: start)
        XCTAssertTrue(trial.isTrialing(at: start))
        XCTAssertTrue(trial.opensPro(at: ends.addingTimeInterval(-1)))
        XCTAssertFalse(trial.opensPro(at: ends), "the trial closes at its end")

        let bought = ProRecord(purchase: .init(on: start, paid: "¥1,900"), trialStarted: start)
        XCTAssertFalse(bought.isTrialing(at: start), "buying during the trial ends the trial")
        XCTAssertTrue(bought.opensPro(at: ends.addingTimeInterval(365 * day)))
    }

    func testTheLastRecordIsKeptExactly() {
        let record = ProRecord(purchase: .init(on: start.addingTimeInterval(0.123_456), paid: "¥1,900"), trialStarted: start)
        XCTAssertEqual(ProRecord(saved: record.saved), record)
        XCTAssertNil(ProRecord().saved, "a refund leaves nothing behind")
        XCTAssertEqual(ProRecord(saved: nil), ProRecord())
        XCTAssertEqual(ProRecord(saved: Data("unreadable".utf8)), ProRecord(), "and nothing unreadable opens Pro")
    }
}
