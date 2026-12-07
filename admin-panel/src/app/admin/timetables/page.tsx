import { ConsoleShell } from "@/components/console-shell";
import { TimetableWorkspace } from "@/components/timetable-workspace";

export const metadata = { title: "Timetable control" };

export default function TimetablesPage() {
  return <ConsoleShell scope="admin"><TimetableWorkspace /></ConsoleShell>;
}
