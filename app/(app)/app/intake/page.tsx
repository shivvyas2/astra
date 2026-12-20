import { IntakeForm } from "@/components/IntakeForm";
import { saveIntake } from "./actions";
import { ScreenHeader } from "@/components/ScreenHeader";
import { getI18n } from "@/lib/i18n/server";
import { createServerSupabase } from "@/lib/supabase/server";

export default async function IntakePage() {
  const { t } = await getI18n();
  // The page opens for anyone signed in, including someone who already has a
  // profile; their saved name is what the server compares against, so the
  // form's own check must compare against it too.
  const { data: saved } = await (await createServerSupabase()).from("birth_profiles").select("first_name, last_name").maybeSingle();
  const storedName = saved ? { firstName: String(saved.first_name ?? ""), lastName: String(saved.last_name ?? "") } : null;
  return (
    <div className="h-full overflow-y-auto">
      <div className="mx-auto flex min-h-full max-w-md flex-col justify-center px-5 py-8">
        <div className="mb-8">
          <ScreenHeader
            eyebrow={t.intake.eyebrow}
            title={t.intake.title}
            arrow
            blurb={t.intake.blurb}
          />
        </div>
        <div className="brut-card p-5 sm:p-6">
          <IntakeForm action={saveIntake} ownName storedName={storedName} />
        </div>
      </div>
    </div>
  );
}
