import { redirect } from "next/navigation";
import { AdminMfaSetup } from "@/components/admin-mfa-setup";
import { createClient } from "@/lib/supabase/server";

export const dynamic = "force-dynamic";

export default async function MfaRequiredPage() {
  const supabase = await createClient();
  const { data: claims, error: claimsError } = await supabase.auth.getClaims();
  const userId = claims?.claims?.sub;

  if (claimsError || typeof userId !== "string") redirect("/login");

  const [platform, memberships, assurance] = await Promise.all([
    supabase.from("platform_roles").select("role").eq("user_id", userId)
      .eq("role", "super_admin").is("revoked_at", null).maybeSingle(),
    supabase.from("institution_memberships").select("institution_id")
      .eq("user_id", userId).eq("role", "admin").eq("status", "active"),
    supabase.auth.mfa.getAuthenticatorAssuranceLevel(),
  ]);

  if (platform.error || memberships.error || assurance.error) redirect("/access-denied");
  if (platform.data?.role !== "super_admin" && !memberships.data?.length) {
    redirect("/access-denied");
  }
  if (assurance.data.currentLevel === "aal2") redirect("/admin");

  return <AdminMfaSetup />;
}
