# Decisions

Why the project is built the way it is. Newest first. Each entry says what
changed, why, what else was possible, and what it costs.

## 2026-12-29: asking one person to complete their profile

**What changed.** On a person's page the admin can fill in a note that names
what they are missing, in English, Hindi or Gujarati, and edit it before
sending. Someone with no birth details at all gets an email instead.

**Why.** Without birth details the app opens on the setup form, so a note in
Alerts would never be read. The channel follows what the person can reach.

**Alternatives.** Reminding everyone automatically. The app already asks for a
photo by itself; a person writing to a person should stay a choice.

**Trade-off.** The admin picks the language by hand. The email is in English
only, like the other account emails, and can be sent more than once.

## 2026-12-29: asking one person for an App Store review

**What changed.** The admin's message box can fill in a review request in
English, Hindi or Gujarati, with the App Store link and a feedback address. It
can be edited before sending. It goes to the person's Alerts without a
notification.

**Why.** Apple does not allow notifications for promotion or custom rating
prompts. A quiet note with a link does not interrupt anyone. The server decides
from the link in the text, so an edited or hand-written request is quiet too.

**Alternatives.** A pop-up the admin can trigger: seen more, but it is the
custom prompt Apple rejects. The app already shows Apple's own rating sheet.

**Trade-off.** Fewer people will see it, and Apple never says who left a review.
Everyone gets the same wording and nothing is offered for a review.

## 2026-12-29: messages from the team go to Alerts, not into the chat

**What changed.** From a person's page or one of their chats, an admin can
write them a note. It lands in their Alerts on the web and iPhone, with a
notification, always titled "From the Astrya team".

**Why.** The chat only knows two speakers, the person and the AI. A note stored
there would look like a reading, and the model would later read it back as its
own words. Alerts already reach both apps, so this needed no database change
and no app update. The notification writer skips these notes when it looks at
what a person was sent before.

**Alternatives.** A third speaker in the chat: the best place for a two-way
conversation, but it needs a migration and a new iPhone build. Email: works for
people who left, but is easy to miss.

**Trade-off.** It is one-way. The iPhone app also shows its usual "Ask Astrya
about this" button under the note, which asks the AI, not the team.

## 2026-12-29: the admin draws a chat with the app's own component

**What changed.** An admin opening a chat sees formatted answers, drawn charts
and the "In simple words" box, in the app's colours, instead of raw text. The
answer component moved out of `Chat.tsx` so both screens use it.

**Why.** A copy made for the admin would drift from the real one, and then the
admin would be checking something nobody sees.

**Trade-off.** It matches the website. The iPhone draws the same parts natively,
so spacing and type differ there. Match cards are never stored, so they are
missing from old chats.

## 2026-12-29: sort people by how complete their profile is

**What changed.** The user list sorts by most or least complete and says what is
missing: picture, first name, last name, birth place, birth time.

**Why.** Each part counts the same, so "4 of 5" can be checked by eye. Ties keep
the usual order, newest active first.

**Alternatives.** Weights, since birth time matters most to a chart. More
accurate, but a score of 72 would need explaining.

## 2026-12-29: tap a picture in the admin to see it full screen

**What changed.** On a person's page and at the top of a chat, tapping the
profile picture opens it full screen. A tap, the Close button or Esc closes it.

**Why.** An 84 px picture is too small to look at properly.

**Alternatives.** A photo viewer library, for one picture with no zooming or
swiping. The browser's own `<dialog>` already keeps keyboard focus inside,
handles Esc and sits above everything.

**Trade-off.** In lists a tap still opens the person, because the whole row is
a link and a button cannot sit inside one. The picture is one tap further away.

## 2026-12-29: profile pictures in the web admin

**What changed.** The admin's lists, user page and transcripts show each
person's first name, last name and profile picture. Without a picture, or when
it fails to load, they show initials.

**Why.** Initials made people hard to tell apart. A picture is only loaded from
the project's own storage: a person can write their own picture address, and an
outside one would make the admin's browser contact a stranger's server.

**Alternatives.** Load any https address, which is simpler but leaks the
admin's visit. Or copy every picture through our server, which is safe but adds
cost for small files that are already public.

**Trade-off.** Only the profile picture is shown. The app has no photo gallery
and never receives a person's other photos, so there is nothing more to show.

## 2026-12-22: The What's new page became a timeline

**What changed.** `/changelog` is drawn as one line from the first website to
the newest version. Each version has a one-line headline above its notes.
1.3.0 is shown now that it is live, 1.0 is dated November (the App Store says
5 November, not October), and 1.1.1 is left out because it only changed the
store pictures. `CHANGELOG.md` opens with a table of every app version.

**Why.** A list says what changed; the line also shows how the app grew, which
is what a new visitor wants to know.

**Alternatives.** A separate story page (it would repeat the changelog and go
stale on its own). Building it from git history (no upkeep, but it reads like
notes for developers).

**English only.** The notes were in three languages at first. Translating each
release was work nobody needed, so the page has English and no language switch.

**Tradeoffs.** Hindi and Gujarati readers get an English page here, and
someone has to decide whether a version is worth showing.

## 2026-12-21: A public What's new page, one entry per App Store version

**What changed.** The website has `/changelog`, which lists every App Store
version of the iPhone and iPad app, newest first, in English, Hindi and
Gujarati. The notes live in `lib/releases.ts` as typed data. A version is
written there when it goes to App Review and appears on the page only once it
has a release month.

**Why.** The App Store shows only the latest "What's New", and `CHANGELOG.md`
is written for developers: it mixes web and app work and talks about costs and
internals. People deciding whether to update wanted one plain page per version.

**Alternatives.** Rendering `CHANGELOG.md` (the wrong audience, and it has no
per-version sections for the app). Fetching the notes live from App Store
Connect (needs the API key on the server and a slow call on every visit, for
text that changes a few times a month).

**Tradeoffs.** One more file to update per release, by hand. A test checks
every version has all three languages and that the months run newest first, so
a missing translation fails CI instead of showing a blank section.

## 2026-12-21: Drawn sky marks and one-word tab titles (iPhone)

**What changed.** The four tabs each had three stacked lines: a small label, a
title and a grey sentence. Each now opens on one bold word (Today, Ask,
Charts, Life) beside a drawn mark: sun, moon, Jupiter, Saturn, placed
identically on each tab (navigation bar hidden, the screen's buttons and the
picture on the right of the title). The grey sentence was dropped; the tab
bar's VoiceOver hint still says what each tab is for. The tab bar uses the same
marks; the chosen tab is lit in its colour (a glowing outline, not a solid
fill) and the others are dimmed and greyed, so the choice reads by light as
well as hue. The nine grahas got marks in one style (thick
outline, flat fill, stripes, crater dots), shown beside each name in the
planet table. Tapping the picture on You opens the full picture sheet (photo
or one of the twelve avatars) instead of the photo library alone.

**Why.** The headers repeated what the tab bar already says and pushed content
down. The avatars could only be reached through Edit birth details.

**How the marks are drawn.** In code, with `Canvas` on a 100 by 100 grid that
is scaled to the requested size, using the app's four theme colours. One
drawing stays sharp from a 44 pt title down to an 18 pt table row, needs no
image assets, and changes colour with the theme.

**Alternatives.** Image assets per size (more files, blurry if scaled, a
redraw for every colour change). SF Symbols (no sun with stripes or crescent
with craters, and the same look as every other app). Marks inside the chart
houses themselves: the houses are tight kite shapes that already shrink text
to fit, so the marks went to the planet table, where there is room, and the
names stay beside them for people who know the letters.

**Tradeoffs.** A first-time user sees less guidance on each screen; the
welcome tour and the empty states still explain them. Glow is drawn with
stacked shadows, which cost a little rendering on the bar. The twelve avatar portraits are not redrawn yet.

## 2026-12-21: Where you live now, and cheaper prompts without lowering quality

**What changed.** Users can save the city they live in now (web Profile, iPhone Profile ›
Where you live), with an optional year and the places before it (`residences`, migration
0029). The birth chart is never recast. Only "today" moves there: the chat's date and sky,
muhurat and panchang look-ups, the daily readings, alerts and discoveries. The prompt also
gets a short "where they live" line, so moves can be read through the 4th, 9th and 12th houses.

Three cost changes, none of which touch the model, effort, prompt length or history:
1. **The memory block is frozen per conversation** (`memory_snapshot`, migration 0030). It sat
   ahead of the history in the cache, and the memory pass after each reply changed it, so
   every turn rewrote the whole cached history (~3,000 tokens, even 2 minutes apart). Each
   turn now logs hashes of the prompt blocks to prove which one moved.
2. **No prompt cache on daily readings.** They're 12 hours apart, so the 1-hour cache was
   written at 2× and almost never read (2,040 written vs 466 read per reading).
3. **Daily readings go through the Message Batches API at half price** (migration 0031).
   Each hourly run queues readings due in the next 2 hours, collects the finished ones and
   deletes the batch. A missing or failed answer falls back to a live call, so nobody waits.

**Why.** Birthplace time zones were wrong for anyone who moved (a Pune-born user in Toronto
got muhurat for Pune). On cost, 30 days of usage showed $56/month, with 47% going to daily
readings and cache writes making up 30–40% of chat cost. The estimate after these changes
is ~$33–36/month.

**Alternatives.** A street address (more precise, but houses only shift by minutes and it's
far more sensitive data); overwriting one current city (loses the move history the reading
can use); a smaller model or shorter answers (ruled out: no quality cuts); skipping readings
for people who never open them (a product change, not a cost fix).

**Trade-offs.** A conversation doesn't see a fact saved mid-conversation in its memory block,
but that fact is already in its own history. Batching adds a table and a collect step to
the hourly job, and a reading can be written up to 2 hours early from the sky at its window's
start. Three migrations must be applied before the code ships.

## 2026-12-21: The introduction and sign-in (1.3.0)

### The introduction film is drawn again in portrait, not cropped

**What changed.** The first-run film was a square with progress bars and a
Next button. It is now a full-screen portrait film whose only control is Skip.
The film is made by a program (`docs/design/intro/`), so the portrait cut was
rendered again from that source at 1080×1920.

**Why.** Cropping a square to a tall screen throws away two thirds of the
picture and leaves the Earth and the chart cut at the edges. Rendering again
let each scene be composed for a phone and left room for captions in the lower
third.

**Alternatives.** Crop and zoom the square film: no render, but soft and badly
framed. Or letterbox it: sharp, but not full screen.

**Trade-off.** An 8.5 MB file in the app and in git. It uses 10-bit HEVC
because the 8-bit encode showed bands in the eclipse's glow, and it is tagged
BT.709 so its lime matches the app's own.

### The film's sound never takes over the phone

**What changed.** The film plays with sound through the ambient audio session.
If music or a podcast is already playing, the film stays silent; the ringer
switch silences it too. Haptics are timed from the player's clock, so they stay
in step after a pause.

**Why.** A first launch that stops someone's music is a bad first impression,
and a timer running beside the player drifts the moment the app is
backgrounded.

**Alternatives.** The playback session, which plays over the ringer switch and
stops other audio. Or start muted with a sound button, which is what the
first version did and added a control to the screen.

**Trade-off.** Someone with the ringer off hears nothing and is not told.
With Reduce Motion the film is skipped at first launch altogether.

### The sign-in screen is built under the film before the logo moves

**What changed.** At the end of the film the logo sits alone on black, then
travels to its place on the sign-in screen. The sign-in screen is now created
underneath the film during the 0.3 s the logo stands still, hidden from touch
and from VoiceOver, and the travel only moves the logo.

**Why.** The first frame of the travel took 156 to 539 ms, because the whole
sign-in screen was being built on that frame: the logo froze, then jumped more
than half its path. Five likely causes were switched off one at a time and the
delay did not move, which is how the real cause was found. Building a screen
costs about 160 ms either way; a slow frame only shows as a stutter if
something is moving.

**Alternatives.** Make the sign-in screen cheaper to build: worth doing, but it
would still land on a moving frame. Or cross-fade with no travelling logo: no
stutter, and no hand-over either.

**Trade-off.** For a third of a second two screens exist at once, so the lower
one has to be explicitly inert. After the fix the worst frame during the travel
is 17 to 27 ms.

### The sign-in layout is chosen from the screen, not from the space left

**What changed.** The screen picks a compact layout on short phones so it fits
without scrolling. It now measures the screen's height ignoring the keyboard.

**Why.** The first version measured the space available, and the keyboard
shrinks that. Tapping the email field on any iPhone flipped the screen to the
compact layout and back. The test had only measured the screen at rest; the
new one brings up the real keyboard and checks nothing moves.

**Alternatives.** Latch the largest height ever seen: works until the phone
rotates or an iPad window is resized.

**Trade-off.** With the keyboard up, the bottom of the form is a scroll away.

### Signing up with an existing email signs the person in

**What changed.** When someone creates an account with an email that already
has one, the app tries one sign-in with the same email and password. A match
signs them in and says so. A wrong password moves them to Sign in with the
email kept. One pure function maps the server's answer to the next step, and
it is tested on its own.

**Why.** The auth server answers such a sign-up with a made-up success, a user
with no identities and no session, so that nobody can test which emails have
accounts. Before, the app showed the code screen and the person waited for a
code that never came.

**Alternatives.** Tell them to sign in and stop: simpler, one more step for
the person. Or ask the server whether the email exists first: that is the
question the server refuses to answer.

**Trade-off.** One extra password attempt, counted by the server's rate limit.
The app now says out loud that the email has an account. The server's answer
already gives that away to anyone who reads it, so this tells people nothing
they could not find, but it is a choice for convenience over secrecy.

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
