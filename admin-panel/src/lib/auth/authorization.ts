import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

async function getVerifiedUserId() {
  const supabase = await createClient();
  const { data, error } = await supabase.auth.getClaims();

  if (error || typeof data?.claims?.sub !== "string") {
    redirect("/login");
  }

  if (data.claims.aal !== "aal2") {
    redirect("/mfa-required");
  }

  return { supabase, userId: data.claims.sub };
}

async function hasActiveSuperAdminRole(
  supabase: Awaited<ReturnType<typeof createClient>>,
  userId: string,
) {
  const { data, error } = await supabase
    .from("platform_roles")
    .select("role")
    .eq("user_id", userId)
    .eq("role", "super_admin")
    .is("revoked_at", null)
    .maybeSingle();

  // Query errors are denial, never implicit permission. Do not fall
  // through to institution membership checks when platform-role lookup fails.
  if (error) {
    redirect("/access-denied");
  }

  return data?.role === "super_admin";
}

export async function requireInstitutionAdminAccess() {
  const { supabase, userId } = await getVerifiedUserId();

  if (await hasActiveSuperAdminRole(supabase, userId)) {
    // Keep the platform governance console separate from institution
    // operations, including legacy users with overlapping Admin memberships.
    redirect("/super-admin");
  }

  const { data, error } = await supabase
    .from("institution_memberships")
    .select("institution_id, role, status")
    .eq("user_id", userId)
    .eq("role", "admin")
    .eq("status", "active");

  if (error || !data?.length) {
    redirect("/access-denied");
  }

  return { userId, role: "admin" as const, memberships: data };
}

export async function requireSuperAdminAccess() {
  const { supabase, userId } = await getVerifiedUserId();

  if (!(await hasActiveSuperAdminRole(supabase, userId))) {
    redirect("/access-denied");
  }

  return { userId, role: "super_admin" as const };
}
