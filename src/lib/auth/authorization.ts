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
  const { data: memberships, error } = await supabase
    .from("institution_memberships")
    .select("role,status,matric_verification_status")
    .eq("user_id", userId)
    .eq("status", "active");

  if (error) redirect("/access-denied");

  const allowed = memberships?.some((membership) =>
    membership.role === "course_rep" ||
    (membership.role === "student" && membership.matric_verification_status === "verified")
  );

  if (!allowed) redirect("/onboarding");
  return { userId, memberships };
}
