# Izzy Pro: where it is offered and how

Izzy Pro stays a one-time purchase. This note records where the free plan meets Pro, what each
place says, and the time-limited trial. Every figure on these screens comes from the catalog
(`CatalogFacts`, `AccessPolicy`) or the learner's own reviews (`ProOffer`); none is typed into copy.

## The level check

Onboarding's third page (of four) is an optional level check (`LevelCheck`, `LevelCheckView`): eight
meaning questions, a phrasal verb and an idiom at each level from A2 to C1, easiest first, with four
meanings in the learner's explanation language and a “Not sure” that keeps guesses out of the result.
It recommends the first level with a miss and the one above it (none known at A2 starts at A1; all
known works at B2 and C1), says how many expressions those levels hold and how many are free, and
“Learn at these levels” sets Home's levels. The Pro page that follows speaks of those levels. Skip is
always one tap. Analytics records `level_check` with `step` (finished, allLevels, skipped, abandoned)
and the chosen levels.

One illustration carries it from invitation to result: a card per level, filed over Home's landscape. The
invitation prints a free expression on each; the result prints the answers, and the recommended cards slide
out of the file.

The free idioms keep twenty well-known ones and spread the rest from A2 to C1, so each of those levels has
at least five free expressions (`ProOfferTests`). A1 has none; choosing it on its own shows its Pro
expressions (`libraryLevel` below).

## The moments

At the default five new expressions a day the free plan lasts twenty days, and most people leave a
learning app in its first few. So Home's completion offers one next step from the first finished day,
chosen by `CompletionNextStep` in this order:

1. the end of the free plan, or Pro reviews waiting (free plan only);
2. a review reminder at the next five-minute mark after the day was finished, asked in the app before
   iOS asks (`completionReminder`). Never an earlier minute: reminders fire at the first chosen time on
   or after a review is due, so an earlier one would skip the next day;
3. one card more (`extraCard`, free plan only): a Pro expression at the learner's level, face down.

The extra card has a Pro landscape on its back, another one each day. Turned over, it shows the expression,
its meaning, an example and its sound, and stays face up until midnight. Only then does the way to the rest
appear under it: a button that offers the trial while there is one and Izzy Pro otherwise, and “Not now”.
The card is a sample, so it joins no review queue. `ProOffer.cards` holds thirty, phrasal verbs and idioms by
turns, so a month of finished days brings no card twice.

“Not now” puts the reminder or the extra card off for seven days. A refusal in iOS Settings is not asked
about again. UI tests see the reminder and extra cards only with `--completion-steps`.

| Place (`from` / `place`) | When it appears | What it says |
|---|---|---|
| `extraCard` | Home's completion on the free plan, after the reminder is settled | A Pro expression to turn over and hear, then 3,000+ more like it with Izzy Pro |
| `freeComplete` | Home's completion, once the free plan has introduced every expression Home's filters show | You've learned every free expression; a small pile with the next Pro expression at your levels on top; one button to Pro |
| `proReviewsWaiting` | Home's completion on the free plan when Pro expressions were met before (an ended trial, a refund) | Reviews for *n* Pro expressions are waiting |
| `search` | Phrases search on the free plan | Pro matches listed by name and level under **In Izzy Pro**, not "No matching phrases"; a tap opens Pro led by that phrase |
| `libraryLevel` | A level in the Phrases filter with nothing free in it (A1) | The level's Pro expressions listed by name, as a search lists them, so the list agrees with the count above it |
| `verbGroup` | A verb family on the free plan | *n* more *look* phrases with Izzy Pro |
| `phrase` | A Pro phrase opened from elsewhere | The phrase on a card, on top of a small pile |
| `savedLimit` | Save, on the free plan with ten phrases saved | An alert first: the free plan keeps up to 10, remove one to save this, or save as many as you like with Izzy Pro. **See Izzy Pro** opens the screen, and the phrase is saved as Pro or the trial arrives |
| `noteLimit` | Your sentence on a phrase's page, on the free plan with ten notes | The limit, in the button that opens Izzy Pro |
| `onboarding` | The introduction's last page | A pile of the learner's next Pro cards and one button, the trial while there is one. **Get started** goes on without it |
| `explore`, `home`, `library`, `levels`, `background`, `font`, `settings` | Unchanged | — |

Reviews never stop on the free plan; only new expressions run out. That is why the free plan's end
is shown on Home's completion rather than as an interruption.

Where a list or a page ends in Pro, a few loose cards stand for it (`CardPile`) with the phrase, or the size of
the collection, on the front one.

A lock, a limit and a card all go away as Pro arrives, so none of them presents the purchase screen: it would
close, and its ticket with it. They ask `ProPresenter`, and the tab, sheet or introduction around them presents it
(`presentsPro()`, see [the design system](DESIGN-SYSTEM.md#cards-and-the-ticket-2026-12-25)).

## The purchase screen

The references and the reasons are in [DESIGN.md](../DESIGN.md). The screen is something to use before it is
something to buy:

- **The stage** (`ProStage`): Home's landscape with seven Pro cards on it, the tapped phrase first and then the
  ones Home would introduce at the learner's kind, levels and focus, phrasal verbs and idioms by turns
  (`ProOffer.deck`). A card is swiped to the back of the pile, turned over for its meaning and example, and heard.
- **Try a look** (`LookPicker`): every background and every font, worn by the stage at once, the font by the screen's
  title too. On a small iPhone the page comes down as a look is chosen, so the stage is in view with it on. Nothing
  is saved until Pro or the trial opens; then the look that was tried on becomes Home's.
- The claim (3,000以上 / 3,000+), the learner's free-plan progress (*learned / free total*), any Pro reviews
  waiting, the free/Pro comparison, the one-purchase promises and the free-plan footnote follow below.
- The trial or price button is pinned to the bottom, with the outcome of the last request beside it. While the App
  Store answers, the button that was pressed shows the wait in its own place and the others rest
  (`PurchaseStore.request`).
- At accessibility text sizes the cards, which are held at one size, give way to a list of the next three
  expressions with their meanings (`purchaseNextUp`), and the look is tried on in a panel above its tiles. The
  buttons follow the headline and scroll with the page instead of being pinned, because the trial's terms alone
  can fill a small screen, and the comparison gives each plan its own line. VoiceOver reads the comparison a row
  at a time at every size.

## The ticket

When Pro is bought or the trial starts, the screen gives way to Home's landscape and prints a ticket
(`ProTicketPage`): the learner's landscape with *all yours* (Pro) or *on the house* (the trial) across it, and a
stub with what the App Store recorded. A purchase shows the day and the amount and is stamped PAID IN FULL; the
trial shows its start, its end and a mark for each day begun. One button goes on: to the page of the expression
that led here, or to today's cards on Home. Pro is often bought at the end of a finished day, when there are no
cards left; Home then opens Explore on the first card from the pile (`openLearning(orElse:)`). Bought from the
introduction, it ends the introduction too.

- `PurchaseStore.ticket` is made from the verified transaction (`ProTicket`), so a ticket never says more than
  the App Store did. The friend price shows as what was paid; a code that made Pro free leaves the amount out, and
  Pro unlocked for UI tests or by the Developer switch has neither line.
- Settings starts with the ticket at the size of a stamp for as long as Pro is owned, and it opens the ticket.
  It tilts under a finger, and turned over it lists the Pro expressions learned so far, newest first.
- The introduction's last page shows the ticket, or the trial's pass, to someone who already has one: a new iPhone,
  or a reinstall.
- After a restore the words under the ticket start with “購入を復元しました。” / “Your purchase has been restored.”
- With Reduce Motion the ticket appears printed. At accessibility text sizes its facts follow as text.
- To look at it without paying, a Debug build has **Print a Pro ticket** and **Print a trial pass** under
  Settings → Developer.

## What the App Store said last

`ProRecord` keeps the last confirmed purchase or trial on the device (`pro.record` in user defaults): the dates and
the amount the ticket prints. An owner's app opens as theirs, with its background and font, before the App Store
has answered again; every answer replaces it, so a refund closes Pro at the next one.

Buying waits for the first answer about the account, but no longer than five seconds (`PurchaseStore.checkLimit`):
buying the same thing twice is free, and Apple's sheet says so. The trial is offered only once the account has been
read, because only the account tells whether it was used. A verified transaction opens Pro at once, before the
whole account is read again.

## Invitations and the friend price

While the invitation program is on (`docs/referrals.md`), the purchase screen offers the friend price
to a learner who entered an invitation code or whose friends bought Pro: first when there is no trial
to offer, and below the trial otherwise. The regular price is always beside it. For everyone else the
screen links to Invite friends. The friend price is an App Store
offer code on the same Izzy Pro product, so access, restoring and the trial work as they do here.

## The 7-day trial

App Review Guideline 3.1.1 lets an app without subscriptions offer a time-based trial as a ¥0
non-consumable named “XX-day Trial”. Izzy's is `me.unvalley.izzy.pro.trial` (`AccessPolicy.trialProductID`).

- It appears only when StoreKit returns that product, so builds behave exactly as before until it
  exists in App Store Connect. The local `Configuration/Izzy.storekit` includes it for testing.
- Access runs `AccessPolicy.trialDays` from the Apple-signed purchase date, so reinstalling or
  restoring on another device never extends it, and owning it means one trial per Apple Account.
- Before it starts, the screen states the length, that the learner returns to the free plan with
  its expression count, that nothing is charged, and the one-time price that keeps Pro (3.1.1).
- Buying stays available during the trial. `PurchaseStore.isPurchased` separates a purchase from
  the trial; `hasFullAccess` covers both. A restore that finds only a trial reports nothing to restore.
- When it ends, Pro expressions met during it keep their history; their reviews resume with Pro.

Analytics adds `pro_trial_started`, and `pro_screen_opened` carries `offer: trial` when the trial is
on offer. The worker's event list in `landing/worker/index.js` must be deployed before builds send it.

## Trial-ending notice

For learners who turned review reminders on, one local notice at their reminder time on the day before
the trial ends says that it ends and that buying keeps the reviews for what they learned. It never asks
for notification permission, is removed when the trial is bought or over, and opens Izzy Pro when tapped
(`ReviewReminderCenter.updateTrialNotice`, `AccessPolicy.trialNotice`).

## Rating prompt

After the last card of the day, Home asks for an App Store rating when the streak is at least 3 days,
at least 15 expressions have been met, and 120 days have passed since the last ask (`RatingPrompt`).
iOS limits the sheet to three times a year on its own. UI tests never see it.

## Setting up the trial in App Store Connect

1. In-App Purchases → Non-Consumable, Product ID `me.unvalley.izzy.pro.trial`,
   reference name `Izzy Pro 7-day Trial`, price ¥0 (Free), Japan, Family Sharing off.
2. Display names: ja `7日間の無料体験`, en-US `7-day Trial`. Descriptions as in `Configuration/Izzy.storekit`.
3. Review screenshot: the purchase screen with the trial button and its terms,
   `AppStore/review-assets/trial-ja.png`.
4. Review notes: “Izzy Pro 7-day Trial is a free non-consumable that unlocks Pro for 7 days from its
   purchase date, as Guideline 3.1.1 describes. The terms are shown under the button before it starts.
   Nothing is charged when it ends; the app returns to the free plan.”
5. Submit it with the build that ships this code.
