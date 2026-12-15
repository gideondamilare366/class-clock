"use client";
import type { ReactNode } from "react";
import { useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { Fragment } from "react";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { adminNavigation, superAdminNavigation, type ConsoleScope } from "@/lib/navigation";

type ConsoleShellProps = {
  scope: ConsoleScope;
  children: ReactNode;
};

export function ConsoleShell({ scope, children }: ConsoleShellProps) {
  const pathname = usePathname();
  const [signingOut, setSigningOut] = useState(false);
  const [signOutError, setSignOutError] = useState("");
  const isSuperAdmin = scope === "super-admin";
  const items = isSuperAdmin ? superAdminNavigation : adminNavigation;
  const title = isSuperAdmin ? "Super Admin" : "Administration";

  async function signOut() {
    setSigningOut(true);
    setSignOutError("");
    try {
      const { error } = await createClient().auth.signOut();
      if (error) throw error;
      window.location.assign("/login");
    } catch {
      setSigningOut(false);
      setSignOutError("Sign out failed. Check your connection and try again.");
    }
  }

  return (
    <div className="console-frame">
      <aside className="sidebar">
        <Link className="brand" href={isSuperAdmin ? "/super-admin" : "/admin"} aria-label="Class Clock console home">
          <span className="brand-mark" aria-hidden="true"><span /></span>
          <span className="brand-word">class<span>clock</span></span>
        </Link>
        <div className="workspace-label">{title}</div>
        <nav className="primary-nav" aria-label={title + " navigation"}>
          {items.map((item, index) => {
            const active = pathname === item.href || (item.href !== "/super-admin" && item.href !== "/admin" && pathname.startsWith(item.href + "/"));
            return (
              <Fragment key={item.href}>
                {isSuperAdmin && item.group && (index === 0 || items[index - 1]?.group !== item.group) ? <div className="nav-group-label">{item.group}</div> : null}
                <Link className={active ? "nav-link active" : "nav-link"} href={item.href} aria-current={active ? "page" : undefined}>
                  <span className="nav-index">{String(index + 1).padStart(2, "0")}</span>
                  <span>{item.label}</span>
                </Link>
              </Fragment>
            );
          })}
        </nav>
        <div className="sidebar-bottom">
          <div className="sidebar-note">
            <span className="note-rule" />
            <p>{isSuperAdmin ? "Govern the platform. Protect every boundary." : "Keep academic operations clear and accountable."}</p>
          </div>
          <p className="scope-boundary">Separate role previews. Navigation does not grant access.</p>
          <div className="identity-row">
            <span className="identity-avatar">CC</span>
            <span><strong>Console access</strong><small>Verified session required</small></span>
          </div>
        </div>
      </aside>
      <div className="main-column">
        <header className="topbar">
          <div className="topbar-context"><span>CLASS CLOCK</span><span className="context-divider">/</span><strong>{title}</strong></div>
          <div className="topbar-state"><span className="state-dot" /> RBAC protected <span className="topbar-divider" /> {isSuperAdmin ? "Monitoring not connected" : "Data workflows pending"}</div>
          <button className="signout-button" type="button" onClick={() => void signOut()} disabled={signingOut}>
            {signingOut ? "Signing out…" : "Sign out"}
          </button>
        </header>
        {signOutError ? <p className="signout-error" role="alert" aria-live="polite">{signOutError}</p> : null}
        <main className="content">{children}</main>
        <footer className="footer"><span>CLASS CLOCK</span><span>Administration workspace · Foundation build</span></footer>
      </div>
    </div>
  );
}
