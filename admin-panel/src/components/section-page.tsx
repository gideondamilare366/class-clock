import Link from "next/link";
import { ConsoleShell } from "@/components/console-shell";
import { adminNavigation, getSectionTitle, superAdminNavigation, type ConsoleScope } from "@/lib/navigation";

const sectionDetails: Record<string, { purpose: string; boundary: string; next: string }> = {
  students: {
    purpose: "Review student identities, academic levels, enrolment status and department relationships.",
    boundary: "Operational Admin access. Student self-service data remains owned by the student account and protected by its own policies.",
    next: "Inspect the existing student identity and profile schema before defining list, search, import or status-change operations.",
  },
  departments: {
    purpose: "Maintain the institution's academic structure and the department-to-course relationships.",
    boundary: "Admin may manage approved operational structure. Platform-wide institution provisioning remains Super Admin-only.",
    next: "Confirm the institution's canonical department identifiers and relationships before creating or editing records.",
  },
  courses: {
    purpose: "Maintain course codes, titles, units, semester metadata and approved course assignments.",
    boundary: "Admin manages institutional course records. Course Representatives are restricted to courses explicitly assigned to them.",
    next: "Define course ownership, representative assignment and semester rules before enabling mutations.",
  },
  timetables: {
    purpose: "Coordinate class schedules, detect conflicts and control publication to student workspaces.",
    boundary: "Publishing is a privileged operation. A published schedule must have an accountable actor and an auditable change history.",
    next: "Agree the academic calendar, timezone, room model, recurrence rules and conflict policy.",
  },
  examinations: {
    purpose: "Coordinate examination periods, venue details, timetable publication and schedule changes.",
    boundary: "Only authorized academic administrators may publish or amend official examination schedules.",
    next: "Confirm examination data ownership, calendar rules, approval steps and conflict validation.",
  },
  opportunities: {
    purpose: "Review, verify, approve, publish and expire student opportunities such as scholarships, internships, hackathons, competitions and fellowships.",
    boundary: "Institution Admins may moderate opportunities for their institution. Platform-wide listings require Super Admin authority. Students' bookmarks and application notes remain private to each student.",
    next: "Connect a verified opportunity data contract, institution-scoped RLS policies, source URL validation, moderation audit events and student-owned bookmark/application records before enabling publishing.",
  },
  announcements: {
    purpose: "Prepare and publish targeted academic notices to approved student or departmental audiences.",
    boundary: "Audience selection and publishing rights must be checked on the server. Drafting is not the same as publishing.",
    next: "Define supported audiences, scheduling, expiry, edit history and notification delivery before connecting channels.",
  },
  audit: {
    purpose: "Inspect attributable administrative actions, including actor, action, target and timestamp.",
    boundary: "Audit records must be append-only for ordinary administrators and protected from unauthorized alteration.",
    next: "Design server-side event capture and retention before showing audit records as authoritative.",
  },
  institutions: {
    purpose: "Manage institution registration, tenant boundaries and institution-level lifecycle.",
    boundary: "Super Admin only. Institution access must be isolated at the database and service layer.",
    next: "Confirm whether the product is single-institution or multi-tenant before designing tenant provisioning.",
  },
  administrators: {
    purpose: "Provision, suspend and review administrative identities and their assigned scope.",
    boundary: "Super Admin only. No administrator may grant themselves higher privileges.",
    next: "Connect a verified identity provider and define invitation, recovery, revocation and approval flows.",
  },
  "access-control": {
    purpose: "Define role permissions and scope boundaries for Super Admin, Admin, Course Representative and Student.",
    boundary: "Role changes require server-side authorization, deliberate confirmation and a protected audit event.",
    next: "Translate the approved role matrix into database policies and server-side permission checks.",
  },
  settings: {
    purpose: "Configure platform-wide behaviour, security defaults and approved institution settings.",
    boundary: "Super Admin-only settings must never be writable from a client-controlled role selector.",
    next: "Separate platform settings from institution settings and document which changes require additional approval.",
  },
};

export function SectionPage({ scope, section }: { scope: ConsoleScope; section: string }) {
  const isSuper = scope === "super-admin";
  const nav = isSuper ? superAdminNavigation : adminNavigation;
  const item = getSectionTitle(scope, section);
  const detail = sectionDetails[section];

  if (!item || !detail) {
    return (
      <ConsoleShell scope={scope}>
        <div className="page-intro"><div><p className="eyebrow">NOT FOUND</p><h1>Section unavailable<span>.</span></h1><p className="intro-copy">This route is not part of the approved {isSuper ? "Super Admin" : "Admin"} navigation.</p></div></div>
        <Link className="back-link" href={isSuper ? "/super-admin" : "/admin"}>← Return to overview</Link>
      </ConsoleShell>
    );
  }

  return (
    <ConsoleShell scope={scope}>
      <div className="page-intro">
        <div><p className="eyebrow">{isSuper ? "PLATFORM GOVERNANCE" : "ACADEMIC OPERATIONS"}</p><h1>{item.label}<span>.</span></h1><p className="intro-copy">{item.description}. {detail.purpose}</p></div>
        <span className="environment-label"><span /> PREVIEW ENVIRONMENT</span>
      </div>
      <section className="notice"><span className="notice-mark">i</span><p><strong>Not connected to live data.</strong> This screen is an architecture-backed interface foundation. No records are being read, created, edited or deleted.</p></section>
      <section className="surface-panel section-overview">
        <p className="eyebrow">RESPONSIBILITY BOUNDARY</p>
        <h2>Who owns this area?</h2>
        <p>{detail.boundary}</p>
      </section>
      <section className="surface-panel section-workspace">
        <div className="panel-heading"><div><p className="eyebrow">WORKSPACE</p><h2>{item.label} workspace</h2></div><span className="panel-code">AWAITING DATA CONTRACT</span></div>
        <div className="empty-state large-empty"><span className="empty-symbol">—</span><div><strong>No records loaded</strong><p>The database schema and authorization rules must be verified before this workspace can display or mutate records.</p></div></div>
      </section>
      <section className="surface-panel next-step">
        <p className="eyebrow">IMPLEMENTATION GATE</p><h2>Required before functionality</h2><p>{detail.next}</p>
      </section>
      <div className="section-footer-links">{nav.filter((link) => link.href !== item.href).slice(0, 3).map((link) => <Link href={link.href} key={link.href}>{link.label} ↗</Link>)}</div>
    </ConsoleShell>
  );
}
