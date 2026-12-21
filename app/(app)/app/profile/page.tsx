import { redirect } from "next/navigation";
import { getBirthProfile, timeKnownOf } from "@/lib/data/birthProfile";
import { approxFromTime } from "@/lib/profiles/birth";
import { IntakeForm } from "@/components/IntakeForm";
import { KnowledgeList } from "@/components/KnowledgeList";
import { createServerSupabase } from "@/lib/supabase/server";
import { loadFacts } from "@/lib/facts/store";
import { loadMemories, loadPredictions } from "@/lib/memory/store";
import { saveIntake } from "../intake/actions";
import { ScreenHeader } from "@/components/ScreenHeader";
import { LanguagePicker } from "@/components/LanguagePicker";
import { ChartNamesPicker } from "@/components/ChartNamesPicker";
import { HomePlacePicker } from "@/components/HomePlacePicker";
import { loadResidences } from "@/lib/profiles/residence";
import { SponsorCard } from "@/components/SponsorCard";
import { loadReadingLanguage } from "@/lib/astrology/language";
import { getI18n } from "@/lib/i18n/server";
import { authErrorMessage } from "@/lib/i18n/errors";
import { Notice } from "@/components/Notice";
import { sendResetCodeForMe } from "@/app/(auth)/actions";

export default async function ProfilePage({ searchParams }: { searchParams: Promise<{ password?: string; error?: string }> }) {
  const sp = await searchParams;
  const p = await getBirthProfile();
  if (!p) redirect("/app/intake");
  // None of these throw: no table yet, or a failed read, is an empty list.
  const db = await createServerSupabase();
  const i18n = await getI18n();
  const { t } = i18n;
  const [{ facts }, { memories }, { predictions }, language, residences] = await Promise.all([
    loadFacts(db, 100),
    loadMemories(db, 50),
    loadPredictions(db, 100),
    loadReadingLanguage(db),
    loadResidences(db),
  ]);

  return (
    <div className="h-full overflow-y-auto">
      <div className="mx-auto flex min-h-full max-w-md flex-col justify-center px-5 py-8">
        <div className="mb-8">
          <ScreenHeader
            eyebrow={t.profile.eyebrow}
            title={t.profile.title}
            arrow
            blurb={t.profile.blurb}
          />
          <a href="/api/kundli" className="brut-btn brut-btn-secondary mt-5 px-4 py-2.5 text-sm">
            <svg width="15" height="15" viewBox="0 0 24 24" fill="none"><path d="M12 3v12m0 0l-4-4m4 4l4-4M4 17v2a2 2 0 002 2h12a2 2 0 002-2v-2" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>
            {t.profile.kundli}
          </a>
          <LanguagePicker initial={language} />
          <ChartNamesPicker />
          <HomePlacePicker initial={residences.filter((r) => r.id).map((r) => ({ id: r.id!, place_name: r.placeName, since_year: r.sinceYear ?? null }))} />
          <form action={sendResetCodeForMe} className="mt-6 border-t border-rule pt-5">
            <p className="eyebrow">{t.profile.passwordTitle}</p>
            {sp.password === "changed" && <Notice tone="info" className="mt-3">{t.profile.passwordChanged}</Notice>}
            {sp.password === "noEmail" && <Notice className="mt-3">{t.profile.passwordNoEmail}</Notice>}
            {sp.error && <Notice className="mt-3">{authErrorMessage(i18n, sp.error)}</Notice>}
            <p className="mt-2 text-sm text-muted">{t.profile.passwordBody}</p>
            <button className="brut-btn brut-btn-secondary mt-3 px-4 py-2.5 text-sm">{t.profile.changePassword}</button>
          </form>
        </div>
        <div className="brut-card p-5 sm:p-6">
          <IntakeForm
            action={saveIntake}
            ownName
            initial={{
              firstName: p.first_name,
              lastName: p.last_name,
              birthDate: p.birth_date,
              birthTime: String(p.birth_time).slice(0, 5),
              placeName: p.place_name,
              lat: p.lat,
              lng: p.lng,
              timezone: p.timezone,
              birthTimeKnown: timeKnownOf(p),
              birthTimeApprox: timeKnownOf(p) ? null : approxFromTime(p.birth_time),
              avatarUrl: p.avatar_url,
            }}
          />
        </div>
        <KnowledgeList initial={facts} summaries={memories} predictions={predictions} />
        <SponsorCard placement="profile" className="mt-8" />
      </div>
    </div>
  );
}
