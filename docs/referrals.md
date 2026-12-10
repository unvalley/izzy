# Invitations: friends bring friends, and Izzy Pro gets cheaper

Every Izzy user has an invitation code. A friend who enters it can buy Izzy Pro at the friend price.
When friends who entered a learner's code buy Izzy Pro, that learner is offered the friend price too
(1 friend), and then Izzy Pro itself (3 friends). Apple sells and delivers all of it: the friend price
and the free Pro are App Store Connect **offer codes on the one Izzy Pro non-consumable**, redeemed in
the App Store. No second product, no own unlock mechanism, no web payment.

## Why it is built this way

Research of 11 December 2026 (sources at the end):

- Since 29 October 2025, App Store Connect offer codes work for non-consumables, as a **Paid Offer**
  (a lower price per storefront) or a **Free Offer**, redeemable on iOS 16.3+. One-time-use codes come
  in batches of 500–25,000 and expire within six months; each customer redeems one code per offer.
- Selling a second, cheaper product chosen by an in-app referral code "might draw scrutiny" under
  3.1.1; offer codes are the path Apple provides. Rewarding an invited person for installing or
  registering was rejected under 3.2.2 (2021). So the invited friend gets a *price* (a paid offer used
  at purchase), and the inviter is rewarded only for friends' *purchases*, never for installs.
- Language apps that run referral programs either move the purchase to the web (Speak, Calm,
  トド英語) or grant time on their own accounts (Duolingo, Busuu). Izzy has neither accounts nor web
  billing; offer codes plus the App Store's own account identifier are what fit.
- Apple tells the app which *offer* a purchase used, not which code, so the server, not the redemption,
  decides who is credited.

## How it works

```
Inviter                        izzy.unvalley.me (Worker + D1)                 Friend
───────                        ──────────────────────────────                 ──────
opens Invite friends ──POST /r/me {AppTransaction}──▶ makes code K7Q2M9XP
sends https://izzy.unvalley.me/i/K7Q2M9XP ────────────────────────────────▶ invitation page
                                                                             gets Izzy, taps "Open in Izzy"
                                                                             (izzy://invite/K7Q2M9XP) or
                                                                             types/pastes the code
                               ◀──POST /r/redeem {AppTransaction, code}───── records friend → code
                               ◀──POST /r/offer {kind: friend}────────────── gives one friend offer code
                                                                             App Store redeem sheet (paid offer)
                               ◀──POST /r/purchased {AppTransaction, Transaction}── counts once, for K7Q2M9XP
1 friend bought: friend price for the inviter (POST /r/offer {kind: friend})
3 friends bought: Izzy Pro (POST /r/offer {kind: free}); an owner gets a code to give away instead
                               ◀──POST /r/notifications (App Store)───────── a refunded purchase stops counting
```

- **Identity.** A person is their Apple Account for Izzy: `AppTransaction.appTransactionId`, the same on
  every device and after a reinstall, back-deployed to iOS 16. The Worker checks Apple's signature
  (`landing/worker/apple.js`: x5c chain pinned to Apple Root CA - G3 by its SHA-256, Apple's marker
  extensions on the intermediate and leaf, validity at the signing date, ES256) and stores only keyed
  hashes (`REFERRAL_SECRET`). TestFlight (Sandbox) and App Store (Production) accounts never meet.
- **Rules** (`landing/worker/referral.js`): a code cannot be one's own; one code per Apple Account,
  ever; a purchase counts only for Izzy Pro, by the invited account (the transaction's
  `appTransactionId` must match), unrefunded, made after the code was entered, and each purchase once.
  `FRIEND_PRICE_AT = 1`, `FREE_AT = 3`.
- **Refunds.** App Store Server Notifications V2 arrive at `POST /r/notifications`. `REFUND` and
  `REVOKE` for Izzy Pro put the purchase's keyed hash in `refunds`, and it stops counting for the
  inviter; `REFUND_REVERSED` takes it out. Being kept apart from `referrals`, a refund that arrives
  before the purchase is reported still holds. A code already given for a friend count is not taken back.
- **Offer codes** are loaded into D1 ahead of time and given out when asked for, closest expiry first
  among those with two weeks left. Each person is given **one of each kind, ever**: whether a code was
  redeemed is known only to Apple, so a lapsed code is not replaced (the app says it has expired), or a
  free code could be redeemed and then claimed again after its expiry date. A free code asked for by
  someone who already owns Izzy Pro is marked `gift` and offered to share; one asked for to redeem is
  marked `self`. With none left, the app says codes are being prepared.
- **TestFlight and App Review** buy in the sandbox. The loaded codes are App Store codes, so the Worker
  gives none there (`POST /r/offer` answers `403 test-environment`) and the app opens Apple's own offer
  code sheet instead (`offerCodeRedemption`). The regular purchase stays on the purchase screen in every
  case, beside the trial and beside the friend price.
- **The app** (`Izzy/Core/Referral.swift`, `Izzy/Services/ReferralCenter.swift`,
  `Izzy/Views/InviteView.swift`) reads `GET /r/config` at launch, which carries no identifier, and shows
  nothing about invitations until it says `enabled`. The signed AppTransaction is sent only when the
  learner opens Invite friends, enters a code, asks for an offer code, opens the purchase screen after
  having joined, or buys Pro after entering a code (only a purchase made after the code was entered is
  sent, once). Redemption opens
  `https://apps.apple.com/redeem?ctx=offercodes&id=6814155678&code=…`; the purchase then arrives through
  `Transaction.updates` as the ordinary Izzy Pro product, so `PurchaseStore` needed no change.
- **Where it appears.** Settings → Invite friends (in place of Share Izzy while the program is on); the
  purchase screen offers the friend price when it is open, with the regular price beside it, and
  otherwise links to Invite friends;
  an `izzy://invite/CODE` link opens Invite friends with the code filled in.
- **Analytics** adds `invite_opened` (`from`), `invite_shared`, `invite_redeemed` (`result`), and
  `pro_purchase_started` with `offer: friend`. The Worker's event list already accepts them.

## Turning it on

The app ships with the program off: nothing changes for anyone until the Worker has its secret. Offer
codes can be made only once the app is Ready for Distribution and Izzy Pro is approved.

1. **App Store Connect → Izzy Pro → Offer Codes**
   - Offer 1, reference name `Friend price`: **Paid Offer**, Japan ¥1,200 (or the price you choose),
     eligibility: all customers (new, and existing in both windows). Generate one-time-use codes (start
     with 500), expiry up to six months, and download the file.
   - Offer 2, reference name `Invite reward`: **Free Offer**, same eligibility, one-time-use codes
     (500), download the file.
2. **D1**: create the tables and load the codes (from `landing/`):
   ```
   npx wrangler d1 execute izzy-events --remote --file worker/schema.sql
   node scripts/offer_codes.mjs ~/Downloads/<friend file> --kind friend --expires <YYYY-MM-DD> > friend.sql
   node scripts/offer_codes.mjs ~/Downloads/<reward file> --kind free --expires <YYYY-MM-DD> > free.sql
   npx wrangler d1 execute izzy-events --remote --file friend.sql
   npx wrangler d1 execute izzy-events --remote --file free.sql
   ```
3. **App Store Connect → Izzy → App Information → App Store Server Notifications**: set both the
   Production and the Sandbox URL to `https://izzy.unvalley.me/r/notifications`, Version 2. Send a test
   notification from App Store Connect; the Worker answers 200.
4. **Worker secrets and settings**: `npx wrangler secret put REFERRAL_SECRET` (a long random value;
   changing it later resets every code), and set `FRIEND_PRICES` to the paid offer's price in each
   storefront, keyed as StoreKit names storefronts, such as `{"JPN":"¥1,200","USA":"$7.99"}`
   (Settings → Variables, or `vars` in `wrangler.jsonc`). The app shows the figure for the learner's own
   storefront and none where there is no entry; the invitation page shows the Japanese one in Japanese.
5. `npm run deploy`. From the next launch the app shows Invite friends.
6. Before codes run out or expire, make more and load them; `SELECT kind, COUNT(*) FROM offer_codes
   WHERE account IS NULL GROUP BY kind` shows what is left.

## App Review notes (draft)

> Izzy has an invitation program. Each user can share an invitation code. A friend who enters it is
> given a one-time App Store offer code for the Izzy Pro in-app purchase at a lower price ("Friend
> price" paid offer). When friends who entered a user's code buy Izzy Pro, that user is offered the same
> friend price, and after three such purchases receives a one-time offer code for Izzy Pro ("Invite
> reward" free offer). Nothing is given for installing or opening the app. All purchases and offer
> codes go through the App Store. In the App Store version, the app opens Apple's offer code
> redemption with the code filled in; in the review build (sandbox) it presents Apple's in-app offer
> code sheet instead, and the regular Izzy Pro purchase is always available beside it. To see it:
> Settings → Invite friends.

## Privacy

The privacy policy (`AppStore/web/privacy.html`, in-app `PrivacyView`) describes the flow. App Privacy
answers to add in App Store Connect when the program is turned on (for the account holder to confirm):
**Identifiers → User ID** (the app transaction ID) and **Purchases → Purchase History** (the Izzy Pro
transaction of a learner who entered a code, and Apple's refund notices for Izzy Pro), both for App
Functionality, not used for tracking.

## Sources

- Offer codes for one-time purchases (29 Oct 2025): https://developer.apple.com/news/?id=gf6mgrs6
- Create offer codes for in-app purchases: https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/create-offer-codes-for-in-app-purchases
- Supporting offer codes in your app: https://developer.apple.com/documentation/storekit/supporting-offer-codes-in-your-app
- `appTransactionID`: https://developer.apple.com/documentation/storekit/apptransaction/apptransactionid
- App Store Server Notifications V2 (`REFUND`, `REVOKE`, `REFUND_REVERSED`): https://developer.apple.com/documentation/appstoreservernotifications/notificationtype
- App Store Server API changelog (`appTransactionId` on transactions, 2025-10-29): https://developer.apple.com/documentation/appstoreserverapi/app-store-server-api-changelog
- Apple Root CA - G3 fingerprint: https://support.apple.com/en-am/121672
- App Review Guidelines (3.1.1, 3.2.2, 5.6.3): https://developer.apple.com/app-store/review/guidelines/
- 2021 rejection of a rewarded invitee: https://developer.apple.com/forums/thread/674832
- Second product vs offer codes: https://community.revenuecat.com/tips-discussion-56/is-a-referral-system-that-unlocks-discounted-iap-offerings-not-direct-premium-access-allowed-under-app-store-guidelines-7680
- Referral terms: Speak https://help.speak.com/en/articles/8103224-referral-program-terms, Babbel https://www.babbel.com/legal/refer-a-friend-global, Busuu https://www.busuu.com/en/referral-terms-and-conditions, トド英語 https://note.com/todoschool/n/n5699311f7e7f
