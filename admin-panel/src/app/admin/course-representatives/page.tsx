import { ConsoleShell } from "@/components/console-shell";
import { CourseRepresentativeManagement } from "@/components/course-representative-management";

export const dynamic = "force-dynamic";

export default function CourseRepresentativesPage() {
  return (
    <ConsoleShell scope="admin">
      <div className="page-intro">
        <div>
          <p className="eyebrow">ACADEMIC OPERATIONS</p>
          <h1>Course Representatives<span>.</span></h1>
          <p className="intro-copy">Assign representatives to specific classes, revoke access when responsibilities change, and retain the assignment history.</p>
        </div>
        <span className="environment-label"><span /> DATABASE-ENFORCED</span>
      </div>
      <section className="notice">
        <span className="notice-mark">i</span>
        <p><strong>Access is class-scoped.</strong> Only active Course Representative memberships in an institution you administer can be assigned. Revocation is permanent and recorded; assignment history cannot be deleted from this workflow.</p>
      </section>
      <CourseRepresentativeManagement />
    </ConsoleShell>
  );
}
