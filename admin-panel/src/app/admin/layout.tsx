import type { ReactNode } from "react";
import { requireInstitutionAdminAccess } from "@/lib/auth/authorization";

export default async function AdminLayout({ children }: { children: ReactNode }) {
  await requireInstitutionAdminAccess();
  return children;
}
