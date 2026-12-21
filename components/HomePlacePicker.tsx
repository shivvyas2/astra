"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import type { GeoResult } from "@/lib/geo";
import { useI18n } from "@/lib/i18n/client";
import { PlaceAutocomplete } from "./PlaceAutocomplete";

export type HomePlace = { id: string; place_name: string; since_year: number | null };

/**
 * Where they live now, with the places before it (/api/residence). The chart
 * is cast at birth and never moves; this only changes where "today" is read.
 */
export function HomePlacePicker({ initial }: { initial: HomePlace[] }) {
  const router = useRouter();
  const { t, f } = useI18n();
  const [places, setPlaces] = useState(initial);
  const [picked, setPicked] = useState<GeoResult | null>(null);
  const [year, setYear] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);

  async function send(init: RequestInit, url = "/api/residence") {
    setBusy(true);
    setMessage(null);
    const res = await fetch(url, { ...init, headers: { "content-type": "application/json" } }).catch(() => null);
    setBusy(false);
    if (!res?.ok) return setMessage(t.residence.saveError);
    const body = (await res.json()) as { residences: HomePlace[] };
    setPlaces(body.residences);
    setPicked(null);
    setYear("");
    router.refresh();
  }

  function save() {
    if (!picked) return;
    void send({
      method: "POST",
      body: JSON.stringify({ place_name: picked.name, lat: picked.lat, lng: picked.lng, timezone: picked.timezone, since_year: year || null }),
    });
  }

  const [now, ...before] = places;

  return (
    <section className="mt-6 border-t border-rule pt-5">
      <p className="eyebrow">{t.residence.title}</p>
      <p className="mt-2 text-sm text-muted">{t.residence.blurb}</p>
      <p className="mt-3 text-sm">
        {now
          ? now.since_year
            ? f(t.residence.currentSince, { place: now.place_name, year: String(now.since_year) })
            : f(t.residence.current, { place: now.place_name })
          : t.residence.none}
      </p>
      <div className="mt-3 space-y-3">
        {/* Remounted after each save so the search box clears. */}
        <PlaceAutocomplete key={places[0]?.id ?? "none"} onPick={setPicked} label={t.residence.search} placeholder={t.residence.placeholder} />
        <label className="block">
          <span className="eyebrow block">{t.residence.since}</span>
          <input
            value={year}
            onChange={(e) => setYear(e.target.value.replace(/\D/g, "").slice(0, 4))}
            inputMode="numeric"
            className="brut-field"
          />
        </label>
        <button type="button" onClick={save} disabled={!picked || busy} className="brut-btn brut-btn-secondary px-4 py-2.5 text-sm">
          {busy ? t.residence.saving : t.residence.save}
        </button>
      </div>
      {message && (
        <p className="mt-2 text-xs text-ember" role="alert">
          {message}
        </p>
      )}
      {places.length > 0 && (
        <div className="mt-4">
          {before.length > 0 && <p className="eyebrow">{t.residence.before}</p>}
          <ul className="mt-2 space-y-1 text-sm">
            {places.map((p, i) =>
              i === 0 ? null : (
                <li key={p.id} className="flex items-center justify-between gap-3">
                  <span>
                    {p.place_name}
                    {p.since_year ? <span className="text-muted"> · {p.since_year}</span> : null}
                  </span>
                  <button type="button" disabled={busy} onClick={() => void send({ method: "DELETE" }, `/api/residence?id=${p.id}`)} className="text-xs text-muted underline">
                    {t.residence.remove}
                  </button>
                </li>
              ),
            )}
          </ul>
          <button type="button" disabled={busy} onClick={() => void send({ method: "DELETE" }, `/api/residence?id=${now.id}`)} className="mt-2 text-xs text-muted underline">
            {t.residence.remove} · {now.place_name}
          </button>
        </div>
      )}
    </section>
  );
}
