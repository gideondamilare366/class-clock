import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { isSameOrigin, readBoundedJsonBody } from "@/lib/security/request-validation";

export const dynamic = "force-dynamic";
const PRIVATE_HEADERS = { "Cache-Control": "private, no-store" };

export async function GET() {
  const supabase = await createClient();
  const { data: authData, error: authError } = await supabase.auth.getUser();
  const userId = authData.user?.id;

  if (authError || !userId) {
    return NextResponse.json({ error: "Authentication required." }, { status: 401, headers: PRIVATE_HEADERS });
  }

  const { data: membership, error: membershipError } = await supabase
    .from("institution_memberships")
    .select("institution_id,department_id,academic_level,role,status,matric_verification_status")
    .eq("user_id", userId)
    .eq("role", "student")
    .eq("status", "active")
    .maybeSingle();

  if (membershipError) {
    return NextResponse.json({ error: "Your academic profile could not be checked." }, { status: 503, headers: PRIVATE_HEADERS });
  }
  if (!membership) {
    return NextResponse.json({ setup: "membership_required", entries: [] }, { headers: PRIVATE_HEADERS });
  }

  if (!membership.department_id) {
    const { data: departments, error } = await supabase
      .from("departments")
      .select("id,name")
      .eq("institution_id", membership.institution_id)
      .eq("status", "active")
      .order("name");
    if (error) {
      return NextResponse.json({ error: "Department options could not be loaded." }, { status: 503, headers: PRIVATE_HEADERS });
    }
    return NextResponse.json({ setup: "department_selection_required", departments: departments ?? [], entries: [] }, { headers: PRIVATE_HEADERS });
  }

  if (membership.matric_verification_status !== "verified") {
    return NextResponse.json({ setup: "matric_verification_required", entries: [] }, { headers: PRIVATE_HEADERS });
  }
  if (!membership.academic_level) {
    return NextResponse.json({ setup: "academic_level_pending", entries: [] }, { headers: PRIVATE_HEADERS });
  }

  const { data: entryRows, error: entriesError } = await supabase
    .from("timetable_entries")
    .select("id,timetable_id,class_id,day_of_week,starts_at,ends_at,venue,lecturer_name")
    .eq("institution_id", membership.institution_id)
    .order("day_of_week")
    .order("starts_at");

  if (entriesError) {
    return NextResponse.json({ error: "Your published timetable could not be loaded." }, { status: 503, headers: PRIVATE_HEADERS });
  }

  const entries = entryRows ?? [];
  if (!entries.length) {
    return NextResponse.json({
      setup: "ready",
      departmentId: membership.department_id,
      academicLevel: membership.academic_level,
      entries: [],
      conflicts: [],
    }, { headers: PRIVATE_HEADERS });
  }

  const classIds = [...new Set(entries.map((entry) => entry.class_id))];
  const timetableIds = [...new Set(entries.map((entry) => entry.timetable_id))];
  const [classesResult, timetablesResult] = await Promise.all([
    supabase.from("classes").select("id,course_id,academic_level,department_id").in("id", classIds),
    supabase.from("timetables").select("id,title,academic_session_id,status").in("id", timetableIds),
  ]);

  if (classesResult.error || timetablesResult.error) {
    return NextResponse.json({ error: "Timetable course details could not be loaded." }, { status: 503, headers: PRIVATE_HEADERS });
  }

  const classes = classesResult.data ?? [];
  const courseIds = [...new Set(classes.map((item) => item.course_id))];
  const sessionIds = [...new Set((timetablesResult.data ?? []).map((item) => item.academic_session_id).filter((id): id is string => id !== null))];
  const [coursesResult, sessionsResult] = await Promise.all([
    courseIds.length ? supabase.from("courses").select("id,code,title").in("id", courseIds) : Promise.resolve({ data: [], error: null }),
    sessionIds.length ? supabase.from("academic_sessions").select("id,name,is_current").in("id", sessionIds) : Promise.resolve({ data: [], error: null }),
  ]);

  if (coursesResult.error || sessionsResult.error) {
    return NextResponse.json({ error: "Timetable course details could not be loaded." }, { status: 503, headers: PRIVATE_HEADERS });
  }

  const classById = new Map(classes.map((item) => [item.id, item]));
  const courseById = new Map((coursesResult.data ?? []).map((item) => [item.id, item]));
  const timetableById = new Map((timetablesResult.data ?? []).map((item) => [item.id, item]));
  const sessionById = new Map((sessionsResult.data ?? []).map((item) => [item.id, item]));

  const visibleEntries = entries.flatMap((entry) => {
    const classRecord = classById.get(entry.class_id);
    const course = classRecord ? courseById.get(classRecord.course_id) : null;
    const timetable = timetableById.get(entry.timetable_id);
    const session = timetable?.academic_session_id ? sessionById.get(timetable.academic_session_id) : null;
    if (!classRecord || !course || !timetable || timetable.status !== "published" || !session || !session.is_current) return [];
    if (classRecord.department_id !== membership.department_id) return [];
    if (!classRecord.academic_level || classRecord.academic_level !== membership.academic_level) return [];
    return [{
      id: entry.id,
      classId: classRecord.id,
      courseId: course.id,
      courseCode: course.code,
      courseTitle: course.title,
      academicLevel: classRecord.academic_level,
      dayOfWeek: entry.day_of_week,
      startsAt: entry.starts_at,
      endsAt: entry.ends_at,
      venue: entry.venue,
      lecturerName: entry.lecturer_name,
      timetableTitle: timetable.title,
      academicSession: session.name,
    }];
  });

  const conflicts: Array<{
    dayOfWeek: number;
    academicLevel: string;
    firstCourseCode: string;
    secondCourseCode: string;
    startsAt: string;
    endsAt: string;
  }> = [];
  for (let first = 0; first < visibleEntries.length; first += 1) {
    for (let second = first + 1; second < visibleEntries.length; second += 1) {
      const a = visibleEntries[first];
      const b = visibleEntries[second];
      if (a.academicLevel !== b.academicLevel || a.dayOfWeek !== b.dayOfWeek) continue;
      if (a.startsAt < b.endsAt && b.startsAt < a.endsAt) {
        conflicts.push({
          dayOfWeek: a.dayOfWeek,
          academicLevel: a.academicLevel,
          firstCourseCode: a.courseCode,
          secondCourseCode: b.courseCode,
          startsAt: a.startsAt > b.startsAt ? a.startsAt : b.startsAt,
          endsAt: a.endsAt < b.endsAt ? a.endsAt : b.endsAt,
        });
      }
    }
  }

  return NextResponse.json({
    setup: "ready",
    departmentId: membership.department_id,
    academicLevel: membership.academic_level,
    entries: visibleEntries,
    conflicts,
  }, { headers: PRIVATE_HEADERS });
}

export async function POST(request: NextRequest) {
  if (!isSameOrigin(request.headers.get("origin"), request.nextUrl.origin)) {
    return NextResponse.json({ error: "Invalid request origin." }, { status: 403, headers: PRIVATE_HEADERS });
  }
  if (request.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
    return NextResponse.json({ error: "JSON content is required." }, { status: 415, headers: PRIVATE_HEADERS });
  }
  const parsed = await readBoundedJsonBody(request.body, 2048);
  if (!parsed.ok) {
    return NextResponse.json({ error: "Invalid department selection." }, { status: 400, headers: PRIVATE_HEADERS });
  }
  if (!parsed.value || typeof parsed.value !== "object" || Array.isArray(parsed.value)) {
    return NextResponse.json({ error: "Invalid department selection." }, { status: 400, headers: PRIVATE_HEADERS });
  }
  const departmentId = (parsed.value as Record<string, unknown>).departmentId;
  if (typeof departmentId !== "string" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(departmentId)) {
    return NextResponse.json({ error: "Choose a valid department." }, { status: 400, headers: PRIVATE_HEADERS });
  }

  const supabase = await createClient();
  const { data: authData, error: authError } = await supabase.auth.getUser();
  if (authError || !authData.user?.id) {
    return NextResponse.json({ error: "Authentication required." }, { status: 401, headers: PRIVATE_HEADERS });
  }

  const { error } = await supabase.rpc("student_select_department", { p_department_id: departmentId });
  if (error) {
    return NextResponse.json({
      error: error.code === "42501" ? "Department selection is not available for this account." : "Department selection was rejected.",
    }, { status: error.code === "42501" ? 403 : 400, headers: PRIVATE_HEADERS });
  }

  return NextResponse.json({ departmentSelected: true }, { headers: PRIVATE_HEADERS });
}
