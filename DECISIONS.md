# Decisions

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
