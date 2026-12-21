"use client";
import { useState } from "react";
import type { GeoResult } from "@/lib/geo";
import { useI18n } from "@/lib/i18n/client";

/** City search. Labelled as the birthplace unless `label` and `placeholder` say otherwise. */
export function PlaceAutocomplete({
  onPick,
  label,
  placeholder,
}: {
  onPick: (r: GeoResult) => void;
  label?: string;
  placeholder?: string;
}) {
  const { t, f } = useI18n();
  const [q, setQ] = useState("");
  const [results, setResults] = useState<GeoResult[]>([]);
  const [picked, setPicked] = useState<string | null>(null);

  async function search(value: string) {
    setQ(value);
    setPicked(null);
    if (value.trim().length < 2) return setResults([]);
    const res = await fetch(`/api/geocode?q=${encodeURIComponent(value)}`);
    setResults(await res.json());
  }

  return (
    <div className="relative w-full">
      <label className="block">
        <span className="eyebrow block">{label ?? t.intake.birthplace}</span>
        <input
          value={q}
          onChange={(e) => search(e.target.value)}
          placeholder={placeholder ?? t.intake.birthplacePlaceholder}
          className="brut-field"
        />
      </label>
      {picked && <p className="mt-1.5 text-xs text-accent">{f(t.common.selected, { value: picked })}</p>}
      {results.length > 0 && !picked && (
        <ul className="absolute z-10 mt-2 max-h-60 w-full overflow-y-auto rounded-[14px] border border-line bg-surface py-1 shadow-2xl shadow-black/60">
          {results.map((r, i) => (
            <li key={i} className="border-b border-rule last:border-b-0">
              <button type="button"
                onClick={() => { onPick(r); setPicked(r.name); setResults([]); setQ(r.name); }}
                className="block w-full truncate px-3 py-2 text-left text-sm transition-colors hover:bg-surface-raised">
                {r.name} <span className="text-muted">· {r.timezone}</span>
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}
