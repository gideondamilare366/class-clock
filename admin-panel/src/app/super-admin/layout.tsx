import type { ReactNode } from "react";
import { requireSuperAdminAccess } from "@/lib/auth/authorization";

export const dynamic = "force-dynamic";

export default async function SuperAdminLayout({ children }: { children: ReactNode }) {
  await requireSuperAdminAccess();
  return children;
}
