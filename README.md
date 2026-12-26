# Izzy

A native SwiftUI app for the gap between knowing a phrasal verb or idiom and being able to use it in conversation.

Previously named Verve, then vow. The Bundle ID, purchase product ID, App Store
SKU and learning-data location moved to `izzy` with the name, so this build is a
separate application from anything distributed earlier; see
[the rename record](docs/RENAME.md) for what that breaks. The latest TestFlight
upload is 1.0.0 (31), 21 October 2026. See [distribution status](AppStore/TESTFLIGHT.md)
for processing and installation verification boundaries, and
[store readiness](AppStore/READINESS.md) for what is left before the public release.

Historical verification documents record the original checkout and local
artifacts. Those build products and private signing material are not in this repository.

**iOS 17 or later · Swift 6 · no API key**

## Open and run

Open `Izzy.xcodeproj`, select the **Izzy** scheme and an iPhone simulator, then Run. The generated project is included; XcodeGen is only needed if you change `project.yml` or add a file.

For your iPhone, choose your own development team in Signing & Capabilities, select your device, and Run. Device installation requires your signing identity; no distribution certificate is included. The **IzzyWidget** extension needs the `group.me.unvalley.izzy` App Group on both targets; with automatic signing Xcode registers it for your team the first time you build. Without it the app still runs and the widget shows its empty state.

```sh
# Regenerate the project after changing its manifest.
xcodegen generate

# Fast core tests on macOS, without booting a simulator.
swift test --scratch-path .build/SwiftPackage --jobs 2

# Full application and UI tests. Replace the ID with your available simulator.
xcodebuild -project Izzy.xcodeproj -scheme Izzy \
  -destination 'platform=iOS Simulator,id=YOUR-SIMULATOR-ID' \
  -derivedDataPath .build -parallel-testing-enabled NO -jobs 2 \
  CODE_SIGNING_ALLOWED=NO test
```

## Try it

Three tabs: **Home**, **Phrases** and **Settings**. Stats opens from the flame at the top left of Home, Practice from the waveform at the top right.

1. **First launch.** Four pages: phrases, spaced reviews, an optional [level check](docs/pro-conversion.md) of eight questions, and Izzy Pro as a pile of cards to swipe and turn over (its ticket, for someone who already has it). **Get started** never buys anything. Then choose **5, 10, 20 or any number from 1 to 50 new expressions per day**; **Decide later** keeps five. A fresh install explains phrases in Japanese on a Japanese device and in Easy English elsewhere.
2. **Home.** **Today's learning** holds the reviews that are due and the rest of the day's new expressions; **Explore** pages through the whole collection. Swipe or use the arrows; listen, save, or open the meaning and examples from the info button, and tap the phrase for its details. Rate with **Again / Hard / Good / Easy**, each showing its next interval. Meaning recall uses its own SM-2-derived schedule. The progress count opens today's plan, where the daily goal is changed. See [daily learning](docs/daily-learning.md) and [spaced reviews](docs/spaced-reviews.md).
3. **A finished day** ends with a picture of its phrases to share and one next step: a review reminder, or on the free plan one Pro expression, face down, to turn over. See [where Pro is offered](docs/pro-conversion.md).
4. **Practice** lists questions, each with the phrase to use and an answer example that stays blurred until tapped. Say your answer first, then compare. It is self-assessed; the app has no recording or speech recognition.
5. **Phrases** has four collections: **All**, **Phrasal verbs**, **Idioms** and **Saved**, with search that leads with the expressions beginning with what was typed and also finds alternative forms such as **drop in** for **drop by**. The filter narrows by level and groups by verb; the sort offers **A–Z**, **Z–A**, **Unpracticed first** and **Review date**, which follow Home's reviews. The two icons in the title bar open [core images](docs/CORE-IMAGES.md) and [continuous listening](docs/CONTINUOUS-LISTENING.md).
6. **Settings** chooses which phrases and levels Home teaches, the explanation language, how difficulty is shown, the reading voice, [reminders](docs/review-reminders.md), and how it looks: theme, background, phrase font and accent colour.
7. **Izzy Pro** is something to use before it is something to buy: seven of your own next Pro cards, and every background and font to try on. A purchase prints a ticket that stays in Settings. The references and reasons are in [DESIGN.md](DESIGN.md). In a Debug build, Settings → Developer prints a ticket or a trial pass without a purchase.

**Stats** shows the current and best streak, a month whose tiles fill with how much was practised each day (tap a day for what it held) and the next review. One completed review qualifies a day; repeated practice counts once. Yesterday's streak remains current until today ends. Counts use the device's current calendar and time zone, so travel can change day grouping. See [Stats](docs/stats.md) for the counting rules.

**Widgets.** *Streak*, small and medium, is a bold lowercase `i` that reports where today stands by how it stands: leaning in while you practise, thrown into a bounce when today's deck is empty, leaning off balance once the evening comes with the day still untouched, and toppled in grey once the streak has ended. *Expression*, small, medium and Lock Screen, shows one expression to review with its meaning, drawn from what is closest to its next review. Both change without the app running and open Home. See [the widgets](docs/widget.md).

The interface is in Japanese and English and follows the iOS app language; how phrases are explained is a separate choice in Settings. Translations live in `Izzy/Resources/Localizable.xcstrings`.

## The collection

**3,548 expressions**: 1,553 phrasal-verb lessons and 1,995 idioms, bundled for offline use. Customer copy says 3,000+ so that it stays true as the collection grows. The phrasal verbs are 80 original meaning-specific lessons, 534 additions from a supplied 601-row CSV and 939 later lessons; the 67 overlapping CSV rows appear under **More usage** in their existing phrase details. Every expression has a Japanese and an easy-English explanation, a usage pattern and note, a difficulty estimate and, except for the CSV rows, a dictionary reference. Every example ships with an authored Japanese meaning; nothing is translated on the device. The CSV was supplied by the user, not independently dictionary-verified. See [the import record](docs/COLLECTION-IMPORT.md), [the idiom collection](docs/IDIOMS.md) and [the latest expansion](docs/CATALOG-3548.md).

**Easy English** leads with a one-to-three-word gloss (look into → investigate, break the ice → ease the tension) before the plain-English explanation; Japanese explanations are short enough to stand alone. Glosses are authored in `scripts/data/glosses.json`, applied by `scripts/create_catalog.py`, and validated to exist for every lesson.

**Difficulty** is an editorial A1–C1 estimate. Settings → Difficulty display can add IELTS, TOEFL iBT (1–6) or EIKEN CSE references. These are learning estimates, not official exam ratings or score predictions; see [the rubric and sources](docs/phrase-difficulty.md).

**Pronunciation.** Home shows each phrase's American IPA (bring up → /brɪŋ ʌp/, get across → /ɡet əˈkrɔːs/). `scripts/build_pronunciations.py` writes `scripts/data/pronunciations.json` from the CMU Pronouncing Dictionary ([licence](scripts/data/cmudict-LICENSE.txt), shown in **Settings → Licenses**) and `scripts/data/pronunciation-overrides.json`, which holds missing words and the reading for words such as close, live and wind in each phrase. Stress is marked only inside words of two or more syllables, and function words take their weak form except at the end of a phrase (look forward to → /lʊk ˈfɔːrwɚd tuː/). After adding lessons, run `scripts/create_catalog.py`, then `scripts/build_pronunciations.py`, then `scripts/create_catalog.py` again; `scripts/test_collection.py` checks that every lesson has one.

**Audio** uses the English voices installed on the device, preferring Premium, then Enhanced, then Standard. See [example meanings and speech](docs/EXAMPLE-AUDIO.md).

**Core images** are 36 consistent diagrams for prepositions and particles, linked from the phrases that use them. Compare pairs such as **in / into** or **out / off**, and scrub the movement slider to inspect a path. These are memory cues; the full phrase and example still determine the intended sense.

## Design and learning

The brand direction is **Make English your own. / 英語を、自分の言葉に。** Paper and graphite surfaces, serif phrase typography, a plain Figtree wordmark and quiet landscape backgrounds connect the app, website and store images. Native navigation, Dynamic Type, semantic colours and Reduce Motion remain part of the interface.

- [Design system](docs/DESIGN-SYSTEM.md): tokens and components
- [Design brief](DESIGN.md): outside references and what each one decided
- [Brand direction](Brand/STRATEGY.md) and [artwork](Brand/README.md)

The learning loop draws on retrieval practice, spaced practice and meaning-specific vocabulary instruction. Exact timings are product choices. The app does not claim to measure fluency, diagnose a learning problem, or assess pronunciation.

- [Research and design decisions](docs/RESEARCH.md)
- [Verification and remaining boundaries](docs/VERIFICATION.md)
- [Dictionary link checks](docs/dictionary-links.json)

## Project layout

- `Izzy/Core`: curriculum models, schedulers, queues, access policy and local persistence; shared by the app, the widget and the package tests.
- `Izzy/Views`: the SwiftUI screens, with their tokens and shared components.
- `Izzy/Services`: speech and continuous listening, StoreKit, reminders, usage analytics and the widget bridge.
- `IzzyWidget`: the two widgets.
- `Izzy/Resources/phrases.json`: the generated curriculum. Edit the sources in `scripts/data`, not this file.
- `scripts/create_catalog.py`: regenerates original lessons and merges the supplied CSV.
- `scripts/data/phrasal_verbs_complete_550.csv`: preserved source file; regeneration never depends on Downloads.
- `scripts/import_collection.py`: normalization, stable IDs, cloze generation, and import manifest.
- `scripts/test_collection.py`: checks all source rows, aliases, separated particles, inflections, and ID rules.
- `scripts/build_brand.mjs`: icon and web identity exports from the approved vector.
- `landing`: the website, support and privacy pages, and the Worker that receives usage events.
- `IzzyTests`, `IzzyStoreTests`, `IzzyUITests`: core invariants, StoreKit transactions and user flows.

## Data

Review history, settings, saved phrases, and notes live in `Application Support/Izzy/learning.json` in the app sandbox. Writes are atomic. Unreadable or unknown-schema files are preserved. There is no account, and learning data never leaves the device.

The app posts a closed list of anonymous usage events to a Worker on `izzy.unvalley.me`; Settings → Usage data turns it off. What is and is not sent, and how to read it, is under [Measurement](AppStore/README.md#measurement).

## App Store and one-time purchase

Izzy is a free download with one non-consumable purchase, **Izzy Pro**: ¥1,900 at launch, ¥2,400 standard, in Japan. The free plan holds 50 fixed phrasal verbs and 50 fixed idioms with their reviews, speaking practice, every core image, two backgrounds, two phrase fonts, and up to 10 saved phrases and 10 notes. Pro opens the whole collection, every background and font, and unlimited saving and notes. StoreKit provides the displayed price, verified entitlements, restoration and transaction updates.

See [App Store preparation](AppStore/README.md) for the listing, review notes, support and privacy drafts, signing commands and external submission requirements. Support: studio@unvalley.me.

Use scheme **IzzyStore** for local StoreKit integration tests and **Izzy** for the production app. Local StoreKit success, signed export and App Store acceptance are separate validation boundaries; see [readiness](AppStore/READINESS.md) for current evidence.
