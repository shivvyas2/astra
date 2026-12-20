# Charts reference check

**Date:** 2026-12-20
**Result:** every chart in the set passes. Nothing is withheld.

## Why

Before the Charts screen shows anyone a divisional chart, an Ashtakavarga table,
a Bhava Chalit or a dasha period, Astrya's numbers were compared with a
separate, independently written calculator for two invented births. This note
records what was compared, what agreed, where Astrya deliberately differs, and
what was left out.

## The two births

Both are invented and are the test fixtures in `lib/charts/fixtures/birth.ts`.

| | Date | Time | Place | Clock |
|---|---|---|---|---|
| North | 14 March 1991 | 06:20 | 26.91 N, 75.79 E | Asia/Kolkata (UTC+5:30) |
| South | 2 September 1984 | 17:45 | 33.87 S, 151.21 E | Australia/Sydney (UTC+10, no summer time yet) |

## The reference calculator

PyJHora 5.0.8.5, the open-source Python implementation of the methods in
P.V.R. Narasimha Rao's book and his Jagannatha Hora software, installed from
PyPI into a throwaway environment outside the repository. It runs on
pyswisseph 2.10.3.2 with the Swiss Ephemeris data files `sepl_18.se1`,
`semo_18.se1` and `seas_18.se1` from the official Swiss Ephemeris repository
(the check confirmed the full ephemeris was used, not the lower-precision
fallback). PyJHora does its own date handling, its own divisional chart rules,
its own Ashtakavarga tables, its own house division and its own dasha
arithmetic, so it shares nothing with Astrya's code above the ephemeris.

Settings:

- Ayanamsa: Lahiri. (PyJHora's default in this version is True Pushya, so this
  was set explicitly.)
- Rahu and Ketu: mean node. (PyJHora's default is the true node.)
- Positions: geocentric and apparent, as the Swiss Ephemeris gives them by
  default. (PyJHora's default is "true" positions without aberration.)
- Divisional charts, by PyJHora's method numbers: D2 method 2, traditional
  Parashara hora (Leo and Cancer only). D3 method 1, Parashara drekkana (1st,
  5th, 9th from the sign). Every other chart method 1, which PyJHora names
  traditional Parashara.
- Ashtakavarga: computed twice, once with PyJHora's default tables and once
  with its six variant switches set to the alternative reading (see Variants).
  The Lagna is a contributor but not added to the Sarva total.
- Bhava Chalit: Sripati, using the Swiss Ephemeris Sripati house system (code
  `S`), whose cusps are the house boundaries; the Porphyry house system (code
  `O`) gives the house middles.
- Vimshottari: mean sidereal year of 365.256364 days, antardashas and
  pratyantardashas counted from the period's own lord, standard balance at
  birth.

## What was compared

For both births:

1. The sign of the Lagna and all nine grahas in the birth chart (D1), and the
   longitude of each.
2. The sign of the Lagna and all nine grahas in each of the fifteen divisional
   charts: D2, D3, D4, D7, D9, D10, D12, D16, D20, D24, D27, D30, D40, D45, D60.
3. Each of the seven planets' Ashtakavarga (Bhinnashtakavarga, 12 signs each)
   and the Sarvashtakavarga total of every sign.
4. Each graha's Bhava Chalit house, and the twelve house boundaries and middles.
5. The start and end date of every mahadasha, antardasha and pratyantardasha
   still running at or after birth, within the one 120-year cycle that begins
   with the mahadasha current at birth.

## What matched

| | North | South |
|---|---|---|
| D1 signs | 10 of 10 | 10 of 10 |
| Largest D1 longitude difference | 16 arc seconds | 18 arc seconds |
| Ayanamsa | 23.734 and 23.7341 | 23.643 and 23.6430 |
| Each divisional chart, D2 to D60 | 10 of 10 in all fifteen | 10 of 10 in all fifteen |
| Divisional placements in total | 150 of 150 | 150 of 150 |
| Bhinnashtakavarga cells (alternative reading) | 84 of 84 | 84 of 84 |
| Sarvashtakavarga signs (alternative reading) | 12 of 12 | 12 of 12 |
| Bhava Chalit houses | 9 of 9 | 9 of 9 |
| Largest Chalit boundary difference | 0.003 degrees | 0.007 degrees |
| Largest Chalit middle difference | 0.005 degrees | 0.007 degrees |
| Mahadashas | 9 of 9 within 1 day | 9 of 9 within 2 days |
| Antardashas | 77 of 77 within 1 day | 73 of 73 within 2 days |
| Pratyantardashas | 687 of 687 within 1 day | 657 of 657 within 2 days |

The D1 differences are all smaller than Astrya's rounding to two decimals of a
degree (up to 18 arc seconds). The Chalit differences are of the size expected
from rounding the Ascendant and Midheaven, which the houses are built from, to
two decimals each.

For the north birth, for example: D9 Lagna Aries, D10 Lagna Virgo, Sun in
Gemini, Moon in Libra and Saturn in Pisces in the D9, Sagittarius 39 in the
Sarvashtakavarga, and the Moon in Chalit house 12 though it is in Rashi house 1.
These values are now fixed in `lib/charts/set.test.ts`.

## Variants: where Astrya differs on purpose

**Ashtakavarga tables.** With PyJHora's default tables, the Sarva totals of
five signs (north) and four signs (south) differ. Counted as the reference
default minus Astrya:

- North: Gemini -1, Leo +2, Virgo -1, Libra +1, Capricorn -1.
- South: Scorpio -1, Capricorn +1, Aquarius +1, Pisces -1.

All of these come from two tables, the Moon's and Venus's, where the two sets
of tables disagree in four rows about which houses carry a point. In one of
two of those rows the count differs too, by one point each in opposite
directions, so each planet's total is unchanged. Where two of the rows add a
point to the same sign a total moves by two, as in the north birth's Leo:

- The Moon's table, counted from the Moon: Astrya 1, 3, 6, 7, 10, 11; the
  reference default adds the 9th.
- The Moon's table, counted from Mars: Astrya 2, 3, 5, 6, 9, 10, 11; the
  reference default leaves out the 9th.
- The Moon's table, counted from Jupiter: Astrya 1, 4, 7, 8, 10, 11, 12; the
  reference default 1, 2, 4, 7, 8, 10, 11.
- Venus's table, counted from Mars: Astrya 3, 5, 6, 9, 11, 12; the reference
  default 3, 4, 6, 9, 11, 12.

Astrya uses the Brihat Jataka tables. PyJHora offers exactly these four rows as
switches; set to that reading, every cell and every Sarva total agrees for both
births. Each planet's total and the grand total of 337 are the same either way.

**Dasha year and the Moon's rounded position.** Astrya uses a 365.25-day year
and works the dashas out from the Moon's position as stored, rounded to two
decimals. The reference used 365.256364 days and the unrounded Moon. With the
reference set to a 365.25-day year and Astrya's dasha arithmetic given the
unrounded Moon, every one of the dates above agrees on the same calendar day
for both births. The south birth's two-day differences come
almost entirely from the rounding: its Moon is stored as 224.96 degrees against
224.9577, which moves every date after birth about 1.2 days earlier, and the
rest is where midnight falls. Both are within the two-day tolerance.

This is an observation about the engine as it stands, which this check did not
change: a Moon rounded to 0.01 degrees is off by at most 0.005 degrees, which
can move a date by up to about 2.7 days on a 20-year period. Both test births
stayed within 2 days.

**Rounding before the divisional charts.** Astrya divides the stored,
two-decimal positions. In the south birth Mercury is 0.004 degrees from a D45
and D60 boundary and still lands in the same part, so nothing changed here, but
a planet that close to a D45 or D60 boundary could fall on the other side of
it in another chart.

## What could not be compared

- **Mahadashas 10 to 12.** Astrya lists twelve mahadashas from birth; PyJHora
  lists one 120-year cycle. The last three in each chart (3 mahadashas, 27
  antardashas and 243 pratyantardashas per birth) begin more than a hundred
  years after birth and were not compared.
- **Periods before birth and start dates clipped to birth.** Astrya drops the
  sub-periods that ended before birth and starts the one running at birth on
  the birth date, so those starts were not compared; their end dates were.
- **Anything beyond signs, houses, points and dates.** The dignity, vargottama
  and edge-of-sign warnings Astrya adds to each divisional chart, and the
  readings written from them, were not part of this check.
- **A birth without a known time.** The time-unknown fixture was not checked.

## Charts withheld

None. Every one of the fifteen divisional charts, Ashtakavarga, Bhava Chalit
and the dasha timeline passed for both births.
