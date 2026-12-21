# Charts tab and the profile prompt — Design Note

**Date:** 2026-12-20
**Status:** Approved in conversation, 2026-12-20

## Why

Astrya computes far more than it shows. The server already works out fifteen
divisional charts (D2 to D60), Ashtakavarga, the full Vimshottari timeline and
the sky on any date, each with tests. A person can see almost none of it: the
iPhone Kundli tab draws the birth chart only, and every other chart appears
only when someone thinks to ask for it in chat.

The user studied Cosmic Insights, the reference app for breadth, and wants
Astrya to show the same range of charts: each one labelled, explained in a
line, and animated in Astrya's own style. Reviews of that app name what to do
differently: its charts are "too small to read" with no zoom, the screens are
"cluttered", it is "not for the layman", and nearly every chart is paid.
Astrya's answer is that every chart is readable, zoomable, explained and free.

The user also wants people who have no profile photo to be told their profile
is incomplete and led to add one.

## Goals

- The iPhone and iPad tab bar reads **Ask, Today, Charts, Life**. Kundli is
  renamed Charts.
- Charts shows three main charts up front and every other chart inside a block
  called **Explore more**.
- Every chart has its name, a one-line explanation of what it is read for, and
  a key for the marks on it.
- Every chart can be zoomed and opened full screen.
- Moving between charts is animated in the app's ink style, and the motion
  teaches something true about the chart.
- A person with no photo sees "Your profile is incomplete" and can add one in
  two taps.

## Non-goals

- The later chart batches listed under "Later batches". They are wanted, and
  they follow this update.
- A signed-in Charts page on the web. The signed-in web app has no kundli
  page today (its Kundli item downloads the PDF; only the public free tool
  draws one). It follows, and the endpoint below is built so that page can use
  it unchanged.
- Teaching the chat about the new charts. `look_up` and its tool definition
  are not touched in this update.
- Charts for saved people. This update shows the account's own charts.
- Connecting people and sharing kundli data between accounts. Next version;
  see the last section.
- Western charts. Everything here is Vedic, as the chart look-ups are.
- Any change to the PDF, the widgets, the chat's drawn charts, or the
  calculation choices the engine already makes (see Testing).

## Anti-goals

- **A dense wall of charts.** If Explore more reads like a settings list of
  forty Sanskrit names, this has failed even if every chart is correct.
- **A chart that is wrong.** One wrong placement costs more trust than a
  missing chart. Nothing ships without a reference check (see Testing).
- **Copying another app's look.** Traditional chart forms are common
  property; Cosmic Insights' styling is not ours to take. Layout references
  come from pictures of the traditional forms, and drawing and motion are
  Astrya's.
- **Gating.** No chart is paid, capped or limited.
- **Motion that decorates.** The signature-motion note's rule stands: a screen
  at rest never changes.

## Constraints

- Ships free; never add caps or gating.
- Every user-facing string in English, Hindi and Gujarati (iOS
  `Localizable.xcstrings`, web `lib/i18n`).
- `main` deploys to production on merge. The endpoint must be additive and
  safe to ship before the app build that uses it; older app builds must be
  unaffected.
- No database migration. Charts are recomputed from the stored birth chart.
- iOS 17+, iPhone and iPad. Reduce Motion and Dynamic Type are honoured.
  Marks on a chart never rely on colour alone.
- Public repository: test data uses invented births only.
- Code identifiers keep the old names (`Sanchara`, `kundli`); only what a
  person reads changes.

## Approaches

How the charts reach the Charts tab.

| | How it works | Trade-off | Decision |
|---|---|---|---|
| **A. The server sends the whole chart set** | One new endpoint returns every chart for a person as structured data. The app draws it and caches it. | The rules stay in one place, beside their tests. The first load needs a connection. | **Chosen** |
| B. Compute on the phone | Port the divisional and Ashtakavarga rules to Swift. | Instant and offline, but every rule exists twice and can drift apart. The later batches would double that work again. | Not chosen |
| C. Reuse the chat's chart text | The tab parses the same text lines the chat draws from. | Fastest, but the format carries no degrees and its header pattern knows only a few chart names. | Not chosen |

A keeps the shape the app already has: the server is the one source of chart
truth and the app is a renderer. Its one cost, the network, is already solved
for the birth chart by `ChartCache`, which this extends.

This was the builder's call, not the user's; the user left the how open.

## Design

### Tab bar

- `Tab.bar` becomes Ask, Today, Charts, Life. The iPad sidebar follows the same
  list. The app already opens on Ask, so the launch tab does not change.
- The tab's title becomes "Charts". Its symbol and tint stay.
- The `kundli` deep link, the Siri intent and anything else that opens the tab
  keep working and land on Charts with the birth chart selected.
- The Today badge for unread alerts moves with Today.

### The Charts tab

```
 Charts                               (photo)
 Lagna card, Moon and Sun rows           as today
 [ Birth D1 ] [ Moon ] [ Navamsa D9 ]
 ┌──────────────────────────────────┐
 │       chart, drawn in ink        │
 │    planets with their degrees    │   pinch to zoom, button for full screen
 └──────────────────────────────────┘
 Navamsa (D9): marriage, the partner,
 and the inner strength of each planet.
 How to read this chart

 Explore more
 ┌──────────────────────────────────┐
 │ Divisional charts      D2 to D60 │
 │ Ashtakavarga                     │
 │ Sudarshan Chakra                 │
 │ Bhava Chalit                     │
 │ Sun chart                        │
 │ Transits on any date             │
 │ Dasha timeline                   │
 └──────────────────────────────────┘

 Planets in this chart                   follows the switch
 Dasha                                   as today
 Matching, sponsor card, footer          as today
 [ Ask ] [ Today ] [ Charts ] [ Life ]
```

- The three main charts are a switch above one chart area. Changing the switch
  changes the chart in place; the screen does not scroll or push.
- Order on iPhone: the Lagna card and the Moon and Sun rows (and the
  time-unknown notice when it applies) stay on top as today; then the switch
  and chart, its explanation, Explore more, the planet table, the dasha block,
  the matching section, the sponsor card and the footer with the PDF export.
  Explore more sits directly under the chart so it is one scroll away. The
  sketch the user approved had it at the bottom; it moved up here because the
  screen has more blocks than that sketch showed.
- The planet table and the house sheet describe the chart the switch is on.
  For Navamsa the table gives each planet's Navamsa sign, house and marks,
  plus the birth degree it comes from, and the house sheet's question names
  the chart ("my 7th house in Navamsa").
- Each Explore more row opens its own screen with the chart, its explanation
  and its key. "Divisional charts" opens a list of the fourteen, each row
  showing its number, name and one-line purpose; picking one opens that chart
  with previous and next to step through them.
- On the wide iPad layout the chart keeps its column and Explore more sits in
  the detail column.
- "Ask about this chart" starts a reading about it, the way a house already
  can. It appears only on charts the chat can already look up: the birth
  chart, the Moon chart, the divisional charts, Ashtakavarga and the dasha.
  Bhava Chalit, Sudarshan, the Sun chart and transits on a chosen date do not
  get the button in this update, because a reading about them would have no
  computed facts behind it.

### The charts in this update

| Where | Chart | Drawn as | Comes from |
|---|---|---|---|
| Main | Birth chart (Lagna, D1) | diamond, with degrees | stored chart |
| Main | Moon chart (Chandra lagna) | diamond, with degrees | the birth chart turned so the Moon's sign is the first house (`chandraLagna()` exists) |
| Main | Navamsa (D9) | diamond | `vargaChart` |
| Explore more | Divisional charts: D2, D3, D4, D7, D10, D12, D16, D20, D24, D27, D30, D40, D45, D60 | diamond | `vargaChart` |
| Explore more | Ashtakavarga: the total (Sarva) and one per planet, Sun to Saturn (Bhinna) | diamond holding points | `ashtakavarga.ts` |
| Explore more | Sudarshan Chakra | three rings of twelve | the birth chart counted from the Lagna, the Moon and the Sun |
| Explore more | Bhava Chalit | diamond, with degrees | new, from the stored Ascendant and Midheaven |
| Explore more | Sun chart (Surya lagna) | diamond, with degrees | the birth chart turned so the Sun's sign is first |
| Explore more | Transits on any date | the birth chart with the day's planets laid over it | `transitChart` |
| Explore more | Dasha timeline | the Life tab | exists; gains the third level |

Notes on individual charts:

- **Divisional charts and degrees.** A divisional chart is a rule that sends
  each slice of a sign to another sign, so a planet in it has a sign but no
  meaningful degree of its own. These charts therefore show the sign
  placement and the marks, and the planet's detail explains the slice in
  words: "Moon at 8°00′ Taurus is in the 3rd of 9 parts of Taurus, which is
  Pisces." The server sends the part number for each planet so the app does
  not re-derive the rule. Charts that are the birth chart seen from another
  point (Moon, Sun, Chalit, transits) show real degrees.
- **Bhava Chalit** uses the Sripati method. The Ascendant is the middle of the
  first house and the Midheaven the middle of the tenth; the two arcs between
  them are each cut in three to give the other middles; each house runs from
  halfway to the previous middle to halfway to the next. Both points are
  already stored (the first and tenth stored cusps), so this needs no
  ephemeris run. The chart marks every planet that sits in a different house
  than in the birth chart, and says so in words ("Mars moves from the 4th to
  the 5th").
- **Sudarshan Chakra.** Inner ring from the Lagna, middle from the Moon, outer
  from the Sun, with each ring's first house at the top. Tapping a spoke shows
  that house read three ways together.
- **Transits.** The birth chart stays still and the chosen moment's planets
  are drawn over it in the second ink. Controls: previous day, next day, a
  date picker and Today. A switch reads the houses from the Lagna or from the
  Moon. Today means the sky now; any other day means noon on that day where
  the person is. The Moon moves about thirteen degrees a day, so the chat's
  fixed noon-UTC sample would put it visibly wrong on this screen. One request
  per moment, rounded to the hour, cached on both sides.
- **Dasha timeline.** The Life tab already is this: the great periods from
  birth with their sub-periods and their own ink. The Explore more row opens
  Life, and Life gains the third level under a sub-period. No second timeline
  is built.

### What a chart is labelled with

- The house's sign number, in the North Indian convention.
- Each planet's short label in the chosen script (the existing English,
  Sanskrit, Hindi, Gujarati picker applies to every chart), drawn exactly as
  the shipped chart draws it: plain semibold type under the sign number. No
  circles, chips, fills or badges on the diagram.
- Degrees are in the planet table under the chart, as today. On the diagram
  they appear only in full screen, where a house has room, for the charts the
  table above marks "with degrees".
- Marks extend the one thing the shipped chart already does, the small lime
  "R" at a label's top trailing corner. That slot is the only place a mark
  sits:
  - retrograde: `R`, lime;
  - exalted: `↑`, lime;
  - debilitated: `↓`, ember;
  - in Bhava Chalit, a planet that changes house: `→`, lime;
  - two marks share the slot side by side, the arrow first (`↑R`).
  The arrows are text arrows in the text face, not icons, and their direction
  carries the meaning, so nothing depends on colour alone.
- Vargottama (same sign as in the birth chart, divisional charts only) is a
  thin lime rule under the label, the label's own width.
- Own sign and combust are not drawn on the diagram. They are written in words
  in the planet table and the house sheet. `derived.ts` and `vargaChart`
  already compute all of these.
- The transit layer (the planets on a chosen day, over the birth chart) is set
  in violet at regular weight on its own row under the birth planets, so it
  differs by weight and place as well as colour.
- Each divisional chart states, as a plain fact under its explanation, how
  exact the birth time has to be: "This chart's Lagna changes if your birth
  time is off by about N minutes." The server already computes N
  (`edgeMinutes`); today it is only told to the model, and nothing shows it to
  a person. It is a fact line on every divisional chart, not a warning that
  appears on some, because for the finer charts N is almost always small.
- "How to read this chart" stays the list it is today (a short symbol in
  lime, the name, a muted gloss) and gains a "Marks" group that lists only the
  marks present on the chart being shown: "R Retrograde, appears to move
  backward", "↑ Exalted, in its strongest sign", "↓ Debilitated, in its weakest
  sign", "→ Changes house", and for vargottama an underlined sample label with
  "Same sign as in your birth chart". It is not a card of tokens.
- When a house holds more planets than fit at the current text size, names
  shorten before they shrink. Zoom is the way to read a crowded house.

### Explanations

Each chart has a title, its traditional name, and one sentence saying what it
is read for, in all three languages. The server's `VARGA_ABOUT` is the
starting point for the divisional lines. The text lives in the app's string
catalogue so it works offline. Drafts go to the user to check before the
build is submitted.

### Data

```
GET /api/charts                       the signed-in person's whole chart set
GET /api/charts/transit?at=<ISO instant>  the planets at that moment
```

Both accept the cookie or the bearer token, like the other routes, and
require a saved profile. The chart set holds:

- a version number for the shape, and whether the birth time is known
- the Vedic birth chart the set was computed from, so everything on the tab
  comes from one snapshot. The app reads this chart straight from Supabase
  today and the cusps are already in that JSON; the Swift model does not
  decode them yet and already uses the name `houses` for something else
- all fifteen divisional charts, each planet with its part number
- Ashtakavarga: the total and the seven per-planet tables
- Bhava Chalit: each house's start, middle and end, and each planet's house

The third dasha level is not in the chart set. The Life tab reads
`/api/timeline`, so each sub-period there gains its third level; that keeps
the dates the Life tab shows and the dates under them from one calculation.

The transit route takes the moment as `at`, an ISO instant. It returns the
planets only (sign, degree, retrograde, nakshatra); the app counts houses
from the birth Lagna or Moon.

The app works out the Moon chart, the Sun chart and the Sudarshan rings
itself, because those are only the birth chart counted from a different
house. Everything that needs a rule comes from the server.

The app stores the last chart set in the App Group next to the birth chart
and draws from it at once, then refreshes quietly. The copy is replaced when
the birth details change. Without a copy and without a connection, the tab
shows the birth chart from the existing cache and says the other charts need
a connection once.

### Motion

All of it is Astrya's own, built on the existing ink and `MotionGate`.

- **First visit:** the Kundli reveal on the birth chart, unchanged.
- **Between diamond charts:** the frame holds still. Each planet travels a
  short inked path from its house in the chart being left to its house in the
  chart being opened, a beat apart. A planet whose house does not change
  stays where it is. A planet that keeps its sign (vargottama) pulses once
  where it lands; it can still change house, because the Lagna changes too.
  This is the point of the animation: a divisional chart is the same nine
  planets, dealt out again. About 0.6s in all.
- **To the Moon or Sun chart:** the ring of sign numbers turns until the
  Moon's or Sun's sign reaches the first house, carrying the planets with it.
- **Sudarshan:** the inner ring inks first, then the middle, then the outer,
  each turning into place. Once per person.
- **Ashtakavarga:** the points count up house by house; the strongest and
  weakest houses are then ringed.
- **Dasha timeline:** the Life tab's own ink, unchanged.
- **Transits:** planets slide between houses as the date changes. No ink.

Drawing-in animations play once per chart per person. Transitions between
charts play every time and stay short. Under Reduce Motion every one of them
becomes a cross-fade. A light haptic marks the settle, as the reveal does now.

The motion above is described in words only. A throwaway browser demo of the
planet-travel transition, like the one made for the hand-drawn reveal, is the
cheap way for the user to see it first. It is offered, not required: the
build does not wait on it unless the user asks for it.

### Zoom

Pinch to zoom up to three times, double-tap to toggle, drag to pan. A button
opens the chart full screen, where it also rotates to landscape on iPad.
House taps keep working at any zoom.

### Without a birth time

As today, the Moon chart is the main chart. The Sun chart, transits read from
the Moon, and the dasha timeline (marked approximate) work. The charts that
need the Lagna (birth chart houses, divisional charts, Ashtakavarga, Bhava
Chalit, Sudarshan) stay listed with the line "Needs your birth time" and a
button to add it. They are not hidden, so people can see what a birth time
would open.

### The profile prompt

Photo upload already works on iPhone (intake and the profile screen) and on
the web (the intake form). What is new is telling people.

- **When:** signed in, intake finished, no photo saved.
- **iPhone:**
  - A card at the top of Today: "Your profile is incomplete. Add a photo so
    your chart feels like yours." **Add photo** opens the profile with the
    picker showing. **Not now** hides the card for 14 days; after a second
    Not now it does not return to Today.
  - A line on the profile screen above the photo, shown until a photo is
    saved. It has no dismiss.
  - A small dot on the photo button in the headers while incomplete.
- **Web:** the same card on the signed-in home page, linking to the profile.
- No push notification and no email for this.
- Completeness is written as a list of items with one item today, the photo,
  so another can be added without redesign. A missing birth time is not
  counted: many people do not know theirs, and the Charts tab already says
  what it would open.

## Later batches

Each needs new calculation, checked against a reference before it is shown.
Proposed order:

1. South Indian chart style, as a switch that applies to every diamond chart.
   Jaimini: the seven karakas, Karakamsha, Arudha padas and the special
   Lagnas.
2. Shadbala and Bhava bala, drawn as strength bars.
3. Sarvatobhadra, Kalachakra and the other chakras.
4. KP, the annual chart (Varshaphal), further dasha systems, and divisional
   charts beyond the classical sixteen.

Explore more is built from a catalogue (an id, a group, a way of drawing, its
strings), so a later chart is a new entry and its data, not a new screen
layout.

## Next version: connecting people

Asked for now, built later, designed on its own. Points to carry into that
design: both people agree before anything is shared; a person chooses what is
shared (the drawn chart, or the birth details behind it) and can take it
back; the saved-people list is the natural place a shared chart lands; and an
app where accounts reach each other needs blocking and reporting for App
Review.

## Testing

- **Server (vitest, beside the source):** Bhava Chalit house spans and the
  planets that change house; divisional part numbers, including degrees on a
  boundary; the chart-set endpoint for auth, for an unknown birth time, and
  for its shape; the transit endpoint's date handling.
- **Reference check.** This is the gate for showing any chart.
  - For two invented births, every chart in the set is compared against an
    independent calculator the builder can run, set to the engine's own
    choices, and the agreed result is frozen as a fixture.
  - The engine's choices stay as they are, because today's readings rest on
    them: Lahiri ayanamsa, the mean node for Rahu, Parashara's Hora for D2,
    the Brihat Jataka tables for Ashtakavarga, and 365.25-day dasha years. A
    difference explained by one of these is written down as Astrya's variant.
    Any other difference is a bug and is fixed.
  - Placements must match exactly; dasha dates within two days.
  - A chart that does not pass is left out of the catalogue and ships later.
    It does not hold the update.
  - Before submission the user looks at their own chart set against a source
    they trust.
- **One fixture for both sides:** the server test writes the chart-set JSON
  that the iOS decoding test reads, so the Swift mirror cannot drift
  unnoticed.
- **iOS (XCTest):** decoding the fixture; the Moon, Sun and Sudarshan
  rotations; every catalogue entry has a title and explanation in all three
  languages; snapshot tests for each way of drawing, including the largest
  text size; draw-once behaviour; the table and house sheet following the
  switch; the profile prompt's show, hide and 14-day rules.

## Calls made in this note

For the user to check. Each was made here, not agreed in conversation.

1. The three main charts are the Birth chart, the Moon chart and Navamsa.
2. Divisional charts show no degrees; the slice is explained in words.
3. Bhava Chalit uses the Sripati method.
4. Transits can be read from the Lagna or from the Moon.
5. Charts that need a birth time are shown as unavailable, not hidden.
6. The web gets the profile card in this update and the Charts page later.
7. The profile card on Today returns once after 14 days, then stops.
8. Only the photo counts toward "incomplete"; a missing birth time does not.
9. The tab title is "Charts" in English. Hindi and Gujarati keep कुंडली and
   કુંડળી, the natural word in both.
10. The order of the later batches.
11. Explore more sits directly under the chart, not at the bottom as first
    sketched.
12. The planet table and the house sheet follow the chart the switch is on.
13. "Ask about this chart" is left off the four charts the chat cannot look
    up yet.
14. The birth-time sensitivity is a fact line on every divisional chart.
15. Today's transits are the sky now; other days are local noon.
16. The Dasha timeline row opens the Life tab, which gains the third level.
17. The reference check keeps the engine's existing choices and lets a
    failing chart ship later.
18. Own sign and combust are written in the planet table and the house
    sheet, not drawn on the diagram.
19. The transit layer is violet at regular weight on its own row.
20. Degrees stay in the table under the chart; the diagram shows them only in
    full screen.

The look of the marks (the superscript slot, the arrows, the rule under a
vargottama label, the key as a list) was shown in a demo and agreed in
conversation on 2026-12-20, after two earlier treatments were turned down for
not looking like the app.

## Left to the builder

- View and file structure in Swift, and the JSON field names.
- Cache details and refresh timing.
- Curves and exact durations, within the lengths given.
- The geometry of the Sudarshan rings and the transit overlay.
- First drafts of the explanations in the three languages.
