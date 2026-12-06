import type { ReactNode } from "react";
import { requireInstitutionAdminAccess } from "@/lib/auth/authorization";

export const dynamic = "force-dynamic";

export default async function AdminLayout({ children }: { children: ReactNode }) {
  await requireInstitutionAdminAccess();
  return children;
}
