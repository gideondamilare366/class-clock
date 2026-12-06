import { StudentWorkspace } from "@/features/workspace/components/student-workspace";
import { requireStudentWorkspaceAccess } from "@/lib/auth/authorization";

export const dynamic = "force-dynamic";

export default async function HomePage() {
  await requireStudentWorkspaceAccess();
  return <StudentWorkspace />;
}
