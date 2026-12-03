"use client";
import type { ReactNode } from "react";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { adminNavigation, superAdminNavigation, type ConsoleScope } from "@/lib/navigation";

type ConsoleShellProps = {
  scope: ConsoleScope;
  children: ReactNode;
};

export function ConsoleShell({ scope, children }: ConsoleShellProps) {
  const pathname = usePathname();
  const isSuperAdmin = scope === "super-admin";
  const items = isSuperAdmin ? superAdminNavigation : adminNavigation;
  const title = isSuperAdmin ? "Super Admin" : "Administration";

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
            const active = pathname === item.href;
            return (
              <Link className={active ? "nav-link active" : "nav-link"} href={item.href} key={item.href} aria-current={active ? "page" : undefined}>
                <span className="nav-index">{String(index + 1).padStart(2, "0")}</span>
                <span>{item.label}</span>
              </Link>
            );
          })}
        </nav>
        <div className="sidebar-bottom">
          <div className="sidebar-note">
            <span className="note-rule" />
            <p>{isSuperAdmin ? "Govern the platform. Protect every boundary." : "Keep academic operations clear and accountable."}</p>
          </div>
          <Link className="scope-switch" href={isSuperAdmin ? "/admin" : "/super-admin"}>
            <span className="scope-switch-label">{isSuperAdmin ? "Operational console" : "Platform governance"}</span>
            <span aria-hidden="true">↗</span>
          </Link>
          <div className="identity-row">
            <span className="identity-avatar">CC</span>
            <span><strong>Console preview</strong><small>Not authenticated</small></span>
          </div>
        </div>
      </aside>
      <div className="main-column">
        <header className="topbar">
          <div className="topbar-context"><span>CLASS CLOCK</span><span className="context-divider">/</span><strong>{title}</strong></div>
          <div className="topbar-state"><span className="state-dot" /> Architecture preview <span className="topbar-divider" /> Backend not connected</div>
        </header>
        <main className="content">{children}</main>
        <footer className="footer"><span>CLASS CLOCK</span><span>Administration workspace · Foundation build</span></footer>
      </div>
    </div>
  );
}
