import { ConsoleShell } from "@/components/console-shell";
import { StudentRosterManagement } from "@/components/student-roster-management";

export const metadata = { title: "Student roster" };

export default function AdminStudentsPage() {
  return (
    <ConsoleShell scope="admin">
      <StudentRosterManagement />
    </ConsoleShell>
  );
}
