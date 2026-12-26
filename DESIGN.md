# Izzy design brief

Izzy's tokens and components are in [docs/DESIGN-SYSTEM.md](docs/DESIGN-SYSTEM.md). This file records the
outside references behind a direction and what each one decided, so a later change starts from the same
place. Take principles and structure from a reference; its images, words, marks and look stay with it.

## Izzy Pro: choosing it, paying for it, having it (2026-12-25)

An app flow. Three decisions were open:

1. What can someone do on the purchase screen before paying?
2. What happens at the moment of paying?
3. What is left afterwards, once the button is gone?

Before this, the screen answered them with a comparison table, a price button and a “Purchased” label.

### References

Read on 2026-12-25. “Read” means taken from the site's own HTML, CSS or scripts; “watched” means seen
only as a published clip, so its type and sizes are unverified and none are quoted.

| Reference | Role | How | What it settled |
| --- | --- | --- | --- |
| [Interface Craft](https://www.interfacecraft.dev) by Josh Puckett | A shipping product sold as one payment | Read | The product lies on the table as cards; the claim is one line under it |
| [Receipt Printer Checkout](https://recent.design/i/lbvxhdy-receipt-printer-checkout) by @dqnamo | The moment of paying | Watched | Paying makes a thing: paper feeds out of a slot, in steps, and says what was bought |
| [Personal Lab ID Card](https://recent.design/i/1guxmyz-personal-lab-id-card) for [Morfe](https://www.morfe.computer) by @anishfn | What is left afterwards | Read and watched | A ticket carrying the picture its owner chose; it tilts, turns over and is worth keeping |
| [CapWords](https://recent.design/i/98038g8-capwords) | A shipping vocabulary app | Watched | Words are objects to collect on a quiet page; the count is of things, not of points |

Looked at and left out: [Tash's pack opening](https://recent.design/i/762nav7-tash-partner-pack-opening)
(hold to open, Rare and Epic tiers). Chance and rarity are how a game of luck sells; Izzy says exactly
what the money buys.

### What was read

**Interface Craft.** Signifier 400 at 50/50 with −1.25 px tracking for the title, 28/30 on cards, over
system-ui 18/26. Ink `#1C1917`, secondary `#79716B`, white page, cards in `#E54F10`, `#F6EBD9`, `#00A1F1`,
`#53F399` and `#211F1E`. Cards are 228 × 288 and 266 × 317 with a 16 px radius, each turned a few degrees
(5° on the one measured) and overlapping. Sections are parted by a 72 × 1.5 px rule at 10% black. The one
button is a 48 px ink pill with 24 px sides. *It works because the contrast is between loose, solid cards
and an almost empty page: the thing for sale is the only object on it.*

**Morfe.** A 90 × 60 mm card with a 1.5 mm radius; the painting takes 65.6% of the width and the stub the
rest, with 3.3 mm margins. Geist, Inter Tight and Geist Mono. Movement is short springs (stiffness 380,
damping 26) and `cubic-bezier(.23, 1, .32, 1)`. *It works because the picture is the owner's choice and the
stub is a fact about them, so no two cards are the same.*

### Decisions

**Type.** New York for the phrase, the title and the ticket's name; SF for everything read or pressed, with
monospaced digits for the figures. The phrase and the title change with the font being tried on. Signifier and
Geist are not used: New York already gives the same serif-over-grotesque contrast, ships with iOS and is the
voice phrases have everywhere else in Izzy.

**Colour.** Izzy's neutrals only: paper `#FAFAFA` / `#141414`, ink `#202020` / `#F2F2F2`, secondary `#686868` /
`#A5A5A5`, surface `#F0F0F0` / `#252525`, and one added for this, card `#FFFFFF` / `#1E1E1E`, for anything that
can be picked up: it has to stand off a photograph and off paper alike. The colour on these screens is the
landscape's. The learner's accent marks the stamp and what is chosen.

**Spacing and shape.** The four-point scale (4, 8, 12, 16, 24, 32) and the three radii (12, 18, 24). Cards and
the ticket use 24; the strip's thumbnails 12.

**1. Choosing: a stage, not a table.** The top of the screen is the landscape with seven of the learner's
own next Pro cards on it, the tapped phrase first, phrasal verbs and idioms by turns. A card is swiped to
the back of the pile, turned over for its meaning and an example, and heard. Under it a strip tries on every
background and every font, and the stage wears the choice at once. *Someone who has used the thing for a
minute knows whether they want it; a table only tells them what it is called.* The comparison and every fact
it held stay below the fold.

**2. Paying: an ordinary button.** The price is in the button, pinned to the bottom and one tap from the first
look, with Apple's own sheet after it. How the last request ended is written beside the buttons that made it.
Nothing counts down, nothing has to be held or slid, and no toggle hides the terms. *Delight
belongs to the part that costs nothing to get wrong.*

**3. The moment: a ticket is printed.** The shop gives way to Home's landscape, a slot opens across it and a
ticket rises out of it in six steps: the look that was tried on, at full strength, then the stub with what the
ticket holds, the day, and the amount the App Store recorded. It is stamped PAID IN FULL. Across the picture is
an expression that says what the ticket is, set in the learner's font and explained under it like any other
entry: *all yours* for Pro, *on the house* for the trial. The look is now Home's, and one button goes on: to the
page of the expression that was tapped, or to today's cards, or with those done to the first card from the pile.
*The receipt is the only part of a payment people keep, so it is the part to make well. And someone who has just
paid gets something to do with it, never a page that says the day is over.*

**4. Having it: the ticket stays.** Settings starts with the ticket at the size of a stamp, which opens the
ticket itself for as long as Pro is owned. It tilts under a finger and turns over to what has been learned with
it. The free trial has one of its own, a seven-day pass with a mark for each day used. Someone who sets up a new
iPhone and already has either finds it on the introduction's last page, where the pile would be.

**On the free plan: one more card.** A finished day ends with one card face down, a Pro landscape printed on its
back inside a white border, another one each day. Turned over, it is a Pro expression at the learner's level,
with its meaning, an example and its sound. It is a sample, so it joins no review queue, and it can be put off
for a week. *The end of a finished day is when someone wants one more.*

**Everywhere else: cards, not padlocks.** The introduction's last page holds the same pile, already playable. A
locked phrase or list is a few cards lying loose with the phrase, or the size of the collection, on the front
one. *A padlock says no; a card shows what is on the other side.*

**A limit: the free way round first.** When the free plan's saved phrases are full, a message says so and names
both ways on: remove one, or Izzy Pro. The phrase that was being saved is saved as Pro arrives. *Someone who
pressed Save wanted the phrase kept, not a shop.*

**The level check: the same paper.** A card per level is filed over the landscape, each with an expression that
belongs there. The answers are printed on them, and the recommended cards slide out of the file. *What a level
is gets shown, not explained.*

**Where print is too small to read.** Cards and tickets are drawn at one size, so at accessibility text sizes the
same facts follow as text, in reading order. The purchase buttons then come right after the headline and scroll
with the page: terms someone has to read cannot be squeezed into a pinned bar. An iPhone SE gives up margins and
the mark over a finished day, never words.

### Motion and feel

| Moment | Motion | Haptic | With Reduce Motion |
| --- | --- | --- | --- |
| Swipe a card to the back | follows the finger, leaves at 14°, the pile steps up on a 0.42 s spring | selection | cross-fade |
| Turn a card or the ticket over | 0.5 s around the vertical axis | light tap | cross-fade |
| The pile lands | after 1.1 s the front card leans 34 pt aside and back, once, unless it is already in use | none | no movement |
| Try on a look | 0.35 s cross-fade of the landscape | selection | the same fade |
| Print the ticket | six steps of 0.16 s, 0.19 s apart | a light tick per step | appears printed |
| Stamp | from 1.5× to size in 0.22 s | one rigid tap | appears stamped |

### Not taken

Interface Craft's colour blocks and card artwork; the printer card, its status lines and the barcode; Morfe's
landscape format, photograph, barcode and pressed wordmark; CapWords' stickers and glow.

### Beside the references (2026-12-25)

Checked on the built screens, on iPhone 17 Pro.

- **Interface Craft.** The same order holds: solid cards on an otherwise quiet page, one line of claim, one ink
  button. Izzy's page has a photograph where that one has white, so the photograph fades into paper before the
  claim begins, and the cards are white rather than coloured so that the phrase stays the loudest thing.
- **Receipt Printer.** Paper still comes out of a slot in steps. There is no printer, no status text and no
  running total: the ticket is a picture first and a receipt second.
- **Morfe.** The picture is the owner's choice and the stub is a fact about them. The proportions differ (portrait,
  58% picture) because the picture here is a phone background, which is portrait already.
- **CapWords.** The count on the back of the ticket is of expressions, in the same serif as the expressions.
