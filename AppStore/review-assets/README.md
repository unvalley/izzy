# In-App Purchase review images

| Product | Upload | English alternative |
| --- | --- | --- |
| `me.unvalley.izzy.pro.lifetime` | [purchase-ja.png](purchase-ja.png) | [purchase-en.png](purchase-en.png) |
| `me.unvalley.izzy.pro.trial` | [trial-ja.png](trial-ja.png) | [trial-en.png](trial-en.png) |

All four are unmodified, opaque 1320 × 2868 iPhone captures of the native purchase
screen in app `6814155678`, taken on 26 December 2026 from the current source.
They show the learner's next Pro cards and the backgrounds and fonts to try on. The
table that sets the free plan beside Pro, what stays free and restore purchases follow
further down the page.

- `purchase-*` is the screen as it is until the trial product exists in App Store
  Connect: the localized ¥1,900 button with “one-time purchase, no subscription” under it.
- `trial-*` is the screen once StoreKit returns the trial: its button, its terms, and
  buying for ¥1,900 below them. It is for the trial product's own review:
  [pro-conversion.md](../../docs/pro-conversion.md#setting-up-the-trial-in-app-store-connect).

Each product takes one App Review Screenshot, so the English images are alternatives,
not further uploads.

The price was supplied by Apple's local StoreKit configuration
(`Configuration/Izzy.storekit`, the ¥1,900 early-release price). No price was
painted into the screenshot or hardcoded into the app. The passing results
`.build/shots/PurchasePhone.xcresult` and `.build/shots/TrialPhone.xcresult` verify the
native Product button and both language views; `manifest.json` records hashes and provenance. This is not
evidence of a production or TestFlight transaction.

`xcodebuild` does not apply a scheme's StoreKit configuration to the app under
test, so `Product.products(for:)` returns nothing and the screen offers to reload
the price. Xcode's Run action installs the configuration into the simulator's
StoreKit test store, which is what the earlier runs relied on. Installing the
repository's file there directly, without the trial product, has the same effect and
needs no Xcode session:

```sh
DEVICE=24928272-6458-4EA9-9058-07C5EC1C73A2   # Izzy Store iPhone 17 Pro Max
OCTANE=$(find ~/Library/Developer/CoreSimulator/Devices/$DEVICE \
  -path "*Documents/Persistence/Octane" -maxdepth 12)
mkdir -p "$OCTANE/me.unvalley.izzy"
python3 -c 'import json,sys; c=json.load(open("Configuration/Izzy.storekit")); c["appName"]="Izzy"; c["products"]=[p for p in c["products"] if not p["productID"].endswith(".trial")]; json.dump(c,open(sys.argv[1],"w"),indent=2,ensure_ascii=False)' \
  "$OCTANE/me.unvalley.izzy/Configuration.storekit"
xcodebuild -project Izzy.xcodeproj -scheme IzzyStore \
  -destination "platform=iOS Simulator,id=$DEVICE" \
  -derivedDataPath .build/shots/StoreDerivedData \
  -resultBundlePath .build/shots/PurchasePhone.xcresult \
  -parallel-testing-enabled NO \
  -only-testing:IzzyUITests/IzzyUITests/testNativePurchaseReviewScreenshots test
```

For the trial images, leave out the `c["products"]=…` part so the trial stays in the file,
open the app once so StoreKit reads it, then run the test: the first launch after the
file changes still shows the products from before. The test accepts either screen, so look
at the images.

The price in that file is the repository's own, so what the screenshot shows is still
StoreKit's formatting of the configured ¥1,900. Set the status bar first, as for the
[store images](../screenshots/README.md).

Apple accepts a supported app screenshot size for the IAP review image:
[In-App Purchase information](https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/in-app-purchase-information).
These images are prepared locally and have not been saved to App Store Connect.
