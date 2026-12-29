"use client";

import { useState } from "react";
import { initials } from "@/lib/admin/format";
import { safeAvatarUrl } from "@/lib/admin/person";

/**
 * A person's picture in the admin's avatar circle. Falls back to their
 * initials when there is no https address or the picture does not load.
 * A picture in the server's HTML can fail before React attaches onError, so
 * the ref checks for that once it mounts.
 * The name is printed beside it, so the image has no alt text.
 */
export function Avatar({ name, email, avatarUrl, size = "md" }: { name: string; email: string; avatarUrl?: string | null; size?: "md" | "lg" }) {
  const src = safeAvatarUrl(avatarUrl);
  const [failed, setFailed] = useState<string | null>(null);
  const px = size === "lg" ? 84 : 40;
  return (
    <span className={`adm-avatar${size === "lg" ? " adm-avatar--lg" : ""}`} aria-hidden="true">
      {src && failed !== src ? (
        // eslint-disable-next-line @next/next/no-img-element -- a small public file; next/image would route it through the optimiser
        <img ref={(el) => { if (el?.complete && el.naturalWidth === 0) setFailed(src); }} src={src} alt="" width={px} height={px} loading="lazy" decoding="async" referrerPolicy="no-referrer" onError={() => setFailed(src)} />
      ) : (
        initials(name, email)
      )}
    </span>
  );
}
