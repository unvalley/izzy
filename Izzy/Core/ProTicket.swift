import Foundation

/// What Izzy Pro's ticket says. The facts come from the transaction Apple signed, so the ticket reads the
/// same after a reinstall or on another device.
enum ProTicket: Equatable, Sendable {
    /// Bought: since when, and the amount the App Store recorded, already formatted. Either is nil when the
    /// App Store holds no record of it, and the ticket leaves that line out.
    case owned(since: Date?, paid: String?)
    /// The free trial's pass.
    case trial(starts: Date, ends: Date)

    /// How many of the pass's day marks are filled: a day counts from its first moment, so the first is
    /// filled as the trial starts and every one is filled during the last day.
    static func daysBegun(starts: Date, ends: Date, now: Date, days: Int = AccessPolicy.trialDays) -> Int {
        guard now >= starts else { return 0 }
        guard now < ends else { return days }
        return min(days, Int(now.timeIntervalSince(starts) / 86_400) + 1)
    }

    /// An amount as the App Store recorded it; nothing for a free transaction, where there is no payment to show.
    static func paid(_ price: Decimal?, currencyCode: String?, locale: Locale = .autoupdatingCurrent) -> String? {
        guard let price, price > 0, let currencyCode else { return nil }
        return price.formatted(.currency(code: currencyCode).locale(locale))
    }
}
