import Link from "next/link";
import { ConsoleShell } from "@/components/console-shell";
import { createClient } from "@/lib/supabase/server";
import { requireInstitutionAdminAccess } from "@/lib/auth/authorization";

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

export async function Dashboard() {
  const access = await requireInstitutionAdminAccess();
  const supabase = await createClient();
  const institutionIds = [...new Set(access.memberships.map((membership) => membership.institution_id))];

  const [students, departments, courses, scheduled, activity] = await Promise.all([
    supabase.from("institution_memberships").select("id", { count: "exact", head: true })
      .in("institution_id", institutionIds).eq("role", "student").eq("status", "active"),
    supabase.from("departments").select("id", { count: "exact", head: true })
      .in("institution_id", institutionIds).eq("status", "active"),
    supabase.from("courses").select("id", { count: "exact", head: true })
      .in("institution_id", institutionIds).eq("status", "active"),
    supabase.from("timetable_entries").select("id", { count: "exact", head: true })
      .in("institution_id", institutionIds),
    supabase.from("audit_logs").select("id,action,entity_type,created_at")
      .in("institution_id", institutionIds).order("created_at", { ascending: false }).limit(6),
  ]);

  const failed = [students, departments, courses, scheduled].some((result) => Boolean(result.error));
  const activityFailed = Boolean(activity.error);
  const metrics = [
    { label: "Students", value: countLabel(students.count, Boolean(students.error)), note: "Active student memberships" },
    { label: "Departments", value: countLabel(departments.count, Boolean(departments.error)), note: "Active departments in your scope" },
    { label: "Courses", value: countLabel(courses.count, Boolean(courses.error)), note: "Active institution courses" },
    { label: "Scheduled classes", value: countLabel(scheduled.count, Boolean(scheduled.error)), note: "Timetable entries in your scope" },
  ];
  const events = activity.data ?? [];

  return (
    <ConsoleShell scope="admin">
      <div className="page-intro">
        <div>
          <p className="eyebrow">ADMINISTRATION</p>
          <h1>Academic operations<span>.</span></h1>
          <p className="intro-copy">A live, institution-scoped view of the academic records and schedules assigned to your administration.</p>
        </div>
        <span className="environment-label"><span /> LIVE DATABASE</span>
      </div>

      <section className="notice" aria-label="Data scope">
        <span className="notice-mark">i</span>
        <p><strong>Institution-scoped data.</strong> Counts are read from Supabase using your active Admin memberships and database row-level security. {failed ? "One or more metric queries could not be completed; unavailable values are shown as dashes." : "No records are invented or shown outside your authorized institution scope."}</p>
      </section>

      <section className="metric-grid" aria-label="Live workspace metrics">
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
            <div><p className="eyebrow">ACADEMIC RECORDS</p><h2>Operational areas</h2></div>
            <span className="panel-code">01 / CAMPUS</span>
          </div>
          <div className="area-list">
            <Link href="/admin/students"><span>01</span><strong>Student records</strong><small>Identity and academic status</small><b>↗</b></Link>
            <Link href="/admin/departments"><span>02</span><strong>Departments</strong><small>Academic structure</small><b>↗</b></Link>
            <Link href="/admin/courses"><span>03</span><strong>Course catalogue</strong><small>Course and assignment records</small><b>↗</b></Link>
            <Link href="/admin/timetables"><span>04</span><strong>Timetable control</strong><small>Scheduling and publication</small><b>↗</b></Link>
          </div>
        </section>

        <section className="surface-panel secondary-panel">
          <div className="panel-heading">
            <div><p className="eyebrow">ACCESS BOUNDARY</p><h2>Scoped administration</h2></div>
          </div>
          <p className="milestone-copy">Your account can access only institutions where it has an active Admin membership. Super Admin governance is handled in its separate console and cannot be granted through this workspace.</p>
          <div className="milestone-foot"><span className="milestone-line" /><span>SERVER-SIDE ROLE CHECKS</span></div>
        </section>
      </div>

      <section className="surface-panel activity-panel">
        <div className="panel-heading">
          <div><p className="eyebrow">AUDIT TRAIL</p><h2>Recent administration</h2></div>
          <span className="panel-code">{activityFailed ? "FEED UNAVAILABLE" : "LIVE AUDIT FEED"}</span>
        </div>
        {activityFailed ? (
          <div className="empty-state"><span className="empty-symbol">!</span><div><strong>Audit activity could not be loaded</strong><p>Refresh later or ask the project owner to review the audit read policy.</p></div></div>
        ) : events.length ? (
          <div className="boundary-list">
            {events.map((event, index) => (
              <div key={event.id}><span className="boundary-number">0{index + 1}</span><p><strong>{readableAction(event.action)}</strong><small>{readableAction(event.entity_type)} · {formatDate(event.created_at)}</small></p><span className="boundary-access">AUDIT</span></div>
            ))}
          </div>
        ) : (
          <div className="empty-state"><span className="empty-symbol">—</span><div><strong>No audit events yet</strong><p>Institution-scoped actions will appear here after the first verified administrative operation.</p></div></div>
        )}
      </section>
    </ConsoleShell>
  );
}
