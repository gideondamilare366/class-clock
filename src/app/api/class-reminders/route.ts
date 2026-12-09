import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { isSameOrigin, readBoundedJsonBody } from "@/lib/security/request-validation";

export const dynamic = "force-dynamic";
const PRIVATE_HEADERS = { "Cache-Control": "private, no-store" };
const REMINDER_LEAD_MS = 30 * 60_000;
const SCHEDULE_DAYS = 14;

type ZonedParts = { year: number; month: number; day: number; hour: number; minute: number };

function getZonedParts(date: Date, timeZone: string): ZonedParts {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).formatToParts(date);
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]));
  return {
    year: Number(values.year),
    month: Number(values.month),
    day: Number(values.day),
    hour: Number(values.hour),
    minute: Number(values.minute),
  };
}

function localDateTimeToUtc(
  year: number,
  month: number,
  day: number,
  hour: number,
  minute: number,
  timeZone: string,
): Date {
  const desiredUtc = Date.UTC(year, month - 1, day, hour, minute);
  let candidate = desiredUtc;
  for (let attempt = 0; attempt < 3; attempt += 1) {
    const local = getZonedParts(new Date(candidate), timeZone);
    const representedUtc = Date.UTC(local.year, local.month - 1, local.day, local.hour, local.minute);
    candidate -= representedUtc - desiredUtc;
  }
  return new Date(candidate);
}

function isTimeZone(value: unknown): value is string {
  if (typeof value !== "string" || value.length > 64) return false;
  try {
    new Intl.DateTimeFormat("en", { timeZone: value });
    return true;
  } catch {
    return false;
  }
}

export async function POST(request: NextRequest) {
  if (!isSameOrigin(request.headers.get("origin"), request.nextUrl.origin)) {
    return NextResponse.json({ error: "Invalid request origin." }, { status: 403, headers: PRIVATE_HEADERS });
  }
  if (request.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
    return NextResponse.json({ error: "JSON content is required." }, { status: 415, headers: PRIVATE_HEADERS });
  }
  const parsed = await readBoundedJsonBody(request.body, 1024);
  if (!parsed.ok || !parsed.value || typeof parsed.value !== "object" || Array.isArray(parsed.value)) {
    return NextResponse.json({ error: "Invalid reminder schedule request." }, { status: 400, headers: PRIVATE_HEADERS });
  }
  const timeZone = (parsed.value as Record<string, unknown>).timeZone;
  if (!isTimeZone(timeZone)) {
    return NextResponse.json({ error: "A valid device timezone is required." }, { status: 400, headers: PRIVATE_HEADERS });
  }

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
  if (
    !membership ||
    !membership.department_id ||
    !membership.academic_level ||
    membership.matric_verification_status !== "verified"
  ) {
    return NextResponse.json({ error: "A verified student timetable is required before scheduling class reminders." }, { status: 403, headers: PRIVATE_HEADERS });
  }

  const { data: entries, error: entriesError } = await supabase
    .from("timetable_entries")
    .select("id,timetable_id,class_id,day_of_week,starts_at,venue")
    .eq("institution_id", membership.institution_id)
    .order("day_of_week")
    .order("starts_at");
  if (entriesError) {
    return NextResponse.json({ error: "Your timetable could not be checked." }, { status: 503, headers: PRIVATE_HEADERS });
  }
  if (!entries?.length) return NextResponse.json({ scheduled: 0 }, { headers: PRIVATE_HEADERS });

  const classIds = [...new Set(entries.map((entry) => entry.class_id))];
  const timetableIds = [...new Set(entries.map((entry) => entry.timetable_id))];
  const [classesResult, timetablesResult] = await Promise.all([
    supabase.from("classes")
      .select("id,course_id,department_id,academic_level")
      .in("id", classIds)
      .eq("department_id", membership.department_id)
      .eq("academic_level", membership.academic_level),
    supabase.from("timetables")
      .select("id,academic_session_id")
      .in("id", timetableIds)
      .eq("status", "published"),
  ]);
  if (classesResult.error || timetablesResult.error) {
    return NextResponse.json({ error: "Timetable access could not be verified." }, { status: 503, headers: PRIVATE_HEADERS });
  }

  const classes = classesResult.data ?? [];
  const courseIds = [...new Set(classes.map((item) => item.course_id))];
  const sessionIds = [...new Set((timetablesResult.data ?? [])
    .map((item) => item.academic_session_id)
    .filter((id): id is string => id !== null))];
  const [coursesResult, sessionsResult] = await Promise.all([
    courseIds.length
      ? supabase.from("courses").select("id,code").in("id", courseIds)
      : Promise.resolve({ data: [], error: null }),
    sessionIds.length
      ? supabase.from("academic_sessions").select("id,is_current").in("id", sessionIds).eq("is_current", true)
      : Promise.resolve({ data: [], error: null }),
  ]);
  if (coursesResult.error || sessionsResult.error) {
    return NextResponse.json({ error: "Timetable access could not be verified." }, { status: 503, headers: PRIVATE_HEADERS });
  }

  const classById = new Map(classes.map((item) => [item.id, item]));
  const courseById = new Map((coursesResult.data ?? []).map((item) => [item.id, item]));
  const currentSessionIds = new Set((sessionsResult.data ?? []).map((item) => item.id));
  const publishedTimetableIds = new Set((timetablesResult.data ?? [])
    .filter((item) => item.academic_session_id && currentSessionIds.has(item.academic_session_id))
    .map((item) => item.id));

  const now = new Date();
  const today = getZonedParts(now, timeZone);
  const localToday = new Date(Date.UTC(today.year, today.month - 1, today.day));
  const reminders: Array<{
    user_id: string;
    class_id: string;
    timetable_entry_id: string;
    title: string;
    remind_at: string;
    channel: "push";
    status: "pending";
  }> = [];

  for (const entry of entries) {
    const classRecord = classById.get(entry.class_id);
    const course = classRecord ? courseById.get(classRecord.course_id) : null;
    if (!classRecord || !course || !publishedTimetableIds.has(entry.timetable_id)) continue;
    const timeMatch = /^(?:([01]\\d|2[0-3])):([0-5]\\d)(?::[0-5]\\d)?$/.exec(entry.starts_at);
    if (!timeMatch || !Number.isInteger(entry.day_of_week) || entry.day_of_week < 0 || entry.day_of_week > 6) continue;

    for (let offset = 0; offset < SCHEDULE_DAYS; offset += 1) {
      const localDay = new Date(localToday);
      localDay.setUTCDate(localToday.getUTCDate() + offset);
      if (localDay.getUTCDay() !== entry.day_of_week) continue;
      const startsAt = localDateTimeToUtc(
        localDay.getUTCFullYear(),
        localDay.getUTCMonth() + 1,
        localDay.getUTCDate(),
        Number(timeMatch[1]),
        Number(timeMatch[2]),
        timeZone,
      );
      const remindAt = new Date(startsAt.getTime() - REMINDER_LEAD_MS);
      if (remindAt <= now || startsAt <= now) continue;
      reminders.push({
        user_id: userId,
        class_id: entry.class_id,
        timetable_entry_id: entry.id,
        title: `Class in 30 minutes: ${course.code}`,
        remind_at: remindAt.toISOString(),
        channel: "push",
        status: "pending",
      });
    }
  }

  if (!reminders.length) return NextResponse.json({ scheduled: 0 }, { headers: PRIVATE_HEADERS });
  const { error: insertError } = await supabase
    .from("reminders")
    .upsert(reminders, {
      onConflict: "user_id,timetable_entry_id,remind_at",
      ignoreDuplicates: true,
    });

  if (insertError) {
    return NextResponse.json({ error: "Class reminders could not be scheduled." }, { status: 503, headers: PRIVATE_HEADERS });
  }
  return NextResponse.json({ scheduled: reminders.length, horizonDays: SCHEDULE_DAYS }, { headers: PRIVATE_HEADERS });
}
