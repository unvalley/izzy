import Foundation

/// Invitation codes: eight Crockford base-32 characters made by izzy.unvalley.me from the learner's
/// Apple Account, so the same person keeps the same code on every device and after a reinstall.
enum ReferralCode {
    /// No I, L, O or U, so a code read aloud or copied by hand has one spelling.
    static let alphabet = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    static let host = "izzy.unvalley.me"

    /// What someone typed or pasted, in any case, with spaces or hyphens, and with the letters
    /// Crockford reads as digits; nil when it cannot be a code.
    static func normalize(_ input: String) -> String? {
        guard input.count <= 32 else { return nil }
        let code = String(input.uppercased().filter { !$0.isWhitespace && $0 != "-" }.map { character -> Character in
            switch character {
            case "O": "0"
            case "I", "L": "1"
            default: character
            }
        })
        return code.count == 8 && code.allSatisfy(alphabet.contains) ? code : nil
    }

    /// Four and four, the way the invitation page shows it.
    static func display(_ code: String) -> String {
        guard code.count == 8 else { return code }
        return "\(code.prefix(4))-\(code.suffix(4))"
    }

    /// The link a learner shares; it opens the invitation page, which links to the App Store and to Izzy.
    static func link(_ code: String) -> URL { URL(string: "https://\(host)/i/\(code)")! }

    /// The code in an invitation link: `izzy://invite/CODE` from the invitation page's button, or the
    /// shared link itself.
    static func code(in url: URL) -> String? {
        let parts = url.pathComponents.filter { $0 != "/" }
        if url.scheme == "izzy", url.host == "invite", parts.count == 1 { return normalize(parts[0]) }
        if url.scheme == "https", url.host == host, parts.count == 2, parts[0] == "i" { return normalize(parts[1]) }
        return nil
    }
}

/// Whether the invitation program is on, from izzy.unvalley.me's public settings. Until it is, the app
/// shows nothing about invitations.
struct ReferralProgram: Codable, Equatable, Sendable {
    var enabled: Bool
    /// Friends who bought Izzy Pro before the inviter is offered the friend price.
    var friendPriceAt: Int
    /// Friends who bought Izzy Pro before the inviter is given Izzy Pro.
    var freeAt: Int
    /// The friend price per App Store storefront, keyed as StoreKit names storefronts ("JPN": "¥1,200"),
    /// as App Store Connect prices the paid offer. A storefront without one is shown no figure.
    var friendPrices: [String: String]?
}

/// Where a learner stands in the invitation program, as izzy.unvalley.me last answered.
struct ReferralStatus: Codable, Equatable, Sendable {
    /// Their own code.
    var code: String
    /// Friends who entered it and then bought Izzy Pro.
    var friends: Int
    /// The code they entered themselves, if any; only the first one counts.
    var invitedBy: String?
    /// When they entered it, in unix milliseconds by the server's clock.
    var invitedAt: Double? = nil
    var friendPriceAt: Int
    var freeAt: Int
    /// May ask for an offer code that sells Izzy Pro at the friend price.
    var friendOffer: Bool
    /// May ask for an offer code that gives Izzy Pro.
    var freeOffer: Bool
    /// Offer codes already given to them. Each person is given one of each kind, ever, and App Store
    /// Connect codes expire, so a given code stays theirs after it lapses.
    var friendCode: String?
    var friendCodeExpired = false
    var freeCode: String?
    var freeCodeExpired = false
    /// Whether the free code was asked for to redeem or to give away.
    var freeCodeFor: ReferralOfferPurpose? = nil
    var friendPrices: [String: String]? = nil
    /// TestFlight or App Review: purchases are in the sandbox, where the program hands out no App Store codes.
    var testEnvironment = false

    /// Friends still to buy before the friend price; 0 once it is open.
    var friendsToFriendPrice: Int { friendOffer ? 0 : max(0, friendPriceAt - friends) }
    /// Friends still to buy before Izzy Pro is given; 0 once it is.
    var friendsToFree: Int { freeOffer ? 0 : max(0, freeAt - friends) }
    /// The friend price can still be bought: earned, and the code for it, if given, has not lapsed.
    var canBuyAtFriendPrice: Bool { friendOffer && !friendCodeExpired }
    var invitedDate: Date? { invitedAt.map { Date(timeIntervalSince1970: $0 / 1000) } }
}

/// What a code entry came to.
enum ReferralRedemption: Equatable, Sendable {
    /// The friend price is open.
    case accepted
    /// This Apple Account entered another code before; that one stays.
    case alreadyInvited(String)
    case ownCode
    case unknownCode
    case failed
}

/// Why a free code was asked for: to redeem it, or (by someone who owns Izzy Pro) to give it away.
enum ReferralOfferPurpose: String, Codable, Sendable {
    case yourself = "self"
    case gift
}

/// The two kinds of App Store offer code the program gives out, both on the one Izzy Pro product.
enum ReferralOfferKind: String, Codable, Sendable {
    /// A paid offer: Izzy Pro at the friend price.
    case friend
    /// A free offer: Izzy Pro itself.
    case free
}

enum OfferCodeRedemption {
    /// Izzy's App Store app ID, which the redemption link needs.
    static let appID = "6814155678"
    /// Apple's redemption link: the App Store opens with the code filled in, shows its price and sells
    /// Izzy Pro; the purchase then arrives in the app like any other.
    static func url(code: String) -> URL? {
        guard !code.isEmpty, code.count <= 64, code.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        var components = URLComponents(string: "https://apps.apple.com/redeem")!
        components.queryItems = [.init(name: "ctx", value: "offercodes"), .init(name: "id", value: appID), .init(name: "code", value: code)]
        return components.url
    }
}
