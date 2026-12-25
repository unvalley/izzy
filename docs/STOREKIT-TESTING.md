# StoreKit verification — 25 December 2026

The three transaction tests in `IzzyStoreTests` still cannot run from the command line on iOS 26.5: each stops at
its own precondition with `SKInternalErrorDomain Code=3` before any purchase is attempted. What they would show was
seen by hand instead, in the app, against Xcode's local store. Apple's sheet says “For testing purposes only. You
will not be charged” there, and the price is the one in `Configuration/Izzy.storekit`.

The local store works without Xcode on a simulator made for it (`xcrun simctl create`), once the simulator has the
configuration file:

1. Boot the simulator, install the app and open it once. StoreKit then has a `Documents/Persistence/Octane` folder in
   the app group `group.com.apple.storekit`, under `data/Containers/Shared/AppGroup` of that simulator.
2. Copy `Configuration/Izzy.storekit` to `me.unvalley.izzy/Configuration.storekit` in that folder (the copy used here
   also had its `appName` set to `Izzy`).
3. Open the app again with `--ui-tests --reset-ui-tests --free-access --store-tests`.

To be on the free plan again, close the app and delete the rows of `octane_transaction` and `new_octane_transaction`
in the store's database (`Documents/Persistence/store.db` in the system container `com.apple.ASOctaneSupportXPCService`)
and of `iap_receipts_v2` and `iap_receipts_properties_v2` in `Library/Caches/storeUser.db` of the same app group.
Clearing only one of the two leaves the app with Pro. Do this only on a simulator of your own.

Without the file a simulator asks Apple's sandbox, which returns the real product; do not buy there.

| Seen by hand on an iPhone SE, iOS 26.5, Japanese | Result |
| --- | --- |
| Pro bought from a locked search result, from the introduction and from the save limit | The ticket prints and stays; the button goes on to the expression's page or to Home; what was being saved is saved |
| Pro bought from the purchase screen that a finished day opened, with a background and a font tried on | The ticket and Home wear both; the button goes on to the first card of the pile in Explore, and rating it puts it on the back of the ticket |
| The trial started from the introduction and from a phrase's page | The pass appears, the page stays where it was, Pro is open |
| Pro restored from Settings and from the purchase screen | Restored after a purchase; “nothing to restore” without one |
| Pro restored while the first check of the account was still running, in a copy of the app that slows that check to two minutes | The ticket prints with the background tried on, says that the purchase was restored, and has its button |
| The purchase screen with the phrase collection missing from the app | It opens with the price and the looks, without the cards |
| The app opened again after a purchase | Pro's background from the first frame |

Not seen: Ask to Buy, a refund in the running app, a purchase in Apple's sandbox or on a real device.

---

# StoreKit verification — 13 September 2026

The production app uses verified StoreKit 2 entitlements. The historical
investigation below used the payment implementation from **1.0.0 (7)**. The
current working tree includes later localization and App Review preparation; it
must not be described as identical to an uploaded build. No payment bypass or
fixed price was added. Local Xcode StoreKit transactions do not prove
TestFlight or production behavior.

## App Review preparation retest

On 13 September, the two transaction tests were rerun serially on iPhone 17 Pro
(iOS 26.5). Both failed at the test-configuration precondition in approximately
1.2 seconds total: `SKInternalErrorDomain Code=3` prevented applying configuration
and verifying `disableDialogs`. No purchase was attempted. Evidence:
`.build/app-review-readiness/StoreKit.xcresult` and `storekit.log`.

The session helper now verifies dialog suppression before returning a session.
This makes the existing environment failure explicit; it does not skip tests or
turn a failed transaction check into a pass. Purchase, restore, refund and
pending approval still require a working StoreKit environment and final-device
Sandbox verification.

## Current evidence

| Boundary | Result | Evidence |
| --- | --- | --- |
| Native ¥900 product and Japanese/English purchase screens | Passed | `.build/BrandRelease/Purchase-IDE-Warmed.xcresult`; `AppStore/review-assets/` |
| Local Xcode payment confirmation and unlocked app | Observed inside a later failing test | `.build/BrandRelease/Purchase-UI-Transaction.xcresult` |
| Purchased access after app termination/relaunch | Observed inside that same failing test | The unlocked assertion after relaunch passed before the restore assertion |
| Restore completion notice | Not verified; UI test failed waiting for the notice | `purchase-ui-transaction.log`, experimental test line 210 |
| Host purchase/restore/refund and Ask to Buy | Not verified | `StoreKit-IDE-Warmed.xcresult` interrupted; `StoreKit-IDE-Direct.xcresult` failed/cancelled |
| Physical-device TestFlight/sandbox transaction, refund and offline purchase state | Not verified | Requires the processed build installed on a test device |

The current iPad simulator contains the local test purchase. Clear it in Xcode's
StoreKit transaction manager before another fresh-purchase scenario. Do not
interpret that simulator entitlement as a production purchase.

## Product loading workaround observed here

Initial CLI runs returned no Product. StoreKitTest configuration changes logged
`SKInternalErrorDomain Code=3`; simulator logs showed a sandbox product request.
The same production app successfully loaded the local configured product after
this sequence:

1. Open `Izzy.xcodeproj` in Xcode.
2. Select **IzzyStore** and **Verve Store iPad 13**. Confirm the destination in the
   toolbar; Xcode's AppleScript active-destination getter was unreliable here.
3. Run the app and wait for it to appear, then Stop. The successful IDE action
   was `97597-1` on simulator `B63A7AF0-8225-4EEE-A305-0A038CCBE547`.
4. Run the focused screenshot test on that same simulator:

```sh
xcodebuild -project Izzy.xcodeproj -scheme IzzyStore \
  -destination 'platform=iOS Simulator,id=B63A7AF0-8225-4EEE-A305-0A038CCBE547' \
  -derivedDataPath .build/BrandRelease/DerivedData \
  -resultBundlePath /tmp/Izzy-Purchase-Capture-NEW.xcresult \
  -parallel-testing-enabled NO \
  -only-testing:IzzyUITests/IzzyUITests/testNativePurchaseReviewScreenshots test
```

Choose a new result-bundle path for each run. This test expects an unpurchased
local product. It does not complete a transaction. The successful run's images
are untouched captures of the native Product price and purchase view.

The warmup resolved **product loading**, not all StoreKitTest operations. The
successful UI log still includes configuration mutation errors. Do not claim
that setting/resetting storefronts or clearing transactions succeeded merely
because those void APIs returned.

## Transaction investigation

The existing `IzzyStoreTests/PurchaseStoreTests.swift` has two integration
scenarios: purchase/new-store-instance/restore/refund and Ask to Buy approval.
After warmup, CLI execution still could not configure dialog suppression and
waited on an Xcode payment sheet. It was explicitly interrupted, with logs and
result preserved. A temporary IDE scheme selected only these tests; direct IDE
execution did not prove them either. Its result is copied to
`.build/BrandRelease/StoreKit-IDE-Direct.xcresult`; the temporary scheme was
removed from the project and retained with the evidence.

A separate exploratory UI test confirmed only a payment sheet labeled **Xcode**,
then tapped Purchase, asserted `purchaseUnlocked`, terminated/relaunched the app
and asserted purchased access again. It failed waiting 10 seconds for the restore notice. The failure hierarchy still
showed purchased access, a processing indicator and a disabled Restore button;
no error notice was shown. This timeout does not establish the cause.
The exact experimental source is retained as
`.build/BrandRelease/Purchase-UI-Transaction-Test.swift`; it was removed from the
regular UI suite because its fresh-purchase precondition cannot currently be
reset reliably in this environment. Its result is retained as failure evidence,
not counted as a passing test.

The remaining transaction behavior needs verification in a working test
environment. These observations do not justify changing the app's entitlement
logic to trust unverified transactions or adding a Release test unlock.
