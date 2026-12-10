import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { readBoundedJsonBody } from "@/lib/security/request-validation";
import { isSameOrigin, isUuid, parseMatricVerificationDecision } from "@/lib/matric-verification-validation";

export const dynamic = "force-dynamic";
type AdminContext = {
  supabase: Awaited<ReturnType<typeof createClient>>;
  userId: string;
  institutionIds: string[];
};

async function getAdminContext(): Promise<AdminContext | null> {
  const supabase = await createClient();
  const { data: claims, error: claimsError } = await supabase.auth.getClaims();
  const userId = claims?.claims?.sub;
  if (claimsError || !isUuid(userId) || claims?.claims?.aal !== "aal2") return null;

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

async function readBody(request: NextRequest): Promise<{ body?: unknown; response?: NextResponse }> {
  const contentType = request.headers.get("content-type")?.split(";")[0].trim().toLowerCase();
  if (contentType !== "application/json") {
    return { response: NextResponse.json({ error: "JSON content is required." }, { status: 415 }) };
  }
  const contentLength = request.headers.get("content-length");
  if (contentLength && /^[0-9]+$/.test(contentLength) && Number(contentLength) > 4096) {
    return { response: NextResponse.json({ error: "Request is too large." }, { status: 413 }) };
  }
  const parsed = await readBoundedJsonBody(request.body, 4096);
  if (!parsed.ok) {
    return { response: NextResponse.json(
      { error: parsed.reason === "too_large" ? "Request is too large." : "Invalid request body." },
      { status: parsed.reason === "too_large" ? 413 : 400 },
    ) };
  }
  return { body: parsed.value };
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
  const [profilesResult, departmentsResult] = await Promise.all([
    userIds.length ? context.supabase.from("profiles").select("id,full_name").in("id", userIds) : Promise.resolve({ data: [], error: null }),
    context.supabase.from("departments").select("id,institution_id,name").in("institution_id", context.institutionIds).eq("status", "active").order("name"),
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
    departments: departmentsResult.data ?? [],
    pending: rows.map((row) => ({
      id: row.id,
      institutionId: row.institution_id,
      institutionName: institutionNames.get(row.institution_id) ?? "Institution",
      userId: row.user_id,
      fullName: profileNames.get(row.user_id)?.trim() || "Name unavailable",
      departmentId: row.department_id,
      departmentName: row.department_id ? departmentNames.get(row.department_id) ?? "Department unavailable" : "No department selected",
      matricNumber: row.matric_number,
      submittedAt: row.created_at,
    })),
  }, { headers: { "Cache-Control": "private, no-store" } });
}

export async function POST(request: NextRequest) {
  if (!isSameOrigin(request.headers.get("origin"), request.nextUrl.origin)) return NextResponse.json({ error: "Invalid request origin." }, { status: 403 });
  const context = await getAdminContext();
  if (!context) return denied();

  const parsed = await readBody(request);
  if (parsed.response) return parsed.response;
  if (!parsed.body || typeof parsed.body !== "object") return NextResponse.json({ error: "Invalid request." }, { status: 400 });

  const decision = parseMatricVerificationDecision(parsed.body);
  const body = parsed.body as Record<string, unknown>;
  const departmentId = body.departmentId;
  const academicLevel = body.academicLevel;
  const assignedDepartmentId = typeof departmentId === "string" ? departmentId : null;
  const assignedAcademicLevel = typeof academicLevel === "string" ? academicLevel : null;
  if (!decision) {
    return NextResponse.json({ error: "Choose a valid membership and verification decision." }, { status: 400 });
  }
  if (decision.verified && (
    !isUuid(assignedDepartmentId) ||
    !context.institutionIds.length ||
    !assignedAcademicLevel ||
    !["100", "200", "300", "400", "500", "600"].includes(assignedAcademicLevel)
  )) {
    return NextResponse.json({ error: "Choose the student's confirmed department and academic level before verification." }, { status: 400 });
  }

  const { data, error } = await context.supabase.rpc("admin_verify_student_and_assign_cohort", {
    p_membership_id: decision.membershipId,
    p_verified: decision.verified,
    p_method: decision.method,
    p_evidence_reference: decision.evidenceReference,
    p_department_id: decision.verified ? assignedDepartmentId : null,
    p_academic_level: decision.verified ? assignedAcademicLevel : null,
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
  return NextResponse.json({ membershipId: decision.membershipId, status: decision.verified ? "verified" : "rejected" }, {
    headers: { "Cache-Control": "private, no-store" },
  });
}
