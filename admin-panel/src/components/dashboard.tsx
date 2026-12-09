import Link from "next/link";
import { ConsoleShell } from "@/components/console-shell";
import type { ConsoleScope } from "@/lib/navigation";

const adminMetrics = [
  { label: "Students", value: "—", note: "Awaiting approved student records" },
  { label: "Departments", value: "—", note: "Institution structure not connected" },
  { label: "Courses", value: "—", note: "Course catalogue not connected" },
  { label: "Scheduled classes", value: "—", note: "Timetable records not connected" },
];

const governanceMetrics = [
  { label: "Institutions", value: "—", note: "No platform data source" },
  { label: "Administrators", value: "—", note: "Identity provider not connected" },
  { label: "Active roles", value: "4", note: "Defined in the architecture only" },
  { label: "Privileged events", value: "—", note: "Audit service not connected" },
];

export function Dashboard({ scope }: { scope: ConsoleScope }) {
  const isSuper = scope === "super-admin";
  const metrics = isSuper ? governanceMetrics : adminMetrics;
  const title = isSuper ? "Platform overview" : "Academic operations";
  const subtitle = isSuper
    ? "A controlled view of institution access, platform configuration and privileged activity."
    : "A focused workspace for the academic records and schedules your administration is responsible for.";

  return (
    <ConsoleShell scope={scope}>
      <div className="page-intro">
        <div>
          <p className="eyebrow">{isSuper ? "PLATFORM GOVERNANCE" : "ADMINISTRATION"}</p>
          <h1>{title}<span>.</span></h1>
          <p className="intro-copy">{subtitle}</p>
        </div>
        <span className="environment-label"><span /> PREVIEW ENVIRONMENT</span>
      </div>

      <section className="notice" aria-label="Environment limitation">
        <span className="notice-mark">i</span>
        <p><strong>{isSuper ? "Platform governance boundary." : "Limited operational workflows."}</strong> {isSuper
          ? "Super Admin remains a separate platform role with its existing institution-wide authority and audit boundary. Institution-management changes are not part of the FUADSI pilot."
          : "Matric verification and Course Representative assignment/revocation are available through protected workflows. Timetable draft and publication controls are also available to authorized administrators. Summary metrics remain blank until approved institutional records and dashboard aggregates are provisioned. No real student roster has been imported."}</p>
      </section>

      <section className="metric-grid" aria-label="Workspace metrics">
        {metrics.map((metric, index) => (
          <article className="metric-card" key={metric.label}>
            <div className="metric-top"><span>{metric.label}</span><span className="metric-index">0{index + 1}</span></div>
            <strong className="metric-value">{metric.value}</strong>
            <p>{metric.note}</p>
          </article>
        ))}
      </section>

      <div className="dashboard-grid">
        <section className="surface-panel primary-panel">
          <div className="panel-heading">
            <div><p className="eyebrow">{isSuper ? "CONTROL PLANE" : "ACADEMIC RECORDS"}</p><h2>{isSuper ? "Governance boundaries" : "Operational areas"}</h2></div>
            <span className="panel-code">01 / {isSuper ? "SYSTEM" : "CAMPUS"}</span>
          </div>
          {isSuper ? (
            <div className="boundary-list">
              <div><span className="boundary-number">01</span><p><strong>Institution scope</strong><small>Platform-wide configuration and institution boundaries.</small></p><span className="boundary-access">SUPER ADMIN</span></div>
              <div><span className="boundary-number">02</span><p><strong>Administrator identity</strong><small>Provisioning and revocation of privileged accounts.</small></p><span className="boundary-access">SUPER ADMIN</span></div>
              <div><span className="boundary-number">03</span><p><strong>Operational records</strong><small>Students, courses and timetables remain with Admin.</small></p><span className="boundary-access">ADMIN</span></div>
              <div><span className="boundary-number">04</span><p><strong>Assigned course work</strong><small>Course Representatives are limited to assigned courses.</small></p><span className="boundary-access">COURSE REP</span></div>
            </div>
          ) : (
            <div className="area-list">
              <Link href="/admin/students"><span>01</span><strong>Student records</strong><small>Identity and academic status</small><b>↗</b></Link>
              <Link href="/admin/departments"><span>02</span><strong>Departments</strong><small>Academic structure</small><b>↗</b></Link>
              <Link href="/admin/courses"><span>03</span><strong>Course catalogue</strong><small>Course and assignment records</small><b>↗</b></Link>
              <Link href="/admin/timetables"><span>04</span><strong>Timetable control</strong><small>Scheduling and publication</small><b>↗</b></Link>
            </div>
          )}
        </section>

        <section className="surface-panel secondary-panel">
          <div className="panel-heading">
            <div><p className="eyebrow">NEXT MILESTONE</p><h2>{isSuper ? "Secure the control plane" : "Connect the data boundary"}</h2></div>
          </div>
          <p className="milestone-copy">{isSuper
            ? "Super Admin capabilities must be enforced by trusted server-side policy, never by a hidden navigation item or client-side role switch."
            : "Protected identity, representative and timetable workflows are available. Dashboard totals remain intentionally unpopulated until their institution-scoped data sources and aggregate queries are approved and connected."}</p>
          <div className="milestone-foot"><span className="milestone-line" /><span>{isSuper ? "AUTHORIZATION FIRST" : "SCHEMA BEFORE UI DATA"}</span></div>
        </section>
      </div>

      <section className="surface-panel activity-panel">
        <div className="panel-heading">
          <div><p className="eyebrow">TRACEABILITY</p><h2>{isSuper ? "Privileged activity" : "Recent administration"}</h2></div>
          <span className="panel-code">LIVE FEED UNAVAILABLE</span>
        </div>
        <div className="empty-state">
          <span className="empty-symbol">—</span>
          <div><strong>No activity source connected</strong><p>Events will appear here only after authenticated actors, server-side event recording and protected audit storage are implemented.</p></div>
        </div>
      </section>
    </ConsoleShell>
  );
}
