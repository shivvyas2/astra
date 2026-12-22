/**
 * What changed in each App Store version of the iPhone and iPad app, in the
 * words of its App Store "What's New", for /changelog. Versions that changed
 * nothing in the app itself (1.1.1 had only new store pictures) are left out.
 *
 * Write a version here when it is submitted, without `released`; it stays off
 * the page until it is on the App Store. Then set `released` to the month it
 * went live (YYYY-MM). Newest first. English only, and no em dashes, as in lib/i18n.
 */
export type ReleaseNote = { title: string; body: string };

export type Release = {
  version: string;
  /** The month it went live on the App Store, YYYY-MM. Unset: not live yet. */
  released?: string;
  /** The version in one line: what it meant for the app. */
  headline: string;
  notes: ReleaseNote[];
};

export const RELEASES: Release[] = [
  {
    version: "1.3.1",
    headline: "A new look, drawn by hand",
    notes: [
      { title: "A fresh look", body: "Today, Ask, Charts and Life each open on one bold title beside a hand-drawn sun, moon or planet, in a seventies-poster style. The tab bar uses the same marks, and the tab you are on glows like a neon sign." },
      { title: "Planets you can spot", body: "Every planet in the table under your chart has its own drawn mark, and Today's readings and alerts carry the mark of the planet they are about." },
      { title: "Change your picture from You", body: "Tap your picture on You to pick a new avatar or photo." },
    ],
  },
  {
    version: "1.3.0",
    released: "2026-12",
    headline: "Every chart in one place",
    notes: [
      { title: "A Charts tab", body: "Your birth chart, Moon chart and Navamsa up front, and under Explore more: every divisional chart, Ashtakavarga, Sudarshan Chakra, Bhava Chalit, the Sun chart, the sky on any date, and a third level of dasha in Life. Each one says what it is for." },
      { title: "Where you live now", body: "Add the city you live in, in Profile. Your chart stays where you were born; today's sky, muhurat and the time of your daily readings follow where you live." },
      { title: "A picture for your profile", body: "Twelve new portrait avatars, or your own photo." },
      { title: "Also", body: "A new introduction, a simpler sign-in, and a smoother chat that stays where you are while an answer arrives." },
    ],
  },
  {
    version: "1.2.1",
    released: "2026-11",
    headline: "Charts in words you know",
    notes: [
      { title: "Chart names your way", body: "Charts in English, Sanskrit, Hindi or Gujarati names: choose in Profile or right on the chart. Full planet names wherever they fit, and \"How to read this chart\" under every one." },
      { title: "Ask for more of your chart", body: "D9, D7 and every divisional chart, all your dasha dates, Sade Sati, ashtakavarga and good days for what you're planning, drawn right in the conversation." },
    ],
  },
  {
    version: "1.2",
    released: "2026-11",
    headline: "Ask learns to read two charts",
    notes: [
      { title: "Ask for more of your chart", body: "Ask for your D9, D7 or any divisional chart, every dasha date, Sade Sati, ashtakavarga, or a good day for something. Ask to see a chart and it's drawn right in the conversation. In Vedic readings." },
      { title: "Match in chat", body: "Ask about someone and Astrya can read both charts together. It shows the birth details it understood, and you check or correct them before anything is saved. Works in Vedic and Western readings." },
      { title: "Drawn by hand", body: "Your kundli and your life timeline now draw themselves like ink on paper, then settle into the clean chart you know." },
      { title: "Easier sign-in", body: "Sign in or confirm your email with a 6-digit code, on a new screen with a timer and resend. If you already have an account, Astrya now tells you." },
      { title: "Smoother start", body: "Add your birth details and see your chart first. You're asked about AI only when you open Ask." },
      { title: "Try again", body: "If a reading doesn't arrive, you can retry it with one tap." },
    ],
  },
  {
    version: "1.1",
    released: "2026-11",
    headline: "A bigger screen, an easier way in",
    notes: [
      { title: "Astrya on iPad", body: "A sidebar keeps Today, Ask, Kundli and Life in view, your kundli opens with the chart and its details side by side, and the app turns with your iPad in any orientation." },
      { title: "Sign in with your phone number", body: "Sign in or sign up with your phone number, in India and the US." },
    ],
  },
  {
    version: "1.0",
    released: "2026-11",
    headline: "On the App Store for the first time",
    notes: [{ title: "The first Astrya", body: "Your kundli, worked out from your birth details. A reading for each day on Today, Ask to talk through your chart, and Life, the timeline of your dashas." }],
  },
];

/** Where the timeline begins: the website, before there was an app to download. */
export const WEB_START: Omit<Release, "version"> & { released: string } = {
  released: "2026-09",
  headline: "It starts on the web",
  notes: [{ title: "The first version", body: "A website that works out your birth chart, Vedic or Western, and lets you talk it through, with your dasha periods drawn as a life timeline." }],
};

/** The versions on the App Store, newest first: what /changelog shows. */
export function releasedVersions(releases: readonly Release[] = RELEASES): (Release & { released: string })[] {
  return releases.filter((r): r is Release & { released: string } => r.released !== undefined);
}
