import Foundation
import Observation
import StoreKit

@MainActor @Observable final class PurchaseStore {
    private(set) var product: Product?
    /// The ¥0 time-limited trial, present only once it is set up in App Store Connect.
    private(set) var trialProduct: Product?
    private(set) var hasFullAccess = false
    /// When this Apple Account's trial ends or ended; nil until a trial is started.
    private(set) var trialEnds: Date?
    /// Pro is open because of the trial, not a purchase.
    private(set) var isTrialing = false
    /// What the App Store said last: on an earlier launch until this one's answer arrives.
    private var record = ProRecord()
    /// Buying waits for the first answer about this Apple Account, but not for long.
    private(set) var isChecking = true
    /// The account has been read since launch, so whether its trial was used is known.
    private var hasChecked = false
    @ObservationIgnored private let defaults: UserDefaults
    static let recordKey = "pro.record"
    /// UI tests start from what StoreKit says and leave nothing for the next launch.
    @ObservationIgnored private var remembers = true
    private(set) var isLoading = false
    /// The request the App Store is answering, so that the button that made it can show it.
    private(set) var request: Request?
    var isBusy: Bool { request != nil }
    private(set) var notice: Notice?
    @ObservationIgnored private var updates: Task<Void, Never>?
    /// Closes the trial at its end while the app is open; a later launch or foreground refresh also would.
    @ObservationIgnored private var trialExpiry: Task<Void, Never>?
    private var refreshVersion = 0
    private var started = false
    private var testAccess = false
    /// How long buying waits for the first answer.
    private static let checkLimit = Duration.seconds(5)
    #if DEBUG
    /// Debug builds only: a Settings toggle unlocks Pro on this device while the local StoreKit
    /// test service is unavailable. Release builds never read this key.
    private static let debugUnlockKey = "debug.unlockPro"
    private(set) var debugUnlocked = false
    #endif

    enum Request { case trial, purchase, restore }
    enum Notice: Equatable { case unavailable, failed, pending, cancelled, restored, nothingToRestore, unverified }

    /// Bought Pro, as opposed to trying it; debug and UI-test unlocks count as bought.
    var isPurchased: Bool { hasFullAccess && !isTrialing }
    /// What Pro's ticket says about this access; nil on the free plan.
    var ticket: ProTicket? {
        if isPurchased { return .owned(since: record.purchase?.on, paid: record.purchase?.paid) }
        if isTrialing, let starts = record.trialStarted, let trialEnds { return .trial(starts: starts, ends: trialEnds) }
        return nil
    }
    /// The trial is offered once per Apple Account, never beside a purchase.
    var canStartTrial: Bool { trialProduct != nil && trialEnds == nil && !hasFullAccess && hasChecked }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        // Only the legacy UI suite uses this. App Store builds cannot unlock with arguments.
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--ui-tests"), !args.contains("--free-access"), !args.contains("--store-tests") {
            testAccess = true
            hasFullAccess = true
            isChecking = false
        }
        if args.contains("--ui-tests") { remembers = false; return }
        debugUnlocked = defaults.bool(forKey: Self.debugUnlockKey)
        #endif
        apply(ProRecord(saved: defaults.data(forKey: Self.recordKey)))
    }

    #if DEBUG
    func setDebugUnlocked(_ unlocked: Bool) {
        debugUnlocked = unlocked
        defaults.set(unlocked, forKey: Self.debugUnlockKey)
        apply(record)
    }
    #endif

    func start() async {
        guard !started else { return }
        started = true
        guard !testAccess else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled else { return }
                await self?.receive(result)
            }
        }
        // The App Store can take minutes to read an account it has not seen on this device. Buying does not wait that
        // long: a second purchase of the same thing is free, and Apple's sheet says so. The trial does wait, because
        // only the account tells whether it was used.
        let limit = Task { [weak self] in
            try? await Task.sleep(for: Self.checkLimit)
            if !Task.isCancelled { self?.isChecking = false }
        }
        async let products: Void = loadProduct()
        await refresh()
        limit.cancel()
        for await result in Transaction.unfinished { await receive(result) }
        await products
    }

    /// Returns the purchase this pass found, even when a newer refresh superseded it and applied its own.
    /// A trial is not a purchase, so restoring one reports nothing to restore.
    @discardableResult func refresh(now: Date = .now) async -> Bool {
        guard !testAccess else { return hasFullAccess }
        refreshVersion += 1
        let version = refreshVersion
        var found = ProRecord()
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result { note(transaction, in: &found) }
        }
        guard version == refreshVersion else { return found.purchase != nil }
        hasChecked = true
        confirm(found, now: now)
        return found.purchase != nil
    }

    /// Adds what one verified transaction says to a record; one that was taken back says nothing.
    private func note(_ transaction: Transaction, in record: inout ProRecord) {
        if valid(transaction) {
            record.purchase = .init(on: transaction.purchaseDate,
                                    paid: ProTicket.paid(transaction.price, currencyCode: transaction.currency?.identifier))
        }
        if transaction.productID == AccessPolicy.trialProductID, transaction.revocationDate == nil {
            record.trialStarted = transaction.purchaseDate
        }
    }

    /// An answer from the App Store: it takes effect now and is remembered for the next launch.
    private func confirm(_ record: ProRecord, now: Date = .now) {
        apply(record, now: now)
        if remembers { defaults.set(record.saved, forKey: Self.recordKey) }
        isChecking = false
    }

    private func apply(_ record: ProRecord, now: Date = .now) {
        self.record = record
        trialEnds = record.trialEnds
        isTrialing = record.isTrialing(at: now)
        hasFullAccess = record.opensPro(at: now)
        #if DEBUG
        if debugUnlocked { hasFullAccess = true }
        #endif
        scheduleTrialExpiry(now: now)
        // A restore or verification message from before access arrived no longer applies.
        if hasFullAccess, notice == .nothingToRestore || notice == .unverified { notice = nil }
    }

    func loadProduct() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let products = try await Product.products(for: [AccessPolicy.productID, AccessPolicy.trialProductID])
            product = products.first { $0.id == AccessPolicy.productID && $0.type == .nonConsumable }
            trialProduct = products.first { $0.id == AccessPolicy.trialProductID && $0.type == .nonConsumable }
            if product == nil { notice = .unavailable }
            else if notice == .unavailable { notice = nil }
        } catch { notice = .unavailable }
    }

    /// Buying stays open during the trial: that is when most people decide.
    func purchase() async {
        guard !isBusy, !isChecking, !isPurchased else { return }
        guard let product else { notice = .unavailable; return }
        request = .purchase
        notice = nil
        defer { request = nil }
        Analytics.shared.record(.proPurchaseStarted, isTrialing ? ["during": "trial"] : [:])
        do {
            switch try await product.purchase() {
            case .success(let result):
                await receive(result)
                // `receive` is where a purchase becomes access; anything else is an outcome to count.
                Analytics.shared.record(isPurchased ? .proPurchased : .proPurchaseFailed,
                                        isPurchased ? [:] : ["reason": "unverified"])
            case .pending:
                notice = .pending
                Analytics.shared.record(.proPurchaseFailed, ["reason": "pending"])
            case .userCancelled:
                notice = .cancelled
                Analytics.shared.record(.proPurchaseFailed, ["reason": "cancelled"])
            @unknown default:
                notice = .failed
                Analytics.shared.record(.proPurchaseFailed, ["reason": "unknown"])
            }
        } catch {
            notice = .failed
            Analytics.shared.record(.proPurchaseFailed, ["reason": "error"])
        }
        Analytics.shared.flush()
    }

    /// Starts the one free trial. The purchase sheet Apple shows says ¥0; the screen that offers this
    /// has already said how long it lasts, what closes when it ends, and that nothing is charged.
    func startTrial() async {
        guard !isBusy, canStartTrial, let trialProduct else { return }
        request = .trial
        notice = nil
        defer { request = nil }
        do {
            switch try await trialProduct.purchase() {
            case .success(let result):
                await receive(result)
                if isTrialing { Analytics.shared.record(.proTrialStarted) }
            case .pending: notice = .pending
            case .userCancelled: notice = .cancelled
            @unknown default: notice = .failed
            }
        } catch { notice = .failed }
        Analytics.shared.flush()
    }

    func restore() async {
        guard !isBusy else { return }
        request = .restore
        notice = nil
        defer { request = nil }
        do {
            // Explicit user action only: sync may present Apple account authentication.
            try await AppStore.sync()
            let restored = await refresh()
            notice = restored ? .restored : .nothingToRestore
            if restored { Analytics.shared.record(.proRestored) }
        } catch StoreKitError.userCancelled {
            notice = nil
        } catch { notice = .failed }
    }

    private func valid(_ transaction: Transaction) -> Bool {
        transaction.productID == AccessPolicy.productID && transaction.productType == .nonConsumable && transaction.revocationDate == nil && !transaction.isUpgraded
    }
    private static func redeemedWithOfferCode(_ transaction: Transaction) -> Bool {
        if #available(iOS 17.2, *) { return transaction.offer?.type == .code }
        return transaction.offerType == .code
    }
    private func scheduleTrialExpiry(now: Date) {
        trialExpiry?.cancel()
        guard isTrialing, let trialEnds else { return }
        let wait = trialEnds.timeIntervalSince(now)
        trialExpiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }
    private func receive(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { notice = .unverified; return }
        guard transaction.productID == AccessPolicy.productID || transaction.productID == AccessPolicy.trialProductID else { return }
        // What the App Store just verified opens at once. Reading the whole account again can take much longer.
        var record = record
        note(transaction, in: &record)
        if record != self.record { confirm(record) }
        await refresh()
        if hasFullAccess { notice = nil }
        // An offer code redeemed in the App Store (the friend price, an invitation reward) arrives here, never through `purchase()`.
        if transaction.productID == AccessPolicy.productID, Self.redeemedWithOfferCode(transaction), isPurchased {
            Analytics.shared.record(.proPurchased, ["offer": "code"])
        }
        // Entitlement is delivered (or revoked) before acknowledging the transaction.
        await transaction.finish()
    }
    deinit {
        updates?.cancel()
        trialExpiry?.cancel()
    }

    func allows(_ phrase: Phrase) -> Bool { AccessPolicy.allows(phrase, purchased: hasFullAccess) }
}
