import { ConsoleShell } from "@/components/console-shell";
import { StudentMatricVerification } from "@/components/student-matric-verification";

export const metadata = { title: "Matric verification" };

export default function AdminStudentsPage() {
  return <ConsoleShell scope="admin"><StudentMatricVerification /></ConsoleShell>;
}
