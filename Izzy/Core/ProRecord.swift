import Foundation

/// What the App Store last confirmed about Izzy Pro for this Apple Account: a purchase, a trial, or neither.
/// It is remembered on the device, so an owner's app opens as theirs while the App Store is asked again.
struct ProRecord: Codable, Equatable, Sendable {
    /// When Pro was bought and the amount the App Store recorded for it, an offer code's price included.
    struct Purchase: Codable, Equatable, Sendable {
        var on: Date
        var paid: String?
    }

    var purchase: Purchase?
    /// When this Apple Account's trial began, whether or not it is over; nil until one is started.
    var trialStarted: Date?

    var trialEnds: Date? { trialStarted.map { AccessPolicy.trialEnd(startedAt: $0) } }
    /// Pro is open because of the trial, not a purchase.
    func isTrialing(at now: Date) -> Bool { purchase == nil && trialEnds.map { now < $0 } == true }
    func opensPro(at now: Date) -> Bool { purchase != nil || isTrialing(at: now) }
}

extension ProRecord {
    /// As `PurchaseStore` keeps it between launches; nil when there is neither a purchase nor a trial.
    var saved: Data? { self == ProRecord() ? nil : try? JSONEncoder().encode(self) }

    /// Data it cannot read counts as neither.
    init(saved: Data?) {
        self = saved.flatMap { try? JSONDecoder().decode(ProRecord.self, from: $0) } ?? ProRecord()
    }
}
