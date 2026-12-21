# Decisions

Why the project is built the way it is. Newest first. Each entry says what
changed, why, what else was possible, and what it costs.

## 2026-12-20: Charts tab (1.3.0)

### The server sends the whole chart set

**What changed.** One endpoint, `/api/charts`, returns every chart for a person
as structured data: the divisional charts, Bhava Chalit, Ashtakavarga and the
degrees. The phone draws it and caches it. Three views need no new numbers, so
the phone recounts them from the birth chart: the Moon chart, the Sun chart and
the Sudarshan Chakra are the same placements counted from a different house.

**Why.** The astrology rules already live on the server beside their tests. If
the phone only draws, there is one source of truth: a rule is fixed once, on
the server, and no released app has its own copy of the arithmetic to go stale.

**Alternatives.** Port the rules to Swift and compute on the phone: instant and
offline from the first launch, but every rule would exist twice and could drift
apart. Or parse the text lines the chat already receives: fastest to build, but
that text carries no degrees and knows only a few chart names.

**Trade-off.** The first load needs a connection. The phone keeps the last chart
set on disk, so after one visit the tab works offline, and without one it shows
the birth chart from the older cache and says the rest needs a connection.

### Planets travel in an overlay that lands where the chart says its labels are

**What changed.** When the chart changes, the real chart hides its labels and a
canvas on top draws each planet moving from its old house to its new one. When
the travel ends the canvas is removed and the chart shows its own labels again.

**Why.** The chart is laid out by SwiftUI stacks, so a label's final position is
only known after layout. The first version recomputed those positions with its
own arithmetic and was a fraction of a pixel off on a 3x screen, which showed as
a small jump when the overlay was removed. Now the chart reports where it placed
each label (an anchor preference) and the overlay lands on exactly those places.
Two tests compare pixels: the first frame equals the chart being left, and the
last frame equals the chart being opened, at 2x and 3x, in three languages.

**Alternatives.** `matchedGeometryEffect` between the two charts: little code,
but it cannot stagger planets, bend their paths or keep labels from crossing
each other. Animating the real labels with offsets: no second drawing path, but
every frame would run layout for the whole chart.

**Trade-off.** The overlay has to draw labels exactly as the chart does, so
there are two drawing paths to keep in step. The pixel tests are what keep them
honest. A travel plays only when the person switches chart themselves, from a
chart that was on screen; loading, changing person or coming back to the screen
shows the chart at rest.

### One function decides how a date is written

**What changed.** `AppLanguage.locale(for:device:)` builds the one locale the
whole app formats with: the language chosen in the app, the region set on the
phone, the Gregorian calendar and Latin digits. Every date goes through it.

**Why.** Language and region are different questions. Someone can read the app
in Hindi on a phone set to the United States, and "3/5/2027" is two different
days depending on who reads it. Taking the language from the app and the order
of day and month from the phone answers both, and fixing the calendar and the
digits keeps chart dates comparable everywhere.

**Alternatives.** Use the device locale as it is: the app's own language choice
would be ignored, and a phone on the Buddhist calendar would show birth years
543 years off. Or hard-code a format per language: wrong for the region half
the time.

**Trade-off.** Numbers follow the region too, so grouping separators differ
between phones. When the region changes while the app is open, the cached
locale is dropped and the screens redraw without losing their place.

### A bad optional entry is dropped; required fields stay strict

**What changed.** The third dasha level arrives as an optional list inside each
sub-period. Each entry is decoded on its own, and one that does not decode is
left out. A sub-period missing its own lord or dates still fails as before.

**Why.** Swift's synthesized decoding is all or nothing: one malformed entry in
an optional, decorative list failed the whole timeline, so the Life tab showed
an error because of data it could have done without.

**Alternatives.** Make every field optional: nothing would ever fail, and the
screen would be full of checks for missing data that is never really missing.
Or validate on the server only: correct, but the app in people's hands would
still break on the day the server got it wrong.

**Trade-off.** A dropped entry is silent, so a server bug in that list shows up
as a shorter list, not as an error. The line is drawn by what the screen needs:
strict where it cannot draw without the value, lenient where it can.

### The sky on any date, rounded to the hour

**What changed.** The transit screen asks the server for the sky at a chosen
moment and lays it over the birth chart. The moment is rounded to the hour and
cached on the server and on the phone.

**Why.** Planet positions barely move within an hour at the precision a chart
shows, so rounding turns an unbounded set of requests into at most twenty-four
per day per person, and makes yesterday's sky a cache hit.

**Alternatives.** Compute the sky on the phone: it would need the ephemeris and
a second copy of the rules. Or send the exact instant: every request would be
unique and nothing could be cached.

**Trade-off.** The Moon moves about half a degree in an hour, so its degree can
be that far off within the hour. While a new day loads or the phone is offline,
the screen keeps the last sky and says which day it is for.

### A built-in avatar is uploaded like a photo

**What changed.** Sign-up offers twelve portrait avatars, and a profile needs a
photo or an avatar. Choosing an avatar turns the bundled image into a JPEG and
sends it through the same upload a photo takes.

**Why.** The server already stores one picture per person and every screen
already shows it. Reusing that path meant no server change, so the feature works
against production as it is, and the website, the phone and the admin all show
the avatar without knowing avatars exist.

**Alternatives.** Send the avatar's name and let each client look the picture
up: nothing is stored twice, but every client needs the list, and the version
of the app already on people's phones would show nothing. Or enforce "a picture
is required" on the server: that version sends no picture at sign-up, so the
server would refuse every sign-up from it.

**Trade-off.** Each account stores its own copy of a 30 KB image. The rule
lives in the new app and the website, not on the server, so an old app can
still create a profile without a picture; the one-time step at launch is what
catches those accounts later.

### Saving a picture sends the stored profile back untouched

**What changed.** The "Choose your picture" step saves with the stored details
read at the moment Save is tapped, the same way the profile editor's photo
button does. It does not rebuild the profile from a form.

**Why.** The first version reused the sign-up form's save. The form was filled
when the screen appeared, before the chart had loaded, and "birth time unknown"
is only known once it has. So a person who had said they did not know their
birth time would have been saved as knowing it, and the server would have
recomputed their chart with a rising sign they never had. Review caught it
before any build.

**Alternatives.** A server route that changes only the picture: the right
long-term shape, but it has to be deployed before the app that calls it. Or
keep the form and fix its timing: it would still rewrite names and dates on
every save for no reason.

**Trade-off.** The step can only add a picture. A person whose stored name is
empty is not shown the step, because the server would refuse the save; they see
the small reminder on Today and fix their profile in the editor.

### The phone never refuses a name the server accepts

**What changed.** The sign-up form's name check is a port of the server's rule,
with a table of seventy invented names whose expected answers come from the
server's own code.

**Why.** The first version of the phone's rule was written separately and had
drifted within a day: it refused curly apostrophes, which the iPhone keyboard
types by default, and refused words like "Null" as a last name. A person the
phone refuses has no way round it; a person the phone lets through wrongly is
still stopped by the server.

**Alternatives.** Check only on the server and show its message: one rule, but
the person finds out after filling the whole form. Or share one rule file
between the two: the phone is Swift and the server TypeScript.

**Trade-off.** Two copies of one rule, kept honest by the table. The one known
difference is in the safe direction: the phone allows a hidden joiner inside
Latin text and the server then refuses it.
