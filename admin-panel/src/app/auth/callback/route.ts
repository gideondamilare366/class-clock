import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

function safeAdminDestination(value: string | null) {
  if (value === "/super-admin") return value;
  if (value === "/mfa-required") return value;
  return "/admin";
}

export async function GET(request: NextRequest) {
  const code = request.nextUrl.searchParams.get("code");
  if (!code) {
    return NextResponse.redirect(new URL("/login?error=callback", request.url));
  }

  const supabase = await createClient();
  const { error: exchangeError } = await supabase.auth.exchangeCodeForSession(code);
  if (exchangeError) {
    return NextResponse.redirect(new URL("/login?error=callback", request.url));
  }

  const { data: claimsData, error: claimsError } = await supabase.auth.getClaims();
  const userId = claimsData?.claims?.sub;
  if (claimsError || typeof userId !== "string") {
    await supabase.auth.signOut({ scope: "local" });
    return NextResponse.redirect(new URL("/login?error=callback", request.url));
  }

  const { data: platformRole, error: platformError } = await supabase
    .from("platform_roles")
    .select("role")
    .eq("user_id", userId)
    .eq("role", "super_admin")
    .is("revoked_at", null)
    .maybeSingle();

  if (platformError) {
    await supabase.auth.signOut({ scope: "local" });
    return NextResponse.redirect(new URL("/login?error=authorization", request.url));
  }

  let isInstitutionAdmin = false;
  if (!platformRole) {
    const { data: memberships, error: membershipError } = await supabase
      .from("institution_memberships")
      .select("id")
      .eq("user_id", userId)
      .eq("role", "admin")
      .eq("status", "active")
      .limit(1);

    if (membershipError) {
      await supabase.auth.signOut({ scope: "local" });
      return NextResponse.redirect(new URL("/login?error=authorization", request.url));
    }
    isInstitutionAdmin = Boolean(memberships?.length);
  }

  if (!platformRole && !isInstitutionAdmin) {
    await supabase.auth.signOut({ scope: "local" });
    return NextResponse.redirect(new URL("/login?error=unauthorized", request.url));
  }

  const { data: assurance, error: assuranceError } =
    await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (assuranceError) {
    await supabase.auth.signOut({ scope: "local" });
    return NextResponse.redirect(new URL("/login?error=authorization", request.url));
  }

  if (assurance.currentLevel !== "aal2") {
    return NextResponse.redirect(new URL("/mfa-required", request.url));
  }

  const destination = platformRole?.role === "super_admin"
    ? safeAdminDestination(request.nextUrl.searchParams.get("next")) === "/admin"
      ? "/super-admin"
      : safeAdminDestination(request.nextUrl.searchParams.get("next"))
    : "/admin";

  return NextResponse.redirect(new URL(destination, request.url));
}
