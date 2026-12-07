import { StudentWorkspace } from "@/features/workspace/components/student-workspace";

export const dynamic = "force-dynamic";

export default function HomePage() {
  return <StudentWorkspace previewMode />;
}
