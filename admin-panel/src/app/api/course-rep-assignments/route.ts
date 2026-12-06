import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

type AdminContext = {
  supabase: Awaited<ReturnType<typeof createClient>>;
  userId: string;
  institutionIds: string[];
};

async function getAdminContext(): Promise<AdminContext | null> {
  const supabase = await createClient();
  const { data: claimsData, error: claimsError } = await supabase.auth.getClaims();
  const userId = claimsData?.claims?.sub;
  if (claimsError || typeof userId !== "string" || !UUID.test(userId) || claimsData?.claims?.aal !== "aal2") return null;

  const { data: platformRole, error: platformError } = await supabase
    .from("platform_roles")
    .select("role")
    .eq("user_id", userId)
    .eq("role", "super_admin")
    .is("revoked_at", null)
    .maybeSingle();

  if (!platformError && platformRole?.role === "super_admin") {
    const { data: institutions, error } = await supabase.from("institutions").select("id");
    if (error) return null;
    return { supabase, userId, institutionIds: (institutions ?? []).map((row) => row.id) };
  }

  const { data: memberships, error } = await supabase
    .from("institution_memberships")
    .select("institution_id")
    .eq("user_id", userId)
    .eq("role", "admin")
    .eq("status", "active");
  if (error || !memberships?.length) return null;

  return {
    supabase,
    userId,
    institutionIds: [...new Set(memberships.map((row) => row.institution_id))],
  };
}

function sameOrigin(request: NextRequest) {
  const origin = request.headers.get("origin");
  if (!origin) return false;
  try {
    return new URL(origin).origin === request.nextUrl.origin;
  } catch {
    return false;
  }
}

async function readSmallJson(request: NextRequest): Promise<{ body?: unknown; response?: NextResponse }> {
  let raw: string;
  try {
    raw = await request.text();
  } catch {
    return { response: NextResponse.json({ error: "Invalid request body." }, { status: 400 }) };
  }
  if (new TextEncoder().encode(raw).byteLength > 4096) {
    return { response: NextResponse.json({ error: "Request is too large." }, { status: 413 }) };
  }
  try {
    return { body: JSON.parse(raw) as unknown };
  } catch {
    return { response: NextResponse.json({ error: "Invalid JSON body." }, { status: 400 }) };
  }
}

function unauthorized() {
  return NextResponse.json({ error: "Administrative access required." }, { status: 403 });
}

export async function GET() {
  const context = await getAdminContext();
  if (!context) return unauthorized();
  if (context.institutionIds.length === 0) {
    return NextResponse.json({ institutions: [], classes: [], representatives: [], assignments: [] });
  }

  const institutionIds = context.institutionIds;
  const [institutionsResult, classesResult, representativesResult, assignmentsResult] = await Promise.all([
    context.supabase.from("institutions").select("id,name").in("id", institutionIds).order("name"),
    context.supabase.from("classes").select("id,name,institution_id,course_id,courses(code,title)").in("institution_id", institutionIds).eq("status", "active").order("name"),
    context.supabase.from("institution_memberships").select("user_id,institution_id").in("institution_id", institutionIds).eq("role", "course_rep").eq("status", "active"),
    context.supabase.from("course_rep_assignments").select("id,institution_id,class_id,course_rep_user_id,assigned_at,revoked_at,revoked_by").in("institution_id", institutionIds).order("assigned_at", { ascending: false }),
  ]);

  if (institutionsResult.error || classesResult.error || representativesResult.error || assignmentsResult.error) {
    return NextResponse.json({ error: "Could not load Course Representative records." }, { status: 503 });
  }

  // Include historical assignees as well as currently active representatives.
  // A suspended/revoked representative is intentionally absent from the active
  // dropdown, but their name must remain visible in the retained audit history.
  const userIds = [...new Set([
    ...(representativesResult.data ?? []).map((row) => row.user_id),
    ...(assignmentsResult.data ?? []).map((row) => row.course_rep_user_id),
    ...(assignmentsResult.data ?? []).map((row) => row.revoked_by).filter((id): id is string => id !== null),
  ])];
  const profilesResult = userIds.length
    ? await context.supabase.from("profiles").select("id,full_name").in("id", userIds)
    : { data: [], error: null };
  if (profilesResult.error) {
    return NextResponse.json({ error: "Could not load representative profiles." }, { status: 503 });
  }

  const profileNames = new Map((profilesResult.data ?? []).map((profile) => [profile.id, profile.full_name]));
  const classes = (classesResult.data ?? []).map((row) => ({
    id: row.id,
    institutionId: row.institution_id,
    name: row.name,
    courseId: row.course_id,
    courseLabel: row.courses ? `${row.courses.code} · ${row.courses.title}` : "Course",
  }));
  const classLabels = new Map(classes.map((row) => [row.id, row.name]));
  const representatives = (representativesResult.data ?? []).map((row) => ({
    userId: row.user_id,
    institutionId: row.institution_id,
    name: profileNames.get(row.user_id)?.trim() || "Name unavailable",
  }));
  const representativeNames = new Map(representatives.map((row) => [row.userId, row.name]));
  const assignments = (assignmentsResult.data ?? []).map((row) => ({
    id: row.id,
    institutionId: row.institution_id,
    classId: row.class_id,
    className: classLabels.get(row.class_id) ?? "Class unavailable",
    representativeUserId: row.course_rep_user_id,
    representativeName: profileNames.get(row.course_rep_user_id)?.trim() || "Representative unavailable",
    assignedAt: row.assigned_at,
    revokedAt: row.revoked_at,
    revokedByName: row.revoked_by ? profileNames.get(row.revoked_by)?.trim() || "Administrator" : "",
  }));

  return NextResponse.json({
    institutions: institutionsResult.data ?? [],
    classes,
    representatives,
    assignments,
  }, { headers: { "Cache-Control": "private, no-store" } });
}

export async function POST(request: NextRequest) {
  if (!sameOrigin(request)) return NextResponse.json({ error: "Invalid request origin." }, { status: 403 });
  const context = await getAdminContext();
  if (!context) return unauthorized();

  const parsed = await readSmallJson(request);
  if (parsed.response) return parsed.response;
  const body = parsed.body;
  if (!body || typeof body !== "object") return NextResponse.json({ error: "Invalid request." }, { status: 400 });

  const { institutionId, classId, representativeUserId } = body as Record<string, unknown>;
  if (
    typeof institutionId !== "string" || !UUID.test(institutionId) ||
    typeof classId !== "string" || !UUID.test(classId) ||
    typeof representativeUserId !== "string" || !UUID.test(representativeUserId) ||
    !context.institutionIds.includes(institutionId)
  ) {
    return NextResponse.json({ error: "Choose a valid class and active representative in an institution you administer." }, { status: 400 });
  }

  const { data, error } = await context.supabase
    .from("course_rep_assignments")
    .insert({
      institution_id: institutionId,
      class_id: classId,
      course_rep_user_id: representativeUserId,
      assigned_by: context.userId,
    })
    .select("id")
    .single();

  if (error) {
    const duplicate = error.code === "23505";
    return NextResponse.json(
      { error: duplicate ? "This representative is already assigned to that class." : "Assignment was not accepted by the database policies." },
      { status: duplicate ? 409 : 403 },
    );
  }

  return NextResponse.json({ id: data.id }, { status: 201 });
}

export async function PATCH(request: NextRequest) {
  if (!sameOrigin(request)) return NextResponse.json({ error: "Invalid request origin." }, { status: 403 });
  const context = await getAdminContext();
  if (!context) return unauthorized();
  const parsed = await readSmallJson(request);
  if (parsed.response) return parsed.response;
  const body = parsed.body;
  if (!body || typeof body !== "object") return NextResponse.json({ error: "Invalid request." }, { status: 400 });
  const { assignmentId, action } = body as Record<string, unknown>;
  if (action !== "revoke" || typeof assignmentId !== "string" || !UUID.test(assignmentId)) {
    return NextResponse.json({ error: "Only a valid assignment revocation is supported." }, { status: 400 });
  }

  const { data, error } = await context.supabase
    .from("course_rep_assignments")
    .update({ revoked_at: new Date().toISOString() })
    .eq("id", assignmentId)
    .is("revoked_at", null)
    .select("id")
    .maybeSingle();

  if (error || !data) {
    return NextResponse.json({ error: "Assignment could not be revoked. It may already be revoked or outside your institution." }, { status: 409 });
  }

  return NextResponse.json({ id: data.id, revoked: true });
}
