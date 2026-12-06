import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

export const dynamic = "force-dynamic";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

type AdminContext = {
  supabase: Awaited<ReturnType<typeof createClient>>;
  userId: string;
  institutionIds: string[];
};

async function getAdminContext(): Promise<AdminContext | null> {
  const supabase = await createClient();
  const { data: claims, error: claimsError } = await supabase.auth.getClaims();
  const userId = claims?.claims?.sub;
  if (claimsError || typeof userId !== "string" || !UUID.test(userId) || claims?.claims?.aal !== "aal2") return null;

  const { data: platformRole, error: platformError } = await supabase
    .from("platform_roles").select("role").eq("user_id", userId)
    .eq("role", "super_admin").is("revoked_at", null).maybeSingle();

  if (platformError) return null;
  if (platformRole?.role === "super_admin") {
    const { data, error } = await supabase.from("institutions").select("id");
    if (error) return null;
    return { supabase, userId, institutionIds: (data ?? []).map((row) => row.id) };
  }

  const { data, error } = await supabase.from("institution_memberships")
    .select("institution_id").eq("user_id", userId).eq("role", "admin").eq("status", "active");
  if (error || !data?.length) return null;
  return { supabase, userId, institutionIds: [...new Set(data.map((row) => row.institution_id))] };
}

function sameOrigin(request: NextRequest) {
  const origin = request.headers.get("origin");
  if (!origin) return false;
  try { return new URL(origin).origin === request.nextUrl.origin; } catch { return false; }
}

async function readBody(request: NextRequest): Promise<{ body?: unknown; response?: NextResponse }> {
  let raw: string;
  try { raw = await request.text(); } catch {
    return { response: NextResponse.json({ error: "Invalid request body." }, { status: 400 }) };
  }
  if (new TextEncoder().encode(raw).byteLength > 4096) {
    return { response: NextResponse.json({ error: "Request is too large." }, { status: 413 }) };
  }
  try { return { body: JSON.parse(raw) as unknown }; } catch {
    return { response: NextResponse.json({ error: "Invalid JSON body." }, { status: 400 }) };
  }
}

function denied() {
  return NextResponse.json({ error: "A verified AAL2 institution administrator is required." }, {
    status: 403, headers: { "Cache-Control": "private, no-store" },
  });
}

export async function GET() {
  const context = await getAdminContext();
  if (!context) return denied();
  if (!context.institutionIds.length) {
    return NextResponse.json({ institutions: [], pending: [] }, { headers: { "Cache-Control": "private, no-store" } });
  }

  const [institutionsResult, membershipsResult] = await Promise.all([
    context.supabase.from("institutions").select("id,name").in("id", context.institutionIds).order("name"),
    context.supabase.from("institution_memberships")
      .select("id,institution_id,user_id,department_id,matric_number,matric_verification_status,created_at")
      .in("institution_id", context.institutionIds).eq("role", "student").eq("status", "active")
      .eq("matric_verification_status", "pending_verification").not("matric_number", "is", null)
      .order("created_at", { ascending: true }).limit(500),
  ]);

  if (institutionsResult.error || membershipsResult.error) {
    return NextResponse.json({ error: "Could not load matric verification requests." }, {
      status: 503, headers: { "Cache-Control": "private, no-store" },
    });
  }

  const rows = membershipsResult.data ?? [];
  const userIds = [...new Set(rows.map((row) => row.user_id))];
  const departmentIds = [...new Set(rows.map((row) => row.department_id).filter((id): id is string => id !== null))];
  const [profilesResult, departmentsResult] = await Promise.all([
    userIds.length ? context.supabase.from("profiles").select("id,full_name").in("id", userIds) : Promise.resolve({ data: [], error: null }),
    departmentIds.length ? context.supabase.from("departments").select("id,name").in("id", departmentIds) : Promise.resolve({ data: [], error: null }),
  ]);

  if (profilesResult.error || departmentsResult.error) {
    return NextResponse.json({ error: "Could not load verification identity details." }, {
      status: 503, headers: { "Cache-Control": "private, no-store" },
    });
  }

  const profileNames = new Map((profilesResult.data ?? []).map((row) => [row.id, row.full_name]));
  const departmentNames = new Map((departmentsResult.data ?? []).map((row) => [row.id, row.name]));
  const institutionNames = new Map((institutionsResult.data ?? []).map((row) => [row.id, row.name]));

  return NextResponse.json({
    institutions: institutionsResult.data ?? [],
    pending: rows.map((row) => ({
      id: row.id,
      institutionId: row.institution_id,
      institutionName: institutionNames.get(row.institution_id) ?? "Institution",
      userId: row.user_id,
      fullName: profileNames.get(row.user_id)?.trim() || "Name unavailable",
      departmentName: row.department_id ? departmentNames.get(row.department_id) ?? "Department unavailable" : "No department",
      matricNumber: row.matric_number,
      submittedAt: row.created_at,
    })),
  }, { headers: { "Cache-Control": "private, no-store" } });
}

export async function POST(request: NextRequest) {
  if (!sameOrigin(request)) return NextResponse.json({ error: "Invalid request origin." }, { status: 403 });
  const context = await getAdminContext();
  if (!context) return denied();

  const parsed = await readBody(request);
  if (parsed.response) return parsed.response;
  if (!parsed.body || typeof parsed.body !== "object") return NextResponse.json({ error: "Invalid request." }, { status: 400 });

  const body = parsed.body as Record<string, unknown>;
  const membershipId = body.membershipId;
  const verified = body.verified;
  const method = body.method;
  if (
    typeof membershipId !== "string" || !UUID.test(membershipId) ||
    typeof verified !== "boolean' ||
    (method !== "admin_roster_review" && method !== "institution_registry")
  ) {
    return NextResponse.json({ error: "Choose a valid membership and verification decision." }, { status: 400 });
  }

  const { data, error } = await context.supabase.rpc("verify_student_matric_number", {
    p_membership_id: membershipId, p_verified: verified, p_method: method,
  });

  if (error || data !== true) {
    return NextResponse.json({
      error: error?.code === "42501"
        ? "The membership is outside your institution or cannot be verified by this account."
        : "The verification decision was rejected. Refresh the queue and try again.",
    }, {
      status: error?.code === "42501" ? 403 : 409,
      headers: { "Cache-Control": "private, no-store" },
    });
  }
  return NextResponse.json({ membershipId, status: verified ? "verified" : "rejected" }, {
    headers: { "Cache-Control": "private, no-store" },
  });
}
