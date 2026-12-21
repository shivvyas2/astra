import "server-only";
import { DateTime } from "luxon";
import type { SupabaseClient } from "@supabase/supabase-js";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { computeChart } from "@/lib/astrology/chart";
import { detectConditions, highestSeverity, type Condition, type Severity } from "@/lib/astrology/doshas";
import type { Chart } from "@/lib/astrology/types";
import { composeAlert } from "./compose";
import { isListening, loadActivity } from "./audience";
import { loadPushContext } from "./context";
import { AiUnavailable, GIVE_UP_AFTER } from "./unavailable";
import { ApnsClient, isPushConfigured } from "@/lib/push/apns";
import { pushToUserDevices } from "@/lib/push/devices";
import { isWakingHour } from "./slots";
import { livingAt, loadAllResidences } from "@/lib/profiles/residence";
import { loadDeviceZones, resolveZone } from "./zones";
import { loadReadingLanguages, type ReadingLanguage } from "@/lib/astrology/language";
import { consentAllows, loadConsentedUserIds } from "@/lib/billing/consent";

/** Only these reach a lock screen; `info` conditions are recorded silently. */
const NOTIFIABLE: Severity[] = ["caution", "warning"];
/** A single alert stays readable; more than this and it becomes a list. */
const MAX_CONDITIONS_PER_ALERT = 6;

/**
 * Which newly-detected conditions are worth waking someone for.
 *
 * A natal condition is fixed at birth: it cannot start or end, so a change in
 * one is always an artifact of the computation changing — a house system, a
 * detector, an ayanamsa — and never an event. Those are recorded silently. The
 * one exception is a user's first read, where the whole natal set is genuinely
 * news to them.
 *
 * Transit conditions are the opposite: changing is what they do.
 */
export function partitionForAlerts<T extends { scope: string }>(args: {
  conditions: T[];
  hadNatalRows: boolean;
}): { alert: T[]; silent: T[] } {
  if (!args.hadNatalRows) return { alert: args.conditions, silent: [] };
  return {
    alert: args.conditions.filter((c) => c.scope !== "natal"),
    silent: args.conditions.filter((c) => c.scope === "natal"),
  };
}

/**
 * Whether to treat this user as already having natal rows on record, from the
 * result of the count query alone.
 *
 * Fails CLOSED: if the count query errors, `count` comes back `null`, and the
 * naive `(count ?? 0) > 0` would silently read as "no natal rows" — a
 * first-time reader — for an existing user. That is the exact bug this task
 * exists to prevent: an existing user's natal conditions would flow through
 * unfiltered and "Mangal Dosha has begun" would be pushed to someone whose
 * chart has not changed since birth. So on error we assume the opposite of
 * what the naive read would give us: treat the user as already having natal
 * rows, which routes natal conditions to `silent` rather than `alert`.
 *
 * This deliberately does not throw. Natal conditions cannot genuinely change,
 * so suppressing them costs nothing real — they still show up in-app, and the
 * next successful run reconciles. Throwing here would abort the whole run for
 * this user and drop their legitimate transit alerts for the day, which is
 * the actual user-facing harm.
 */
export function deriveHadNatalRows(result: { count: number | null; error: { message: string } | null }): boolean {
  if (result.error) return true;
  return (result.count ?? 0) > 0;
}

type ProfileRow = {
  user_id: string;
  first_name: string;
  lat: number;
  lng: number;
  timezone: string | null;
  chart: { vedic: Chart; western: Chart } | null;
};

type OpenCondition = {
  id: string;
  kind: string;
  signature: string;
  label: string;
  severity: Severity;
  scope: "natal" | "transit";
  detail: string;
};

export type UserAlertResult = {
  userId: string;
  started: string[];
  ended: string[];
  alerted: boolean;
  pushesSent: number;
};

export type DailyAlertSummary = {
  processed: number;
  alerted: number;
  pushesSent: number;
  failures: number;
  pushConfigured: boolean;
  aiFailures: number;
  aiReason?: string;
};

/**
 * The daily job.
 *
 * For every user with a chart: recompute today's sky, diff the afflictions it
 * forms against the ones already on record, and — when something crossed in or
 * out — write one alert and push it. Conditions that merely continue are not
 * re-notified, which is what keeps a standing Sade Sati from becoming a daily
 * nag.
 */
export async function runDailyAlerts(options: { limit?: number } = {}): Promise<DailyAlertSummary> {
  const admin = createAdminSupabase();
  const apns = new ApnsClient();
  const summary: DailyAlertSummary = {
    processed: 0,
    alerted: 0,
    pushesSent: 0,
    failures: 0,
    pushConfigured: isPushConfigured(),
    aiFailures: 0,
  };

  try {
    const { data, error } = await admin
      .from("birth_profiles")
      .select("user_id, first_name, lat, lng, timezone, chart")
      .not("chart", "is", null)
      .limit(options.limit ?? 500);
    if (error) throw new Error(error.message);
    const zones = await loadDeviceZones(admin);
    const languages = await loadReadingLanguages(admin);
    // Nothing goes to the model for someone who has not agreed to the current AI notice.
    const consented = await loadConsentedUserIds(admin);
    // After a week away nothing is diffed; what changed meanwhile is found when they are back.
    const activity = await loadActivity(admin);

    // Today is read where they live now (migration 0029), the chart stays at birth.
    const homes = await loadAllResidences(admin);
    for (const profile of livingAt((data ?? []) as ProfileRow[], homes)) {
      if (!consentAllows(consented, profile.user_id) || !isListening(activity, profile.user_id)) continue;
      try {
        const result = await runAlertsForUser(profile, admin, apns, zones, languages);
        summary.processed += 1;
        if (result?.alerted) summary.alerted += 1;
        summary.pushesSent += result?.pushesSent ?? 0;
      } catch (err) {
        if (err instanceof AiUnavailable) {
          summary.aiFailures += 1;
          summary.aiReason = err.reason;
          if (summary.aiFailures >= GIVE_UP_AFTER && summary.alerted === 0) break;
          continue;
        }
        summary.failures += 1;
        console.error("alerts: user failed", profile.user_id, err);
      }
    }
  } finally {
    apns.close();
  }

  return summary;
}

export async function runAlertsForUser(
  profile: ProfileRow,
  admin: SupabaseClient,
  apns: ApnsClient,
  zones: Map<string, string> = new Map(),
  languages: Map<string, ReadingLanguage> = new Map(),
): Promise<UserAlertResult | null> {
  const natal = profile.chart?.vedic;
  if (!natal) return null;

  const zone = resolveZone(zones.get(profile.user_id), profile.timezone);
  const nowLocal = DateTime.now().setZone(zone);
  const nowUtc = DateTime.utc();

  // The job runs every hour. The sky is only diffed, and so only alerted,
  // while this person is awake: a condition that begins overnight is found
  // at 8am their time, not pushed at 3am.
  if (!isWakingHour(nowLocal.hour)) return null;

  // Today's sky where they live (else their birthplace), the same way the chat route does it.
  const transit = await computeChart(
    {
      birthDate: nowUtc.toFormat("yyyy-LL-dd"),
      birthTime: nowUtc.toFormat("HH:mm"),
      lat: Number(profile.lat),
      lng: Number(profile.lng),
      timezone: "UTC",
    },
    "vedic",
  );

  const current = detectConditions(natal, transit);
  const currentBySignature = new Map(current.map((c) => [c.signature, c]));

  // Whether this user has ever had a natal row on record — the only case in
  // which a natal condition's signature changing is genuinely news, rather
  // than an artifact of the computation moving under them.
  const { count: natalCount, error: natalCountError } = await admin
    .from("transit_conditions")
    .select("id", { count: "exact", head: true })
    .eq("user_id", profile.user_id)
    .eq("scope", "natal");
  if (natalCountError) console.error("alerts: natal count query failed", profile.user_id, natalCountError);
  const hadNatalRows = deriveHadNatalRows({ count: natalCount, error: natalCountError });

  const { data: openRows, error: openError } = await admin
    .from("transit_conditions")
    .select("id, kind, signature, label, severity, scope, detail")
    .eq("user_id", profile.user_id)
    .is("ended_on", null);
  if (openError) throw new Error(openError.message);

  const open = (openRows ?? []) as OpenCondition[];
  const openSignatures = new Set(open.map((row) => row.signature));

  const started = current.filter((c) => !openSignatures.has(c.signature));
  const ended = open.filter((row) => !currentBySignature.has(row.signature));

  const today = nowLocal.toFormat("yyyy-LL-dd");

  // Every row is still inserted/closed below regardless of scope: the natal
  // filter only decides what surfaces in the alert and push payloads.
  const { alert: startedToAlert } = partitionForAlerts({ conditions: started, hadNatalRows });
  const { alert: endedToAlert } = partitionForAlerts({ conditions: ended, hadNatalRows });

  const startedWorth = startedToAlert
    .filter((c) => NOTIFIABLE.includes(c.severity))
    .slice(0, MAX_CONDITIONS_PER_ALERT);
  const endedWorth: Condition[] = endedToAlert
    .filter((row) => NOTIFIABLE.includes(row.severity))
    .slice(0, MAX_CONDITIONS_PER_ALERT)
    .map((row) => ({
      kind: row.kind,
      signature: row.signature,
      label: row.label,
      severity: row.severity,
      scope: row.scope,
      detail: row.detail,
    }));

  const result: UserAlertResult = {
    userId: profile.user_id,
    started: started.map((c) => c.signature),
    ended: ended.map((row) => row.signature),
    alerted: false,
    pushesSent: 0,
  };

  // Run once there is nothing left that can fail to be written: if the alert
  // cannot be composed, these rows stay as they were and the next run finds
  // the same change again.
  const recordChanges = async () => {
    // Deliberately inserts the raw, unfiltered `started` — every detected row
    // is recorded regardless of scope. Do not inline the natal filter here: that
    // would silently stop natal rows being written, and the same condition
    // would re-detect as "starting" forever.
    if (started.length > 0) {
      const { error } = await admin.from("transit_conditions").insert(
        started.map((c) => ({
          user_id: profile.user_id,
          kind: c.kind,
          signature: c.signature,
          label: c.label,
          severity: c.severity,
          scope: c.scope,
          detail: c.detail,
          started_on: today,
        })),
      );
      if (error) throw new Error(error.message);
    }

    // Same as above: closes the raw, unfiltered `ended`, not a natal-filtered
    // subset. Filtering here would leave stale natal rows open forever.
    if (ended.length > 0) {
      const { error } = await admin
        .from("transit_conditions")
        .update({ ended_on: today })
        .in("id", ended.map((row) => row.id));
      if (error) throw new Error(error.message);
    }
  };

  if (startedWorth.length === 0 && endedWorth.length === 0) {
    await recordChanges();
    return result;
  }

  const severity = highestSeverity(startedWorth.length > 0 ? startedWorth : endedWorth);
  const copy = await composeAlert({
    firstName: profile.first_name,
    chart: natal,
    today: nowLocal.toFormat("cccc, LLLL d, yyyy"),
    started: startedWorth,
    ended: endedWorth,
    severity,
    userId: profile.user_id,
    language: languages.get(profile.user_id),
    context: await loadPushContext(admin, { userId: profile.user_id, chart: natal, today }),
    firstRead: !hadNatalRows,
  });

  await recordChanges();

  const { data: alertRow, error: alertError } = await admin
    .from("alerts")
    .insert({
      user_id: profile.user_id,
      severity,
      kinds: [...startedWorth, ...endedWorth].map((c) => c.kind),
      title: copy.title,
      body: copy.body,
      detail: copy.detail,
    })
    .select("id")
    .single();
  if (alertError) throw new Error(alertError.message);

  result.alerted = true;
  result.pushesSent = await pushToUserDevices(admin, apns, profile.user_id, {
    title: copy.title,
    body: copy.body,
    alertId: alertRow.id as string,
    kind: "alert",
  });
  return result;
}
