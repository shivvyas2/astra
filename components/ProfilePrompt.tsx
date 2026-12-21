"use client";
import Link from "next/link";
import { useEffect, useState } from "react";
import { useI18n } from "@/lib/i18n/client";
import { showsProfilePrompt } from "@/lib/profile/prompt";

const COUNT_KEY = "profilePrompt.dismissals";
const LAST_KEY = "profilePrompt.last";

/** Reads the stored dismissal state; private mode or bad values count as never dismissed. */
function readState(): { dismissals: number; lastDismissedMs: number | null } {
  try {
    const dismissals = Number(localStorage.getItem(COUNT_KEY));
    const rawLast = localStorage.getItem(LAST_KEY);
    const last = rawLast === null ? NaN : Number(rawLast);
    return {
      dismissals: Number.isFinite(dismissals) && dismissals > 0 ? Math.floor(dismissals) : 0,
      lastDismissedMs: Number.isFinite(last) ? last : null,
    };
  } catch {
    return { dismissals: 0, lastDismissedMs: null };
  }
}

/**
 * Tells someone signed in without a photo that their profile is incomplete.
 * Rendered by the page only when there is no photo; "Not now" snoozes it (see lib/profile/prompt.ts).
 * Renders nothing on the server and until mounted, so there is no flash and no hydration mismatch.
 */
export function ProfilePrompt({ className = "" }: { className?: string }) {
  const { t } = useI18n();
  const [show, setShow] = useState(false);

  useEffect(() => {
    setShow(showsProfilePrompt({ hasPhoto: false, ...readState(), nowMs: Date.now() }));
  }, []);

  function notNow() {
    setShow(false);
    try {
      localStorage.setItem(COUNT_KEY, String(readState().dismissals + 1));
      localStorage.setItem(LAST_KEY, String(Date.now()));
    } catch {
      /* private mode: hidden for this visit only */
    }
  }

  if (!show) return null;

  return (
    <section className={`brut-card p-5 sm:p-6 ${className}`} aria-labelledby="profile-prompt-heading">
      <h2 id="profile-prompt-heading" className="headline text-2xl">{t.home.profilePrompt.title}</h2>
      <p className="mt-2 text-sm leading-relaxed text-muted">{t.home.profilePrompt.body}</p>
      <div className="mt-5 flex flex-col gap-3 sm:flex-row">
        <Link href="/app/profile" className="brut-btn brut-btn-accent brut-btn-arrow w-full sm:w-auto">
          {t.home.profilePrompt.add}
        </Link>
        <button type="button" onClick={notNow} className="brut-btn brut-btn-quiet w-full text-muted hover:text-fg sm:w-auto">
          {t.home.profilePrompt.notNow}
        </button>
      </div>
    </section>
  );
}
