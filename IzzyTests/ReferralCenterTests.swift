import XCTest
@testable import Izzy

/// Answers ReferralCenter's requests the way landing/worker/referral.js does, without a network.
private final class StubServer: URLProtocol {
    struct Call { let path: String; let body: [String: Any] }
    nonisolated(unsafe) static var answer: @Sendable (String, [String: Any]) -> (Int, Any) = { _, _ in (500, [:]) }
    nonisolated(unsafe) static var calls: [Call] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var data = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            stream.close()
        }
        let body = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let path = request.url?.path ?? ""
        Self.calls.append(Call(path: path, body: body))
        let (status, json) = Self.answer(path, body)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: json)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor final class ReferralCenterTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() async throws {
        suite = "ReferralCenterTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        StubServer.calls = []
        StubServer.answer = { _, _ in (500, [:]) }
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    /// When the code in `status(invitedBy:)` was entered: a minute before each test's purchase.
    nonisolated private static let invitedAt = Date().addingTimeInterval(-60)
    private static let purchase = ReferralCenter.SignedPurchase(jws: "signed.purchase.jws", originalID: 7, purchaseDate: Date())

    private func center(purchase: ReferralCenter.SignedPurchase? = ReferralCenterTests.purchase) -> ReferralCenter {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubServer.self]
        return ReferralCenter(defaults: defaults, session: URLSession(configuration: configuration),
                              signedAppTransaction: { "signed.app.jws" }, signedProPurchase: { purchase }, storefront: { "JPN" })
    }

    /// POST /r/me's answer in landing/worker/referral.js. Nonisolated, since the stub answers off the main actor.
    nonisolated private static func status(friends: Int = 0, invitedBy: String? = nil, friendCode: String? = nil,
                                           accepted: Bool? = nil, testEnvironment: Bool = false) -> [String: Any] {
        var body: [String: Any] = ["code": "K7Q2M9XP", "friends": friends, "friendPriceAt": 1, "freeAt": 3,
                                   "friendOffer": invitedBy != nil || friends >= 1, "freeOffer": friends >= 3,
                                   "friendCodeExpired": false, "freeCodeExpired": false, "freeCodeFor": NSNull(),
                                   "friendPrices": ["JPN": "¥1,200"], "testEnvironment": testEnvironment]
        body["invitedBy"] = invitedBy ?? NSNull()
        body["invitedAt"] = invitedBy == nil ? NSNull() : invitedAt.timeIntervalSince1970 * 1000
        body["friendCode"] = friendCode ?? NSNull()
        body["freeCode"] = NSNull()
        if let accepted { body["accepted"] = accepted }
        return body
    }

    func testStaysOffUntilTheServerSaysOn() async {
        StubServer.answer = { path, _ in
            path == "/r/config" ? (200, ["enabled": true, "friendPriceAt": 1, "freeAt": 3, "friendPrices": ["JPN": "¥1,200", "USA": "$7.99"]]) : (500, [:])
        }
        let referrals = center()
        XCTAssertFalse(referrals.isEnabled)
        await referrals.loadProgram()
        XCTAssertTrue(referrals.isEnabled)
        XCTAssertEqual(referrals.friendPriceText, "¥1,200", "the price of the learner's own storefront")
        XCTAssertTrue(StubServer.calls.allSatisfy { $0.body.isEmpty }, "the public settings carry nothing about the learner")
        XCTAssertTrue(center().isEnabled, "the answer is kept for the next launch")
    }

    func testSendsTheSignedAppTransactionAndKeepsTheStanding() async {
        StubServer.answer = { _, _ in (200, Self.status(friends: 2)) }
        let referrals = center()
        await referrals.refresh()
        XCTAssertEqual(StubServer.calls.map(\.path), ["/r/me"])
        XCTAssertEqual(StubServer.calls.first?.body["app"] as? String, "signed.app.jws")
        XCTAssertEqual(referrals.status?.friends, 2)
        XCTAssertEqual(center().status?.code, "K7Q2M9XP", "kept for the purchase screen and the next launch")
    }

    func testTellsWhatACodeEntryCameTo() async {
        let referrals = center()
        referrals.pendingCode = "ABCD1234"
        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234", accepted: true)) }
        let accepted = await referrals.redeem("abcd-1234")
        XCTAssertEqual(accepted, .accepted)
        XCTAssertEqual(StubServer.calls.last?.body["code"] as? String, "ABCD1234", "sent normalized")
        XCTAssertNil(referrals.pendingCode)

        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234", accepted: false)) }
        let already = await referrals.redeem("WXYZ5678")
        XCTAssertEqual(already, .alreadyInvited("ABCD1234"))
        StubServer.answer = { _, _ in (409, ["error": "own-code"]) }
        let own = await referrals.redeem("K7Q2M9XP")
        XCTAssertEqual(own, .ownCode)
        StubServer.answer = { _, _ in (404, ["error": "unknown-code"]) }
        let unknown = await referrals.redeem("ZZZZZZZZ")
        XCTAssertEqual(unknown, .unknownCode)
        let calls = StubServer.calls.count
        let malformed = await referrals.redeem("nope")
        XCTAssertEqual(malformed, .unknownCode)
        XCTAssertEqual(StubServer.calls.count, calls, "a code that cannot exist is not sent")
    }

    func testAnOfferCodeIsAskedForOnceAndTheLackOfOneIsSaid() async {
        let referrals = center()
        StubServer.answer = { path, _ in
            path == "/r/config" ? (200, ["enabled": true, "friendPriceAt": 1, "freeAt": 3]) : (503, ["error": "no-codes"])
        }
        await referrals.loadProgram()
        let none = await referrals.offerCode(.friend)
        XCTAssertNil(none)
        XCTAssertEqual(referrals.problem, .noCodes)
        XCTAssertTrue(referrals.isEnabled, "running out of codes is not the program switching off")

        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234", friendCode: "FRIEND1")) }
        let code = await referrals.offerCode(.friend)
        XCTAssertEqual(code, "FRIEND1")
        XCTAssertEqual(StubServer.calls.last?.body["kind"] as? String, "friend")
        let calls = StubServer.calls.count
        let again = await referrals.offerCode(.friend)
        XCTAssertEqual(again, "FRIEND1")
        XCTAssertEqual(StubServer.calls.count, calls, "a code already given is not asked for again")
    }

    func testTheProgramSwitchingOffHidesIt() async {
        StubServer.answer = { path, _ in
            path == "/r/config" ? (200, ["enabled": true, "friendPriceAt": 1, "freeAt": 3]) : (503, ["error": "unavailable"])
        }
        let referrals = center()
        await referrals.loadProgram()
        await referrals.refresh()
        XCTAssertFalse(referrals.isEnabled)
    }

    func testReportsAPurchaseOnlyAfterACodeAndOnlyOnce() async {
        let referrals = center()
        await referrals.reportPurchase()
        XCTAssertTrue(StubServer.calls.isEmpty, "a learner who never entered a code sends nothing")

        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234", accepted: true)) }
        _ = await referrals.redeem("ABCD1234")
        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234")) }
        await referrals.reportPurchase()
        XCTAssertEqual(StubServer.calls.last?.path, "/r/purchased")
        XCTAssertEqual(StubServer.calls.last?.body["transaction"] as? String, "signed.purchase.jws")
        let calls = StubServer.calls.count
        await referrals.reportPurchase()
        await center().reportPurchase()
        XCTAssertEqual(StubServer.calls.count, calls, "the same purchase is reported once, across launches")
    }

    func testWithoutAPurchaseNothingIsReported() async {
        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234", accepted: true)) }
        let referrals = center(purchase: nil)
        _ = await referrals.redeem("ABCD1234")
        let calls = StubServer.calls.count
        await referrals.reportPurchase()
        XCTAssertEqual(StubServer.calls.count, calls)
    }

    func testAPurchaseFromBeforeTheCodeIsNotReported() async {
        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234", accepted: true)) }
        let earlier = ReferralCenter.SignedPurchase(jws: "signed.purchase.jws", originalID: 7, purchaseDate: Self.invitedAt.addingTimeInterval(-86400))
        let referrals = center(purchase: earlier)
        _ = await referrals.redeem("ABCD1234")
        let calls = StubServer.calls.count
        await referrals.reportPurchase()
        XCTAssertEqual(StubServer.calls.count, calls)
    }

    func testTestFlightUsesApplesCodeSheetAndIsGivenNoCode() async {
        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234", testEnvironment: true)) }
        let referrals = center()
        await referrals.refresh()
        let calls = StubServer.calls.count
        let route = await referrals.route(.friend)
        XCTAssertEqual(route, .redeemSheet)
        XCTAssertEqual(StubServer.calls.count, calls, "nothing is asked of the server")

        // A server that says so itself, before the app knew, leads to the same sheet.
        StubServer.answer = { path, _ in
            path == "/r/offer" ? (403, ["error": "test-environment"]) : (200, Self.status(invitedBy: "ABCD1234"))
        }
        let other = center()
        await other.refresh()
        let refused = await other.route(.friend)
        XCTAssertEqual(refused, .redeemSheet)
    }

    func testAnOfferCodeOpensTheAppStoreWithItFilledIn() async {
        StubServer.answer = { _, _ in (200, Self.status(invitedBy: "ABCD1234", friendCode: "FRIEND1")) }
        let referrals = center()
        await referrals.refresh()
        let route = await referrals.route(.friend)
        XCTAssertEqual(route, OfferCodeRedemption.url(code: "FRIEND1").map(ReferralCenter.OfferCodeRoute.appStore))
    }

    func testRequestsAtTheSameTimeAreAllSent() async {
        StubServer.answer = { _, _ in (200, Self.status()) }
        let referrals = center()
        async let first: Void = referrals.refresh()
        async let second: Void = referrals.refresh()
        _ = await (first, second)
        XCTAssertEqual(StubServer.calls.count, 2)
        XCTAssertFalse(referrals.isWorking)
    }
}
