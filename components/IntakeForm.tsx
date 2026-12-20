"use client";
import { useState } from "react";
import type { GeoResult } from "@/lib/geo";
import { PlaceAutocomplete } from "./PlaceAutocomplete";
import { resolveTimezone } from "@/lib/geo";
import { useI18n } from "@/lib/i18n/client";
import { checkOwnName, nameMessageKey, type NameMessageKey, type NamePart } from "@/lib/profiles/name";

/** lib/profiles/name.ts's messages, as `intake.errors` keys in each language. */
const NAME_ERROR_KEYS: Record<NameMessageKey, "firstName" | "lastName" | "nameLetters" | "notFirstName" | "notLastName" | "nameTooLong"> = {
  missingFirst: "firstName",
  missingLast: "lastName",
  letters: "nameLetters",
  notFirst: "notFirstName",
  notLast: "notLastName",
  tooLong: "nameTooLong",
};

export type IntakeInitial = {
  firstName?: string;
  lastName?: string;
  birthDate?: string; // YYYY-MM-DD
  birthTime?: string; // HH:mm
  placeName?: string;
  lat?: number;
  lng?: number;
  timezone?: string;
  avatarUrl?: string | null;
  /** False when they did not know their birth time. Absent means known. */
  birthTimeKnown?: boolean;
  /** The rough part of day chosen with an unknown time, if any. */
  birthTimeApprox?: Approx | null;
};

export type Approx = "morning" | "afternoon" | "evening" | "night";

/**
 * Birth details: name, date, time (or "I don't know"), and place.
 *
 * Shared by the account's own intake and by saved people. `extra` renders
 * above the name fields (a person's label and relationship); `photo` hides
 * the avatar picker, which only the account itself has; `submitLabel`
 * replaces the button text. `ownName` is the account's own form: its name
 * has to look like a name (the server checks it again).
 */
export function IntakeForm({
  action,
  initial,
  extra,
  photo = true,
  submitLabel,
  lastNameOptional = false,
  someoneElse = false,
  anyAge = false,
  ownName = false,
}: {
  action: (fd: FormData) => void;
  initial?: IntakeInitial;
  extra?: React.ReactNode;
  photo?: boolean;
  submitLabel?: string;
  lastNameOptional?: boolean;
  /** Words the time toggle about "their" birth time rather than "my". */
  someoneElse?: boolean;
  /** No lower age: a free kundli may be for a child. */
  anyAge?: boolean;
  /** The account's own name, held to lib/profiles/name.ts. */
  ownName?: boolean;
}) {
  const i18n = useI18n();
  const { t, f } = i18n;
  const editing = !!initial;
  const [geo, setGeo] = useState<GeoResult | null>(
    initial?.lat != null && initial?.lng != null && initial?.timezone
      ? { name: initial.placeName ?? "", lat: initial.lat, lng: initial.lng, timezone: initial.timezone, country: "" }
      : null,
  );
  const [manual, setManual] = useState(false);
  const [birthDate, setBirthDate] = useState(initial?.birthDate ?? "");
  const [preview, setPreview] = useState<string | null>(initial?.avatarUrl ?? null);
  const [nameErrors, setNameErrors] = useState<Partial<Record<NamePart, string>>>({});

  // The same rule the server holds the account's own name to, shown under the
  // field before anything is sent. An unchanged name is not checked again.
  function checkNames(e: React.FormEvent<HTMLFormElement>) {
    if (!ownName) return;
    const fd = new FormData(e.currentTarget);
    const errors: Partial<Record<NamePart, string>> = {};
    for (const [part, field, before] of [
      ["first", "first_name", initial?.firstName],
      ["last", "last_name", initial?.lastName],
    ] as const) {
      const r = checkOwnName(part, String(fd.get(field) ?? ""), before);
      if (!r.ok) errors[part] = t.intake.errors[NAME_ERROR_KEYS[nameMessageKey(part, r.reason)]];
    }
    setNameErrors(errors);
    if (errors.first || errors.last) e.preventDefault();
  }
  const clearNameError = (part: NamePart) => () => {
    if (nameErrors[part]) setNameErrors((prev) => ({ ...prev, [part]: undefined }));
  };

  // MIN_AGE in lib/profiles/birth.ts: the account's own profile only.
  const latest = new Date();
  latest.setFullYear(latest.getFullYear() - (someoneElse || anyAge ? 0 : 13));
  const latestBirth = latest.toISOString().slice(0, 10);

  const prettyDate = birthDate
    ? i18n.date(new Date(`${birthDate}T00:00:00`), { weekday: "long", year: "numeric", month: "long", day: "numeric" })
    : "";

  // Manual mode: user types lat/lng; timezone is derived offline via tz-lookup.
  function manualGeo(lat: number, lng: number, placeName: string) {
    if (Number.isFinite(lat) && Number.isFinite(lng)) {
      setGeo({ name: placeName || `${lat}, ${lng}`, lat, lng, timezone: resolveTimezone(lat, lng), country: "" });
    } else {
      setGeo(null);
    }
  }

  return (
    <form action={action} onSubmit={checkNames} className="w-full max-w-md space-y-6">
      {extra}
      {photo && <div className="flex items-center gap-4">
        <label className="cursor-pointer">
          <div className="grid h-16 w-16 place-items-center overflow-hidden rounded-full border border-dashed border-line bg-fg/[0.04] text-center text-[10px] font-semibold uppercase tracking-wide text-muted transition-colors hover:border-accent">
            {preview ? (
              // eslint-disable-next-line @next/next/no-img-element
              <img src={preview} alt={t.intake.photoPreview} className="h-full w-full object-cover" />
            ) : (
              <span>{t.intake.addPhoto}</span>
            )}
          </div>
          <input type="file" name="photo" accept="image/png,image/jpeg,image/webp" className="hidden"
            onChange={(e) => { const f = e.target.files?.[0]; setPreview(f ? URL.createObjectURL(f) : null); }} />
        </label>
        <div>
          <p className="eyebrow">{t.intake.photo}</p>
          <p className="mt-1 text-xs text-muted">{t.intake.photoHint}</p>
        </div>
      </div>}

      <div className="grid grid-cols-2 gap-3">
        <label className="block">
          <span className="eyebrow block">{t.intake.firstName}</span>
          <input name="first_name" required placeholder={t.intake.firstName} defaultValue={initial?.firstName ?? ""} className="brut-field"
            onInput={clearNameError("first")} aria-invalid={Boolean(nameErrors.first)} aria-describedby={nameErrors.first ? "first_name-error" : undefined} />
          {nameErrors.first && <span id="first_name-error" role="alert" className="mt-1.5 block text-xs text-ember">{nameErrors.first}</span>}
        </label>
        <label className="block">
          <span className="eyebrow block">{t.intake.lastName}</span>
          <input name="last_name" required={!lastNameOptional} placeholder={lastNameOptional ? t.common.optional : t.intake.lastName} defaultValue={initial?.lastName ?? ""} className="brut-field"
            onInput={clearNameError("last")} aria-invalid={Boolean(nameErrors.last)} aria-describedby={nameErrors.last ? "last_name-error" : undefined} />
          {nameErrors.last && <span id="last_name-error" role="alert" className="mt-1.5 block text-xs text-ember">{nameErrors.last}</span>}
        </label>
      </div>

      <label className="block">
        <span className="eyebrow block">{t.intake.birthDate}</span>
        <input name="birth_date" type="date" required value={birthDate} onChange={(e) => setBirthDate(e.target.value)} max={latestBirth}
          className="brut-field [color-scheme:dark]" />
        <span className={`mt-1.5 block text-xs ${birthDate ? "text-accent" : "text-muted"}`}>
          {birthDate ? f(t.common.selected, { value: prettyDate }) : t.intake.noDate}
        </span>
      </label>

      <BirthTimeField
        initialTime={initial?.birthTime}
        initialKnown={initial?.birthTimeKnown !== false}
        initialApprox={initial?.birthTimeApprox ?? null}
        someoneElse={someoneElse}
      />

      {!manual ? (
        <div>
          <PlaceAutocomplete onPick={setGeo} />
          <button type="button" onClick={() => { setManual(true); setGeo(null); }}
            className="mt-2 text-xs text-muted underline underline-offset-2 transition-colors hover:text-fg">
            {t.intake.findPlace}
          </button>
        </div>
      ) : (
        <ManualCoords onChange={manualGeo} onBack={() => { setManual(false); setGeo(null); }} />
      )}

      <input type="hidden" name="place_name" value={geo?.name ?? ""} />
      <input type="hidden" name="lat" value={geo?.lat ?? ""} />
      <input type="hidden" name="lng" value={geo?.lng ?? ""} />
      <input type="hidden" name="timezone" value={geo?.timezone ?? ""} />
      <button disabled={!geo} className="brut-btn brut-btn-primary brut-btn-arrow mt-2 min-h-[54px] w-full">
        {submitLabel ?? (editing ? t.intake.update : t.intake.save)}
      </button>
      {geo && <p className="text-xs text-muted">{geo.name ? `${geo.name} · ` : ""}{geo.timezone}</p>}
    </form>
  );
}

// Reliable time picker: Hour (1-12) / Minute / AM-PM selects that emit a 24h HH:mm
// value via a hidden `birth_time` field. Avoids the flaky native <input type="time">.
function parseTime(t?: string): { hour: number; minute: number; meridiem: "AM" | "PM" } {
  if (!t) return { hour: 12, minute: 0, meridiem: "PM" };
  const [hStr, mStr] = t.split(":");
  const h24 = Number(hStr);
  const minute = Number(mStr) || 0;
  const meridiem: "AM" | "PM" = h24 >= 12 ? "PM" : "AM";
  const hour = h24 % 12 === 0 ? 12 : h24 % 12;
  return { hour, minute, meridiem };
}

const APPROX_OPTIONS: Approx[] = ["morning", "afternoon", "evening", "night"];

/**
 * Time of birth, or "I don't know my birth time". When unknown, the picker is
 * replaced by what that means and an optional rough part of day; the server
 * casts the chart for noon (or the middle of that part of day) and flags it.
 */
export function BirthTimeField({
  initialTime,
  initialKnown = true,
  initialApprox = null,
  someoneElse = false,
}: {
  initialTime?: string;
  initialKnown?: boolean;
  initialApprox?: Approx | null;
  someoneElse?: boolean;
}) {
  const { t } = useI18n();
  const [known, setKnown] = useState(initialKnown);
  const [approx, setApprox] = useState<Approx | null>(initialApprox);

  return (
    <div>
      {known ? (
        <TimePicker initialTime={initialKnown ? initialTime : undefined} />
      ) : (
        <div>
          <span className="eyebrow">{t.intake.birthTime}</span>
          <div className="brut-bordered mt-1.5 p-3">
            <p className="text-sm">{someoneElse ? t.intake.unknownTheir : t.intake.unknownYour}</p>
            <p className="eyebrow mt-3">{t.intake.roughly}</p>
            <div className="mt-1.5 flex flex-wrap gap-2" role="radiogroup" aria-label={t.intake.roughAria}>
              {APPROX_OPTIONS.map((value) => {
                const on = approx === value;
                return (
                  <button
                    key={value}
                    type="button"
                    role="radio"
                    aria-checked={on}
                    onClick={() => setApprox(on ? null : value)}
                    className={`brut-chip${on ? " is-active" : ""}`}
                  >
                    {t.intake.approx[value]}
                  </button>
                );
              })}
            </div>
          </div>
          <input type="hidden" name="birth_time_approx" value={approx ?? ""} />
        </div>
      )}
      <label className="mt-2 flex cursor-pointer items-center gap-2 text-sm">
        <input
          type="checkbox"
          checked={!known}
          onChange={(e) => setKnown(!e.target.checked)}
          className="h-4 w-4 accent-[var(--accent)]"
        />
        {someoneElse ? t.intake.dontKnowTheirs : t.intake.dontKnowMine}
      </label>
      <input type="hidden" name="birth_time_known" value={known ? "true" : "false"} />
    </div>
  );
}

function TimePicker({ initialTime }: { initialTime?: string }) {
  const { t, f } = useI18n();
  const init = parseTime(initialTime);
  const [hour, setHour] = useState(init.hour); // 1-12
  const [minute, setMinute] = useState(init.minute); // 0-59
  const [meridiem, setMeridiem] = useState<"AM" | "PM">(init.meridiem);

  const hour24 = meridiem === "PM" ? (hour % 12) + 12 : hour % 12;
  const value = `${String(hour24).padStart(2, "0")}:${String(minute).padStart(2, "0")}`;

  const selectCls = "brut-field cursor-pointer appearance-none pr-8 text-center [color-scheme:dark]";
  const chevron = {
    backgroundImage:
      "url(\"data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='12' height='12' viewBox='0 0 24 24' fill='none' stroke='%23f4f1ea' stroke-width='2.5' stroke-linecap='round' stroke-linejoin='round'%3E%3Cpath d='M6 9l6 6 6-6'/%3E%3C/svg%3E\")",
    backgroundRepeat: "no-repeat",
    backgroundPosition: "right 0.55rem center",
  } as const;

  return (
    <div>
      <div className="flex items-baseline gap-2">
        <span className="eyebrow">{t.intake.birthTime}</span>
        <span className="text-xs text-muted">{t.intake.asExact}</span>
      </div>
      <div className="mt-1.5 grid grid-cols-3 gap-2">
        <select aria-label={t.intake.hour} value={hour} onChange={(e) => setHour(Number(e.target.value))} className={selectCls} style={chevron}>
          {Array.from({ length: 12 }, (_, i) => i + 1).map((h) => (
            <option key={h} value={h}>{h}</option>
          ))}
        </select>
        <select aria-label={t.intake.minute} value={minute} onChange={(e) => setMinute(Number(e.target.value))} className={selectCls} style={chevron}>
          {Array.from({ length: 60 }, (_, i) => i).map((m) => (
            <option key={m} value={m}>{String(m).padStart(2, "0")}</option>
          ))}
        </select>
        <select aria-label={t.intake.meridiem} value={meridiem} onChange={(e) => setMeridiem(e.target.value as "AM" | "PM")} className={selectCls} style={chevron}>
          <option value="AM">{t.intake.am}</option>
          <option value="PM">{t.intake.pm}</option>
        </select>
      </div>
      <span className="mt-1.5 block text-xs text-accent">
        {f(t.common.selected, { value: `${hour}:${String(minute).padStart(2, "0")} ${meridiem === "AM" ? t.intake.am : t.intake.pm}` })}
      </span>
      <input type="hidden" name="birth_time" value={value} />
    </div>
  );
}

function ManualCoords({
  onChange, onBack,
}: { onChange: (lat: number, lng: number, place: string) => void; onBack: () => void }) {
  const { t } = useI18n();
  const [lat, setLat] = useState("");
  const [lng, setLng] = useState("");
  const [place, setPlace] = useState("");
  function push(nLat: string, nLng: string, nPlace: string) {
    onChange(parseFloat(nLat), parseFloat(nLng), nPlace);
  }
  return (
    <div className="brut-bordered w-full space-y-2 p-3">
      <span className="eyebrow block">{t.intake.coordinates}</span>
      <input value={place} onChange={(e) => { setPlace(e.target.value); push(lat, lng, e.target.value); }}
        placeholder={t.intake.placeName} className="brut-field" />
      <div className="grid grid-cols-2 gap-2">
        <input value={lat} onChange={(e) => { setLat(e.target.value); push(e.target.value, lng, place); }}
          placeholder={t.intake.latitude} inputMode="decimal" className="brut-field" />
        <input value={lng} onChange={(e) => { setLng(e.target.value); push(lat, e.target.value, place); }}
          placeholder={t.intake.longitude} inputMode="decimal" className="brut-field" />
      </div>
      <button type="button" onClick={onBack} className="text-xs text-muted underline underline-offset-2 transition-colors hover:text-fg">{t.intake.backToSearch}</button>
    </div>
  );
}
