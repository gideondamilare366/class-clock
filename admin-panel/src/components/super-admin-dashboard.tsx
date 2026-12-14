import Link from "next/link";
import { ConsoleShell } from "@/components/console-shell";
import { createClient } from "@/lib/supabase/server";

export const dynamic = "force-dynamic";

function countLabel(count: number | null, failed: boolean) {
  return failed || count === null ? "—" : count.toLocaleString("en-NG");
}

function readableAction(value: string) {
  return value.replace(/_/g, " ").replace(/\b\w/g, (letter) => letter.toUpperCase());
}

function formatDate(value: string) {
  return new Intl.DateTimeFormat("en-NG", {
    dateStyle: "medium",
    timeStyle: "short",
    timeZone: "Africa/Lagos",
  }).format(new Date(value));
}

const governance = [
  { title: "Institution registry", detail: "Review institution identity, status and platform boundaries.", href: "/super-admin/institutions", action: "Open registry" },
  { title: "Administrator access", detail: "Review privileged identities and their institution scope.", href: "/super-admin/administrators", action: "Manage admins" },
  { title: "Access policies", detail: "Review platform roles, MFA requirements and permission boundaries.", href: "/super-admin/access-control", action: "Review policies" },
  { title: "Platform settings", detail: "Review global configuration and approved defaults.", href: "/super-admin/settings", action: "Open settings" },
];

export async function SuperAdminDashboard() {
  const supabase = await createClient();
  const [institutions, administrators, students, privilegedEvents, recentEvents, platformRoles] = await Promise.all([
    supabase.from("institutions").select("id", { count: "exact", head: true }),
    supabase.from("institution_memberships").select("id", { count: "exact", head: true })
      .eq("role", "admin").eq("status", "active"),
    supabase.from("institution_memberships").select("id", { count: "exact", head: true })
      .eq("role", "student").eq("status", "active"),
    supabase.from("super_admin_audit_summary").select("id", { count: "exact", head: true }),
    supabase.from("super_admin_audit_summary").select("id,action,entity_type,created_at,institution_id,institution_name,actor_role,actor_name")
      .order("created_at", { ascending: false }).limit(8),
    supabase.from("platform_roles").select("user_id", { count: "exact", head: true }).eq("role", "super_admin").is("revoked_at", null),
  ]);

  const countResults = [institutions, administrators, students, privilegedEvents, platformRoles];
  const countFailed = countResults.some((result) => Boolean(result.error));
  const auditFailed = Boolean(recentEvents.error);
  const metrics = [
    { label: "Institutions", detail: "Registered platform tenants", value: countLabel(institutions.count, Boolean(institutions.error)), tone: "violet", symbol: "▦" },
    { label: "Administrators", detail: "Active institution Admin memberships", value: countLabel(administrators.count, Boolean(administrators.error)), tone: "cyan", symbol: "◈" },
    { label: "Student memberships", detail: "Active institution student memberships", value: countLabel(students.count, Boolean(students.error)), tone: "amber", symbol: "◎" },
    { label: "Privileged events", detail: "Recorded audit events", value: countLabel(privilegedEvents.count, Boolean(privilegedEvents.error)), tone: "green", symbol: "⌁" },
  ];
  const events = recentEvents.data ?? [];
  const platformRoleCount = countLabel(platformRoles.count, Boolean(platformRoles.error));

  const services = [
    { name: "Supabase database", detail: "Authenticated, role-scoped data queries", icon: "DB", state: countFailed ? "CHECK REQUIRED" : "QUERY OK" },
    { name: "Role enforcement", detail: "AAL2 and Super Admin authorization", icon: "RB", state: "ENFORCED" },
    { name: "Platform roles", detail: "Active Super Admin grants", icon: "SA", state: platformRoleCount === "—" ? "UNAVAILABLE" : platformRoleCount + " ACTIVE" },
    { name: "Push scheduling", detail: "Cron and Vault configuration", icon: "NT", state: "NOT CONFIGURED" },
  ];

  return (
    <ConsoleShell scope="super-admin">
      <div className="sa-heading">
        <div>
          <p className="sa-eyebrow">PLATFORM CONTROL PLANE</p>
          <h1>System overview<span>.</span></h1>
          <p className="sa-subtitle">A live, platform-wide view of institutions, privileged access and governance activity.</p>
        </div>
        <div className="sa-environment"><i /> LIVE DATABASE</div>
      </div>

      <section className="sa-alert" aria-label="Platform data status">
        <span className="sa-alert-mark">i</span>
        <div><strong>{countFailed || auditFailed ? "Some platform data is unavailable." : "Database-backed governance data is connected."}</strong><p>Counts and recent audit events are read from Supabase under the Super Admin role and row-level security. Traffic analytics and uptime probes are not connected, so no health score is fabricated.</p></div>
      </section>

      <section className="sa-metrics" aria-label="Live platform metrics">
        {metrics.map((metric, index) => (
          <article className={`sa-metric sa-${metric.tone}`} key={metric.label}>
            <div className="sa-metric-top"><span>{metric.label}</span><span className="sa-metric-icon">{metric.symbol}</span></div>
            <strong>{metric.value}</strong>
            <div className="sa-metric-foot"><span>{metric.detail}</span><b>{countFailed ? "CHECK DATA" : "LIVE COUNT"}</b></div>
            <span className="sa-metric-index">0{index + 1}</span>
          </article>
        ))}
      </section>

      <section className="sa-main-grid">
        <article className="sa-panel sa-traffic-panel">
          <div className="sa-panel-heading"><div><p className="sa-eyebrow">PLATFORM ACTIVITY</p><h2>Traffic and usage</h2></div><span className="sa-panel-tag">ANALYTICS NOT CONNECTED</span></div>
          <div className="sa-chart-empty">
            <div className="sa-chart-grid"><span/><span/><span/><span/></div>
            <div className="sa-chart-center"><span className="sa-chart-symbol">⌁</span><strong>Usage analytics unavailable</strong><p>Request volume, sign-ins and platform usage need a verified monitoring source.</p></div>
            <div className="sa-chart-axis"><span>00:00</span><span>06:00</span><span>12:00</span><span>18:00</span><span>NOW</span></div>
          </div>
        </article>

        <article className="sa-panel sa-health-panel">
          <div className="sa-panel-heading"><div><p className="sa-eyebrow">ACCESS GOVERNANCE</p><h2>Privileged roles</h2></div><span className="sa-status-dot" /></div>
          <div className="sa-health-score"><strong>{platformRoleCount}</strong><span>ACTIVE SUPER ADMINS</span></div>
          <p className="sa-health-note">Platform roles are read from the protected platform_roles table. Grant and revocation actions remain owner-controlled until the provisioning workflow is connected.</p>
          <div className="sa-health-legend"><span><i className="sa-dot-muted"/>AAL2 requirement</span><b>ENFORCED</b></div>
          <div className="sa-health-legend"><span><i className="sa-dot-muted"/>Institution scope</span><b>RLS PROTECTED</b></div>
        </article>
      </section>

      <section className="sa-panel sa-services-panel">
        <div className="sa-panel-heading"><div><p className="sa-eyebrow">PLATFORM CONTROLS</p><h2>Service and security status</h2></div><span className="sa-panel-tag">LIVE CHECKS</span></div>
        <div className="sa-services-grid">
          {services.map((service, index) => (
            <article className="sa-service-card" key={service.name}>
              <div className={`sa-service-icon sa-service-${index}`}>{service.icon}</div>
              <div className="sa-service-title"><strong>{service.name}</strong><span><i/>{service.state}</span></div>
              <p>{service.detail}</p>
              <div className="sa-service-foot"><span>STATUS</span><b>{service.state}</b></div>
            </article>
          ))}
        </div>
      </section>

      <section className="sa-bottom-grid">
        <article className="sa-panel">
          <div className="sa-panel-heading"><div><p className="sa-eyebrow">GOVERNANCE</p><h2>Control centre</h2></div><span className="sa-panel-tag">ROLE RESTRICTED</span></div>
          <div className="sa-governance-list">
            {governance.map((item, index) => (
              <Link href={item.href} className="sa-governance-link" key={item.href}>
                <span className="sa-governance-number">0{index + 1}</span>
                <span className="sa-governance-copy"><strong>{item.title}</strong><small>{item.detail}</small></span>
                <span className="sa-governance-action">{item.action} ↗</span>
              </Link>
            ))}
          </div>
        </article>

        <article className="sa-panel sa-activity-panel">
          <div className="sa-panel-heading"><div><p className="sa-eyebrow">SECURITY MONITORING</p><h2>Recent privileged activity</h2></div><span className="sa-panel-tag">{auditFailed ? "FEED UNAVAILABLE" : "LIVE AUDIT FEED"}</span></div>
          {auditFailed ? (
            <div className="sa-activity-empty"><span>!</span><strong>Audit feed unavailable</strong><p>The protected audit query failed. Review the Super Admin audit read policy.</p><Link href="/super-admin/audit">Open audit logs ↗</Link></div>
          ) : events.length ? (
            <div className="sa-governance-list">
              {events.map((event) => (
                <div className="sa-governance-link" key={event.id}>
                  <span className="sa-governance-number">•</span>
                  <span className="sa-governance-copy"><strong>{readableAction(event.action)}</strong><small>{readableAction(event.entity_type)} · {event.institution_name ?? "Platform"} · {event.actor_name ?? readableAction(event.actor_role)} · {formatDate(event.created_at)}</small></span>
                  <span className="sa-governance-action">AUDIT</span>
                </div>
              ))}
            </div>
          ) : (
            <div className="sa-activity-empty"><span>⌁</span><strong>No privileged events yet</strong><p>Verified governance actions will appear here when the first platform event is recorded.</p><Link href="/super-admin/audit">Open audit logs ↗</Link></div>
          )}
        </article>
      </section>
    </ConsoleShell>
  );
}
