import XCTest
@testable import Izzy

final class ReferralTests: XCTestCase {
    func testCodesForgiveHowPeopleTypeThem() {
        XCTAssertEqual(ReferralCode.normalize("k7q2-m9xp"), "K7Q2M9XP")
        XCTAssertEqual(ReferralCode.normalize(" K7Q2 M9XP\n"), "K7Q2M9XP")
        XCTAssertEqual(ReferralCode.normalize("ko12il3x"), "K012113X", "O reads as zero, I and L as one")
        XCTAssertNil(ReferralCode.normalize("K7Q2M9X"), "seven characters")
        XCTAssertNil(ReferralCode.normalize("K7Q2M9XU"), "U is not in the alphabet")
        XCTAssertNil(ReferralCode.normalize("K7Q2M9XPK"), "nine characters")
        XCTAssertNil(ReferralCode.normalize(String(repeating: "-", count: 40) + "K7Q2M9XP"))
    }

    func testAgreesWithTheServerOnCodesAndLinks() {
        // landing/worker/referral.test.mjs normalizes the same input to the same code, and its
        // invitation page answers at the same path.
        XCTAssertEqual(ReferralCode.normalize(" ko12 il3x "), "K012113X")
        XCTAssertEqual(ReferralCode.display("K7Q2M9XP"), "K7Q2-M9XP")
        XCTAssertEqual(ReferralCode.link("K7Q2M9XP").absoluteString, "https://izzy.unvalley.me/i/K7Q2M9XP")
    }

    func testReadsTheCodeFromEitherKindOfLink() throws {
        XCTAssertEqual(ReferralCode.code(in: try XCTUnwrap(URL(string: "izzy://invite/K7Q2M9XP"))), "K7Q2M9XP")
        XCTAssertEqual(ReferralCode.code(in: try XCTUnwrap(URL(string: "https://izzy.unvalley.me/i/k7q2-m9xp"))), "K7Q2M9XP")
        XCTAssertNil(ReferralCode.code(in: try XCTUnwrap(URL(string: "izzy://today"))))
        XCTAssertNil(ReferralCode.code(in: try XCTUnwrap(URL(string: "https://example.com/i/K7Q2M9XP"))))
        XCTAssertNil(ReferralCode.code(in: try XCTUnwrap(URL(string: "izzy://invite/nope"))))
    }

    func testDecodesWhatTheServerSends() throws {
        // The shape of POST /r/redeem's answer in landing/worker/referral.js, extra fields included.
        let json = #"{"code":"K7Q2M9XP","friends":2,"invitedBy":"ABCD1234","invitedAt":1796947200000,"friendPriceAt":1,"freeAt":3,"friendOffer":true,"freeOffer":false,"friendCode":"FRIEND1","friendCodeExpired":false,"freeCode":"FREE1","freeCodeExpired":true,"freeCodeFor":"self","friendPrices":{"JPN":"¥1,200"},"testEnvironment":false,"accepted":true}"#
        let status = try JSONDecoder().decode(ReferralStatus.self, from: Data(json.utf8))
        XCTAssertEqual(status.friends, 2)
        XCTAssertEqual(status.friendsToFriendPrice, 0)
        XCTAssertEqual(status.friendsToFree, 1)
        XCTAssertEqual(status.friendPrices?["JPN"], "¥1,200")
        XCTAssertEqual(status.invitedDate, Date(timeIntervalSince1970: 1_796_947_200))
        XCTAssertEqual(status.freeCodeFor, .yourself)
        XCTAssertTrue(status.freeCodeExpired)
        XCTAssertTrue(status.canBuyAtFriendPrice)
        let program = try JSONDecoder().decode(ReferralProgram.self, from: Data(#"{"enabled":false,"friendPriceAt":1,"freeAt":3,"friendPrices":null}"#.utf8))
        XCTAssertFalse(program.enabled)
    }

    func testCountsWhatIsLeftBeforeEachReward() {
        var status = ReferralStatus(code: "K7Q2M9XP", friends: 0, invitedBy: nil, friendPriceAt: 1, freeAt: 3,
                                    friendOffer: false, freeOffer: false, friendCode: nil, freeCode: nil)
        XCTAssertEqual(status.friendsToFriendPrice, 1)
        XCTAssertEqual(status.friendsToFree, 3)
        status.invitedBy = "ABCD1234"
        status.friendOffer = true
        XCTAssertEqual(status.friendsToFriendPrice, 0, "an invited learner has the friend price before any friend buys")
        status.friends = 3
        status.freeOffer = true
        XCTAssertEqual(status.friendsToFree, 0)
    }

    func testALapsedFriendPriceCodeClosesTheFriendPrice() {
        var status = ReferralStatus(code: "K7Q2M9XP", friends: 0, invitedBy: "ABCD1234", friendPriceAt: 1, freeAt: 3,
                                    friendOffer: true, freeOffer: false, friendCode: "FRIEND1", freeCode: nil)
        XCTAssertTrue(status.canBuyAtFriendPrice)
        status.friendCodeExpired = true
        XCTAssertFalse(status.canBuyAtFriendPrice, "one code per person, ever: a lapsed one is not replaced")
    }

    func testRedemptionLinksCarryOnlyAnOfferCode() throws {
        let url = try XCTUnwrap(OfferCodeRedemption.url(code: "ABC123DEF456"))
        XCTAssertEqual(url.absoluteString, "https://apps.apple.com/redeem?ctx=offercodes&id=6814155678&code=ABC123DEF456")
        XCTAssertNil(OfferCodeRedemption.url(code: ""))
        XCTAssertNil(OfferCodeRedemption.url(code: "ABC&id=1"))
    }
}
