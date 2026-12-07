import Link from "next/link";
import { ConsoleShell } from "@/components/console-shell";

const metrics = [
  { label: "Institutions", detail: "Registered campus tenants", value: "—", tone: "violet", symbol: "▦" },
  { label: "Administrators", detail: "Privileged institution accounts", value: "—", tone: "cyan", symbol: "◈" },
  { label: "Student accounts", detail: "Platform-wide identities", value: "—", tone: "amber", symbol: "◎" },
  { label: "Privileged events", detail: "Recorded governance actions", value: "—", tone: "green", symbol: "⌁" },
];

const services = [
  { name: "Authentication", detail: "Supabase Auth and MFA", icon: "AU" },
  { name: "Database", detail: "Institution and academic records", icon: "DB" },
  { name: "File storage", detail: "Private class and profile assets", icon: "ST" },
  { name: "Edge functions", detail: "Trusted server-side workflows", icon: "EF" },
];

const governance = [
  { title: "Institution registry", detail: "Manage institution identity, status and platform boundaries.", href: "/super-admin/institutions", action: "Open registry" },
  { title: "Administrator access", detail: "Review privileged identities and revoke access when authorized.", href: "/super-admin/administrators", action: "Manage admins" },
  { title: "Access policies", detail: "Review platform roles, MFA requirements and permission boundaries.", href: "/super-admin/access-control", action: "Review policies" },
  { title: "Platform settings", detail: "Manage global configuration after the corresponding controls are implemented.", href: "/super-admin/settings", action: "Open settings" },
];

export function SuperAdminDashboard() {
  return (
    <ConsoleShell scope="super-admin">
      <div className="sa-heading">
        <div>
          <p className="sa-eyebrow">PLATFORM CONTROL PLANE</p>
          <h1>System overview<span>.</span></h1>
          <p className="sa-subtitle">A platform-wide view of institutions, privileged access, infrastructure dependencies and governance activity.</p>
        </div>
        <div className="sa-environment"><i /> GOVERNANCE CONSOLE</div>
      </div>

      <section className="sa-alert" aria-label="Live telemetry status">
        <span className="sa-alert-mark">i</span>
        <div><strong>Live platform telemetry is not connected.</strong><p>Counts, uptime, traffic and service health are deliberately shown as unavailable until trusted monitoring sources are connected. No operational values are fabricated.</p></div>
      </section>

      <section className="sa-metrics" aria-label="Platform metrics">
        {metrics.map((metric, index) => (
          <article className={`sa-metric sa-${metric.tone}`} key={metric.label}>
            <div className="sa-metric-top"><span>{metric.label}</span><span className="sa-metric-icon">{metric.symbol}</span></div>
            <strong>{metric.value}</strong>
            <div className="sa-metric-foot"><span>{metric.detail}</span><b>NOT CONNECTED</b></div>
            <span className="sa-metric-index">0{index + 1}</span>
          </article>
        ))}
      </section>

      <section className="sa-main-grid">
        <article className="sa-panel sa-traffic-panel">
          <div className="sa-panel-heading"><div><p className="sa-eyebrow">PLATFORM ACTIVITY</p><h2>Traffic and usage</h2></div><span className="sa-panel-tag">TELEMETRY OFFLINE</span></div>
          <div className="sa-chart-empty">
            <div className="sa-chart-grid"><span/><span/><span/><span/></div>
            <div className="sa-chart-center"><span className="sa-chart-symbol">⌁</span><strong>No activity stream</strong><p>Request volume, sign-ins and platform usage will appear when monitoring is connected.</p></div>
            <div className="sa-chart-axis"><span>00:00</span><span>06:00</span><span>12:00</span><span>18:00</span><span>NOW</span></div>
          </div>
        </article>

        <article className="sa-panel sa-health-panel">
          <div className="sa-panel-heading"><div><p className="sa-eyebrow">SYSTEM HEALTH</p><h2>Service status</h2></div><span className="sa-status-dot" /></div>
          <div className="sa-health-score"><strong>—</strong><span>HEALTH SCORE</span></div>
          <p className="sa-health-note">Health scoring requires verified uptime and service probes.</p>
          <div className="sa-health-legend"><span><i className="sa-dot-muted"/>Monitoring source</span><b>NOT CONNECTED</b></div>
          <div className="sa-health-legend"><span><i className="sa-dot-muted"/>Incident feed</span><b>NOT CONNECTED</b></div>
        </article>
      </section>

      <section className="sa-panel sa-services-panel">
        <div className="sa-panel-heading"><div><p className="sa-eyebrow">INFRASTRUCTURE</p><h2>Platform services</h2></div><span className="sa-panel-tag">4 DEPENDENCIES</span></div>
        <div className="sa-services-grid">
          {services.map((service, index) => (
            <article className="sa-service-card" key={service.name}>
              <div className={`sa-service-icon sa-service-${index}`}>{service.icon}</div>
              <div className="sa-service-title"><strong>{service.name}</strong><span><i/>Unverified</span></div>
              <p>{service.detail}</p>
              <div className="sa-service-foot"><span>HEALTH PROBE</span><b>NOT CONNECTED</b></div>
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
          <div className="sa-panel-heading"><div><p className="sa-eyebrow">SECURITY MONITORING</p><h2>Recent privileged activity</h2></div><span className="sa-panel-tag">AUDIT FEED</span></div>
          <div className="sa-activity-empty"><span>⌁</span><strong>Audit feed unavailable</strong><p>Privileged events will be listed here once the protected audit-event source is implemented and connected.</p><Link href="/super-admin/audit">Open audit logs ↗</Link></div>
        </article>
      </section>
    </ConsoleShell>
  );
}
