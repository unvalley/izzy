import Foundation
import Observation
import StoreKit

/// The invitation program's side of the app (`landing/worker/referral.js` is the other side).
///
/// Who someone is comes from the App Store: the AppTransaction Apple signs for this app carries an
/// identifier that is the same for one Apple Account on every device, and izzy.unvalley.me checks
/// Apple's signature before it trusts it. That signed record is sent only when the learner acts:
/// opening Invite friends, entering a code, asking for an offer code, or (after entering a code)
/// buying Izzy Pro, which is what counts for the friend who invited them. Everything sold through
/// the program is an App Store offer code on Izzy Pro, redeemed in the App Store.
@MainActor @Observable final class ReferralCenter {
    enum Problem: Equatable { case offline, unverified, noCodes, testEnvironment }
    /// Where an offer code is used: the App Store with the code filled in, or, in TestFlight and App
    /// Review, Apple's own code sheet in the app, since the program's codes are App Store codes.
    enum OfferCodeRoute: Equatable { case appStore(URL), redeemSheet }
    /// The Izzy Pro purchase that counts for the inviter, as the App Store signed it.
    struct SignedPurchase: Sendable {
        var jws: String
        var originalID: UInt64
        var purchaseDate: Date
    }

    /// The program's public settings; nil until izzy.unvalley.me has answered once.
    private(set) var program: ReferralProgram?
    /// This learner's standing, from the last answer; nil until they first open Invite friends.
    private(set) var status: ReferralStatus?
    private(set) var isWorking = false
    @ObservationIgnored private var requests = 0 { didSet { isWorking = requests > 0 } }
    private(set) var problem: Problem?
    /// A code from an invitation link, waiting on Invite friends for the learner to apply it.
    var pendingCode: String?
    /// The App Store storefront the learner buys from, as StoreKit names it ("JPN").
    private(set) var storefront: String?

    var isEnabled: Bool { program?.enabled == true }
    /// The friend price in the learner's own storefront, such as "¥1,200"; nil where none is set.
    var friendPriceText: String? {
        storefront.flatMap { (status?.friendPrices ?? program?.friendPrices)?[$0] }
    }

    private static let base = URL(string: "https://izzy.unvalley.me/r/")!
    private static let programKey = "referral.program"
    private static let statusKey = "referral.status"
    /// The purchase already reported for the inviter, so it is sent once.
    private static let reportedKey = "referral.reportedPurchase"

    private let defaults: UserDefaults
    private let session: URLSession
    private let signedAppTransaction: @Sendable () async throws -> String
    private let signedProPurchase: @Sendable () async -> SignedPurchase?
    private let currentStorefront: @Sendable () async -> String?
    /// Debug builds with `--referral-fixture` show the screens without a server.
    private var offline = false

    init(defaults: UserDefaults = .standard,
         session: URLSession? = nil,
         signedAppTransaction: @escaping @Sendable () async throws -> String = ReferralCenter.appTransactionJWS,
         signedProPurchase: @escaping @Sendable () async -> SignedPurchase? = ReferralCenter.proPurchase,
         storefront: @escaping @Sendable () async -> String? = { await Storefront.current?.countryCode }) {
        self.defaults = defaults
        self.currentStorefront = storefront
        self.signedAppTransaction = signedAppTransaction
        self.signedProPurchase = signedProPurchase
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 15
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
        program = Self.load(ReferralProgram.self, defaults.data(forKey: Self.programKey))
        status = Self.load(ReferralStatus.self, defaults.data(forKey: Self.statusKey))
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--referral-fixture") {
            offline = true
            let prices = ["JPN": "¥1,200", "USA": "$7.99"]
            program = ReferralProgram(enabled: true, friendPriceAt: 1, freeAt: 3, friendPrices: prices)
            status = ReferralStatus(code: "K7Q2M9XP", friends: 1, invitedBy: nil, friendPriceAt: 1, freeAt: 3,
                                    friendOffer: true, freeOffer: false, friendCode: nil, freeCode: nil, friendPrices: prices)
        } else if args.contains("--ui-tests") {
            // UI tests never reach the server; the program stays off unless the fixture asks for it.
            offline = true
            program = nil
            status = nil
        }
        #endif
    }

    // MARK: Requests

    /// Reads whether the program is on. Public settings only: nothing identifies the learner.
    func loadProgram() async {
        storefront = await currentStorefront()
        guard !offline else { return }
        var request = URLRequest(url: Self.base.appending(path: "config"))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let program = Self.load(ReferralProgram.self, data) else { return }
        self.program = program
        defaults.set(data, forKey: Self.programKey)
    }

    /// The learner's own code and standing; makes the code on first use.
    func refresh() async {
        _ = await post("me", [:])
    }

    func redeem(_ input: String) async -> ReferralRedemption {
        guard let code = ReferralCode.normalize(input) else { return .unknownCode }
        guard let (status, body) = await post("redeem", ["code": code], expecting: [404, 409]) else { return .failed }
        switch status {
        case 404: return .unknownCode
        case 409: return .ownCode
        default:
            pendingCode = nil
            if (body?["accepted"] as? Bool) == true { return .accepted }
            if let first = self.status?.invitedBy { return .alreadyInvited(first) }
            return .failed
        }
    }

    /// The App Store offer code of a kind this learner has earned, given to them for good.
    func offerCode(_ kind: ReferralOfferKind, for purpose: ReferralOfferPurpose = .yourself) async -> String? {
        if let held = kind == .friend ? status?.friendCode : status?.freeCode { return held }
        guard let (code, body) = await post("offer", ["kind": kind.rawValue, "purpose": purpose.rawValue], expecting: [403, 503]) else { return nil }
        switch code {
        case 503: problem = .noCodes; return nil
        case 403: problem = body?["error"] as? String == "test-environment" ? .testEnvironment : .offline; return nil
        default: return kind == .friend ? status?.friendCode : status?.freeCode
        }
    }

    /// Where to take the learner to use the offer code of a kind; nil when there is none to use, with `problem` saying why.
    func route(_ kind: ReferralOfferKind) async -> OfferCodeRoute? {
        if status?.testEnvironment == true { return .redeemSheet }
        let code = await offerCode(kind)
        if problem == .testEnvironment { return .redeemSheet }
        return code.flatMap(OfferCodeRedemption.url(code:)).map(OfferCodeRoute.appStore)
    }

    /// Tells izzy.unvalley.me that a learner who entered a code has bought Izzy Pro since, once, so it
    /// counts for the friend whose code it was. Nothing is sent for anyone else.
    func reportPurchase() async {
        guard !offline, let invited = status?.invitedDate, let purchase = await signedProPurchase(),
              purchase.purchaseDate >= invited else { return }
        let reported = String(purchase.originalID)
        guard defaults.string(forKey: Self.reportedKey) != reported else { return }
        if await post("purchased", ["transaction": purchase.jws]) != nil {
            defaults.set(reported, forKey: Self.reportedKey)
        }
    }

    /// Posts the signed AppTransaction with `fields`; returns the status code and body when the answer is
    /// a status (200) or one of `expecting`, and records why not otherwise.
    private func post(_ path: String, _ fields: [String: String], expecting: Set<Int> = []) async -> (Int, [String: Any]?)? {
        guard !offline else { return nil }
        requests += 1
        defer { requests -= 1 }
        problem = nil
        let app: String
        do { app = try await signedAppTransaction() } catch { problem = .unverified; return nil }
        var request = URLRequest(url: Self.base.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: fields.merging(["app": app]) { new, _ in new })
        guard let (data, response) = try? await session.data(for: request), let http = response as? HTTPURLResponse else {
            problem = .offline
            return nil
        }
        if http.statusCode == 200, let status = Self.load(ReferralStatus.self, data) {
            self.status = status
            defaults.set(data, forKey: Self.statusKey)
            return (200, try? JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        if expecting.contains(http.statusCode) {
            return (http.statusCode, try? JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        switch http.statusCode {
        case 401: problem = .unverified
        // The program was switched off: hide it until it is on again.
        case 503: program?.enabled = false
        default: problem = .offline
        }
        return nil
    }

    private static func load<T: Decodable>(_ type: T.Type, _ data: Data?) -> T? {
        data.flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    // MARK: What the App Store signs

    nonisolated static func appTransactionJWS() async throws -> String {
        let result = try await AppTransaction.shared
        guard case .verified = result else { throw StoreKitError.notEntitled }
        return result.jwsRepresentation
    }

    nonisolated static func proPurchase() async -> SignedPurchase? {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.productID == AccessPolicy.productID,
                  transaction.revocationDate == nil else { continue }
            return SignedPurchase(jws: result.jwsRepresentation, originalID: transaction.originalID, purchaseDate: transaction.purchaseDate)
        }
        return nil
    }
}
