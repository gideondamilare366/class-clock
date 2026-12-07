import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { isSameOrigin, isUuid, readBoundedJsonBody } from "@/lib/security/request-validation";

export const dynamic = "force-dynamic";
const PRIVATE_HEADERS = { "Cache-Control": "private, no-store" };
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

function denied() {
  return NextResponse.json({ error: "A verified AAL2 institution administrator is required." }, {
    status: 403, headers: PRIVATE_HEADERS,
  });
}

async function readBody(request: NextRequest) {
  if (request.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
    return { response: NextResponse.json({ error: "JSON content is required." }, { status: 415, headers: PRIVATE_HEADERS }) };
  }
  const contentLength = request.headers.get("content-length");
  if (contentLength && /^[0-9]+$/.test(contentLength) && Number(contentLength) > 96 * 1024) {
    return { response: NextResponse.json({ error: "Timetable payload is too large." }, { status: 413, headers: PRIVATE_HEADERS }) };
  }
  const parsed = await readBoundedJsonBody(request.body, 96 * 1024);
  if (!parsed.ok) {
    return { response: NextResponse.json(
      { error: parsed.reason === "too_large" ? "Timetable payload is too large." : "Invalid request body." },
      { status: parsed.reason === "too_large" ? 413 : 400, headers: PRIVATE_HEADERS },
    ) };
  }
  return { body: parsed.value };
}

export async function GET() {
  const context = await getAdminContext();
  if (!context) return denied();
  if (context.institutionIds.length === 0) {
    return NextResponse.json({ institutions: [], departments: [], sessions: [], timetables: [] }, { headers: PRIVATE_HEADERS });
  }

  const ids = context.institutionIds;
  const [institutions, departments, sessions, timetables] = await Promise.all([
    context.supabase.from("institutions").select("id,name").in("id", ids).order("name"),
    context.supabase.from("departments").select("id,institution_id,name,status").in("institution_id", ids).eq("status", "active").order("name"),
    context.supabase.from("academic_sessions").select("id,institution_id,name,is_current,starts_on,ends_on").in("institution_id", ids).order("created_at", { ascending: false }),
    context.supabase.from("timetables").select("id,institution_id,title,status,department_id,academic_session_id,created_at,published_at").in("institution_id", ids).order("created_at", { ascending: false }).limit(50),
  ]);

  if (institutions.error || departments.error || sessions.error || timetables.error) {
    return NextResponse.json({ error: "Timetable workspace data could not be loaded." }, { status: 503, headers: PRIVATE_HEADERS });
  }

  return NextResponse.json({
    institutions: institutions.data ?? [],
    departments: departments.data ?? [],
    sessions: sessions.data ?? [],
    timetables: timetables.data ?? [],
  }, { headers: PRIVATE_HEADERS });
}

export async function POST(request: NextRequest) {
  if (!isSameOrigin(request.headers.get("origin"), request.nextUrl.origin)) {
    return NextResponse.json({ error: "Invalid request origin." }, { status: 403, headers: PRIVATE_HEADERS });
  }
  const context = await getAdminContext();
  if (!context) return denied();

  const parsed = await readBody(request);
  if (parsed.response) return parsed.response;
  if (!parsed.body || typeof parsed.body !== "object" || Array.isArray(parsed.body)) {
    return NextResponse.json({ error: "Invalid request." }, { status: 400, headers: PRIVATE_HEADERS });
  }

  const body = parsed.body as Record<string, unknown>;
  const rpc = context.supabase as unknown as {
    rpc(name: string, args: Record<string, unknown>): Promise<{ data: unknown; error: { code?: string; message: string } | null }>;
  };

  if (body.action === "publish") {
    if (!isUuid(body.timetableId)) {
      return NextResponse.json({ error: "A valid draft timetable is required." }, { status: 400, headers: PRIVATE_HEADERS });
    }
    const { error } = await rpc.rpc("admin_publish_timetable", { p_timetable_id: body.timetableId });
    if (error) {
      const message = error.code === "42501"
        ? "You are not authorized to publish this timetable."
        : error.code === "22023"
          ? "The timetable cannot be published because its entries or room bookings conflict."
          : "Timetable publication failed. Refresh the workspace and try again.";
      return NextResponse.json(
        { error: message },
        { status: error.code === "42501" ? 403 : 409, headers: PRIVATE_HEADERS },
      );
    }
    return NextResponse.json({ published: true, timetableId: body.timetableId }, { headers: PRIVATE_HEADERS });
  }

  const { institutionId, departmentId, academicSessionId, title, entries } = body;
  if (
    !isUuid(institutionId) || !context.institutionIds.includes(institutionId) ||
    !isUuid(departmentId) || !isUuid(academicSessionId) ||
    typeof title !== "string" || title.trim().length < 3 || title.trim().length > 120 ||
    !Array.isArray(entries) || entries.length < 1 || entries.length > 200
  ) {
    return NextResponse.json({ error: "Check the institution, department, academic session, title and timetable entries." }, { status: 400, headers: PRIVATE_HEADERS });
  }

  const allowedLevels = new Set(["100", "200", "300", "400", "500", "600"]);
  const allowedDays = new Set([0, 1, 2, 3, 4, 5, 6]);
  for (const entry of entries) {
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
      return NextResponse.json({ error: "An entry is invalid." }, { status: 400, headers: PRIVATE_HEADERS });
    }
    const row = entry as Record<string, unknown>;
    if (
      typeof row.course_code !== "string" || row.course_code.trim().length < 2 || row.course_code.trim().length > 24 ||
      typeof row.course_title !== "string" || row.course_title.trim().length < 2 || row.course_title.trim().length > 160 ||
      typeof row.academic_level !== "string" || !allowedLevels.has(row.academic_level) ||
      typeof row.day_of_week !== "number" || !Number.isInteger(row.day_of_week) || !allowedDays.has(row.day_of_week) ||
      typeof row.starts_at !== "string" || !/^([01]\d|2[0-3]):[0-5]\d$/.test(row.starts_at) ||
      typeof row.ends_at !== "string" || !/^([01]\d|2[0-3]):[0-5]\d$/.test(row.ends_at) ||
      row.starts_at >= row.ends_at ||
      (row.venue !== undefined && typeof row.venue !== "string") ||
      (row.lecturer_name !== undefined && typeof row.lecturer_name !== "string")
    ) {
      return NextResponse.json({ error: "One or more entries contain invalid course, level, day or time details." }, { status: 400, headers: PRIVATE_HEADERS });
    }
  }

  const { data, error } = await rpc.rpc("admin_create_timetable_draft", {
    p_institution_id: institutionId,
    p_department_id: departmentId,
    p_academic_session_id: academicSessionId,
    p_title: title.trim(),
    p_entries: entries,
  });

  if (error || typeof data !== "string") {
    const message = error?.code === "42501"
      ? "You are not authorized to create this timetable."
      : error?.code === "22023"
        ? "The draft contains invalid course, cohort, time or room-booking details."
        : "The timetable draft could not be created. Refresh the workspace and try again.";
    return NextResponse.json(
      { error: message },
      { status: error?.code === "42501" ? 403 : 409, headers: PRIVATE_HEADERS },
    );
  }

  return NextResponse.json({ timetableId: data, status: "draft" }, { status: 201, headers: PRIVATE_HEADERS });
}
