import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export type InstitutionRole = "student" | "course_rep" | "admin";

export async function requireStudentWorkspaceAccess() {
  const supabase = await createClient();
  const { data: claims, error: claimsError } = await supabase.auth.getClaims();

  if (claimsError || typeof claims?.claims?.sub !== "string") {
    redirect("/login");
  }

  const userId = claims.claims.sub;

  // This SECURITY DEFINER status check must run before the membership query:
  // RLS intentionally hides Student membership while an Admin reset is pending.
  const { data: resetRequired, error: resetError } = await supabase.rpc("get_my_password_reset_status");
  if (resetError) redirect("/access-denied");
  if (resetRequired) redirect("/change-password");

  const { data: memberships, error } = await supabase
    .from("institution_memberships")
    .select("role, status")
    .eq("user_id", userId)
    .eq("status", "active");

  // Fail closed. A database or policy error must never become an allow decision.
  if (error || !memberships?.some((membership) =>
    membership.role === "student" || membership.role === "course_rep"
  )) {
    redirect("/access-denied");
  }

  return { userId, memberships };
}
