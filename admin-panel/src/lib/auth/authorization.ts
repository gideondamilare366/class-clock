import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { isUuid } from "@/lib/security/request-validation";

type ServerSupabaseClient = Awaited<ReturnType<typeof createClient>>;

async function getVerifiedUserId() {
  const supabase = await createClient();
  const { data, error } = await supabase.auth.getClaims();

  if (error || !isUuid(data?.claims?.sub)) {
    redirect("/login");
  }

  if (data.claims.aal !== "aal2") {
    redirect("/mfa-required");
  }

  return { supabase, userId: data.claims.sub };
}

async function hasActiveSuperAdminRole(
  supabase: ServerSupabaseClient,
  userId: string,
): Promise<boolean | null> {
  const { data, error } = await supabase
    .from("platform_roles")
    .select("role")
    .eq("user_id", userId)
    .eq("role", "super_admin")
    .is("revoked_at", null)
    .maybeSingle();

  if (error) return null;
  return data?.role === "super_admin";
}

export async function getInstitutionAdminApiContext(supabase: ServerSupabaseClient) {
  const { data: claimsData, error: claimsError } = await supabase.auth.getClaims();
  const userId = claimsData?.claims?.sub;

  if (claimsError || !isUuid(userId) || claimsData?.claims?.aal !== "aal2") return null;

  // Fail closed for Super Admin accounts, including accounts with a legacy
  // Institution Admin membership. Governance and institution operations are
  // deliberately separate authorization domains.
  const { data: platformRole, error: platformError } = await supabase
    .from("platform_roles")
    .select("role")
    .eq("user_id", userId)
    .eq("role", "super_admin")
    .is("revoked_at", null)
    .maybeSingle();

  if (platformError || platformRole?.role === "super_admin") return null;

  const { data: memberships, error: membershipError } = await supabase
    .from("institution_memberships")
    .select("institution_id")
    .eq("user_id", userId)
    .eq("role", "admin")
    .eq("status", "active");

  if (membershipError || !memberships?.length) return null;

  return {
    userId,
    institutionIds: [...new Set(memberships.map((row) => row.institution_id))],
  };
}

export async function requireInstitutionAdminAccess() {
  const { supabase, userId } = await getVerifiedUserId();
  const superAdminRole = await hasActiveSuperAdminRole(supabase, userId);

  if (superAdminRole === null) redirect("/access-denied");
  if (superAdminRole) redirect("/super-admin");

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

  if ((await hasActiveSuperAdminRole(supabase, userId)) !== true) {
    redirect("/access-denied");
  }

  return { userId, role: "super_admin" as const };
}
