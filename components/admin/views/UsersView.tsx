import Link from "next/link";
import { AdminShell } from "@/components/AdminShell";
import { IconSearch } from "@/components/admin/icons";
import { fmtAgo, fmtInt, fmtUsd } from "@/lib/admin/format";
import { Avatar } from "@/components/admin/Avatar";
import { namePart } from "@/lib/admin/person";
import { STAGES, type AdminUserRow, type Stage } from "@/lib/admin/types";
import { STOPPED_AT } from "@/components/admin/stages";
import { remindAllUnconfirmed } from "@/app/admin/actions";

export const PAGE = 50;

function Badges({ u }: { u: AdminUserRow }) {
  return (
    <span className="flex flex-wrap items-center gap-1.5">
      <span className={`adm-chip ${u.plan === "plus" ? "adm-chip--dark" : "adm-chip--white"}`}>{u.plan === "plus" ? "Plus" : "Free"}</span>
      {u.stage && u.stage !== "returned" && <span className="adm-chip adm-chip--outline">{STOPPED_AT[u.stage]}</span>}
      {u.heavy && <span className="adm-chip adm-chip--lime">Heavy use</span>}
      {u.isAdmin && <span className="adm-chip adm-chip--outline">Admin</span>}
    </span>
  );
}

function Part({ value, hasProfile, className = "" }: { value: string; hasProfile: boolean; className?: string }) {
  const p = namePart(value, hasProfile);
  return <span className={`${p.muted ? "adm-label" : ""} ${className}`.trim()}>{p.text}</span>;
}

function Push({ on }: { on: boolean }) {
  return (
    <span className="inline-flex items-center gap-1.5" title={on ? "Push notifications on" : "No push device"}>
      <span className={`adm-dot${on ? "" : " adm-dot--off"}`} aria-hidden="true" />
      <span className="adm-label">{on ? "Push" : "No push"}</span>
    </span>
  );
}

function remindedNote(r: string): string {
  if (r === "nokey") return "Not sent: RESEND_API_KEY is not set in Vercel.";
  if (r === "unavailable") return "Not sent: migration 0026 is not applied.";
  const [sent, failed] = r.split("-").map(Number);
  return `Finish-setting-up email sent to ${sent} ${sent === 1 ? "person" : "people"}${failed ? `, ${failed} failed` : ""}. Anyone who already had it was skipped.`;
}

export function UsersView({ users, total, q, page, stage, reminded }: { users: AdminUserRow[]; total: number; q: string; page: number; stage?: Stage; reminded?: string }) {
  const pages = Math.max(1, Math.ceil(total / PAGE));
  const href = (p: number) => `/admin/users?${new URLSearchParams({ ...(q ? { q } : {}), ...(stage ? { stage } : {}), page: String(p) })}`;

  return (
    <AdminShell title="Users">
      <div className="mb-5 flex flex-wrap items-center gap-3">
        <form className="relative w-full sm:w-96" role="search" action="/admin/users">
          <span className="pointer-events-none absolute left-4 top-1/2 -translate-y-1/2 adm-muted">
            <IconSearch />
          </span>
          <label htmlFor="q" className="sr-only">
            Search by email or name
          </label>
          {stage && <input type="hidden" name="stage" value={stage} />}
          <input id="q" name="q" defaultValue={q} placeholder="Search email or name" className="adm-input" />
        </form>
        <span className="adm-label">
          {fmtInt(total)} {q || stage ? "matching" : "total"} · newest active first
        </span>
      </div>

      <nav className="mb-5 flex flex-wrap gap-2" aria-label="Where they stopped">
        {[undefined, ...STAGES].map((s) => (
          <Link
            key={s ?? "all"}
            href={`/admin/users?${new URLSearchParams({ ...(q ? { q } : {}), ...(s ? { stage: s } : {}) })}`}
            className="adm-pill adm-pill--sm"
            aria-current={s === stage ? "page" : undefined}
          >
            {s ? STOPPED_AT[s] : "Everyone"}
          </Link>
        ))}
      </nav>

      {reminded && <p className="adm-note mb-4">{remindedNote(reminded)}</p>}
      {stage === "signed_up" && total > 0 && (
        <form action={remindAllUnconfirmed} className="mb-5 flex flex-wrap items-center gap-3">
          <button className="adm-pill adm-pill--sm adm-pill--dark" type="submit">
            Email everyone who has not confirmed
          </button>
          <span className="adm-label">Each person gets it once. It links to sign-in, which sends a fresh code.</span>
        </form>
      )}

      {users.length === 0 ? (
        <div className="adm-card">
          <p className="adm-muted text-sm">{q ? `No one matches “${q}”.` : stage ? "No one is at this step." : "No users yet."}</p>
        </div>
      ) : (
        <>
          {/* desktop: a table */}
          <div className="adm-card hidden md:block" style={{ padding: "16px 8px" }}>
            <table className="adm-table">
              <thead>
                <tr>
                  <th>First name</th>
                  <th>Last name</th>
                  <th>Plan</th>
                  <th className="num">Readings</th>
                  <th className="num">7 days</th>
                  <th className="num">Cost, 30d</th>
                  <th className="num">Facts</th>
                  <th className="num">Open predictions</th>
                  <th>Last active</th>
                  <th>Push</th>
                </tr>
              </thead>
              <tbody>
                {users.map((u) => (
                  <tr key={u.id}>
                    <td>
                      <Link href={`/admin/users/${u.id}`} className="flex min-w-0 items-center gap-3">
                        <Avatar name={u.name} email={u.email} avatarUrl={u.avatarUrl} />
                        <span className="min-w-0">
                          <Part value={u.firstName} hasProfile={u.hasProfile} className="block max-w-[220px] truncate" />
                          <span className="adm-label block max-w-[220px] truncate">{u.email}</span>
                        </span>
                      </Link>
                    </td>
                    <td>
                      <Part value={u.lastName} hasProfile={u.hasProfile} className="block max-w-[200px] truncate" />
                    </td>
                    <td>
                      <Badges u={u} />
                    </td>
                    <td className="num">{fmtInt(u.readings)}</td>
                    <td className="num">{fmtInt(u.readings7d)}</td>
                    <td className="num">{fmtUsd(u.costUsd30d)}</td>
                    <td className="num">{fmtInt(u.facts)}</td>
                    <td className="num">{fmtInt(u.predictionsOpen)}</td>
                    <td className="whitespace-nowrap">{fmtAgo(u.lastActiveAt)}</td>
                    <td>
                      <Push on={u.hasPush} />
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          {/* phones: cards */}
          <ul className="flex flex-col gap-3 md:hidden">
            {users.map((u) => (
              <li key={u.id}>
                <Link href={`/admin/users/${u.id}`} className="adm-card block" style={{ padding: 16 }}>
                  <span className="flex items-center gap-3">
                    <Avatar name={u.name} email={u.email} avatarUrl={u.avatarUrl} />
                    <span className="min-w-0 flex-1">
                      {u.name ? <span className="block truncate">{u.name}</span> : <Part value="" hasProfile={u.hasProfile} className="block truncate" />}
                      <span className="adm-label block truncate">{u.email}</span>
                    </span>
                    <Push on={u.hasPush} />
                  </span>
                  <span className="mt-3 block">
                    <Badges u={u} />
                  </span>
                  <span className="mt-3 grid grid-cols-3 gap-2">
                    <span>
                      <span className="adm-label block">Readings</span>
                      <span className="adm-num adm-num--sm">{fmtInt(u.readings)}</span>
                    </span>
                    <span>
                      <span className="adm-label block">Cost, 30d</span>
                      <span className="adm-num adm-num--sm">{fmtUsd(u.costUsd30d)}</span>
                    </span>
                    <span>
                      <span className="adm-label block">Active</span>
                      <span className="adm-num adm-num--sm">{fmtAgo(u.lastActiveAt)}</span>
                    </span>
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        </>
      )}

      {pages > 1 && (
        <nav className="mt-5 flex items-center justify-center gap-2" aria-label="Pages">
          {page > 1 && (
            <Link href={href(page - 1)} className="adm-pill adm-pill--sm">
              Previous
            </Link>
          )}
          <span className="adm-label">
            Page {page} of {pages}
          </span>
          {page < pages && (
            <Link href={href(page + 1)} className="adm-pill adm-pill--sm">
              Next
            </Link>
          )}
        </nav>
      )}
    </AdminShell>
  );
}
