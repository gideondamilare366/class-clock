import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";

export const dynamic = "force-dynamic";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const MAX_IMPORT_ROWS = 500;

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
    .from("platform_roles")
    .select("role")
    .eq("user_id", userId)
    .eq("role", "super_admin")
    .is("revoked_at", null)
    .maybeSingle();

  if (platformError) return null;
  if (platformRole?.role === "super_admin") {
    const { data, error } = await supabase.from("institutions").select("id");
    if (error) return null;
    return { supabase, userId, institutionIds: (data ?? []).map((row) => row.id) };
  }

  const { data, error } = await supabase
    .from("institution_memberships")
    .select("institution_id")
    .eq("user_id", userId)
    .eq("role", "admin")
    .eq("status", "active");
  if (error || !data?.length) return null;

  return {
    supabase,
    userId,
    institutionIds: [...new Set(data.map((row) => row.institution_id))],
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

async function readJson(request: NextRequest, maxBytes = 1024 * 1024): Promise<{ body?: unknown; response?: NextResponse }> {
  let raw: string;
  try {
    raw = await request.text();
  } catch {
    return { response: NextResponse.json({ error: "Invalid request body." }, { status: 400 }) };
  }
  if (new TextEncoder().encode(raw).byteLength > maxBytes) {
    return { response: NextResponse.json({ error: "Request is too large." }, { status: 413 }) };
  }
  try {
    return { body: JSON.parse(raw) as unknown };
  } catch {
    return { response: NextResponse.json({ error: "Invalid JSON body." }, { status: 400 }) };
  }
}

function denied() {
  return NextResponse.json({ error: "Administrative access required." }, { status: 403 });
}

export async function GET() {
  const context = await getAdminContext();
  if (!context) return denied();
  if (!context.institutionIds.length) {
    return NextResponse.json({ institutions: [], departments: [], roster: [] }, {
      headers: { "Cache-Control": "private, no-store" },
    });
  }

  const [institutions, departments, roster] = await Promise.all([
    context.supabase.from("institutions").select("id,name").in("id", context.institutionIds).order("name"),
    context.supabase.from("departments").select("id,institution_id,name,code").in("institution_id", context.institutionIds).order("name"),
    context.supabase.from("student_roster")
      .select("id,institution_id,department_id,matric_number,display_name,status,password_reset_required,imported_at")
      .in("institution_id", context.institutionIds)
      .order("imported_at", { ascending: false })
      .limit(500),
  ]);

  if (institutions.error || departments.error || roster.error) {
    return NextResponse.json({ error: "Could not load roster records." }, { status: 503 });
  }

  const rosterRows = roster.data ?? [];
  const claimStatus = rosterRows.length
    ? await context.supabase.rpc("get_student_roster_claim_status", {
        p_roster_ids: rosterRows.map((row) => row.id),
      })
    : { data: [], error: null };

  if (claimStatus.error) {
    return NextResponse.json({ error: "Could not load claim status." }, { status: 503 });
  }

  const statusByRoster = new Map((claimStatus.data ?? []).map((row) => [row.roster_id, {
    status: row.claim_status,
    expiresAt: row.expires_at,
  }]));

  return NextResponse.json({
    institutions: institutions.data ?? [],
    departments: departments.data ?? [],
    roster: rosterRows.map((row) => ({
      ...row,
      claim: statusByRoster.get(row.id) ?? { status: "unknown", expiresAt: null },
    })),
  }, { headers: { "Cache-Control": "private, no-store" } });
}

export async function POST(request: NextRequest) {
  if (!sameOrigin(request)) return NextResponse.json({ error: "Invalid request origin." }, { status: 403 });
  const context = await getAdminContext();
  if (!context) return denied();

  const parsed = await readJson(request);
  if (parsed.response) return parsed.response;
  if (!parsed.body || typeof parsed.body !== "object") {
    return NextResponse.json({ error: "Invalid request." }, { status: 400 });
  }

  const body = parsed.body as Record<string, unknown>;
  if (body.action === "import") {
    if (!Array.isArray(body.rows) || body.rows.length < 1 || body.rows.length > MAX_IMPORT_ROWS) {
      return NextResponse.json({ error: `Import between 1 and ${MAX_IMPORT_ROWS} rows at a time.` }, { status: 400 });
    }

    const pilotInstitutionId = process.env.CLASS_CLOCK_PILOT_INSTITUTION_ID;
    const pilotDepartmentId = process.env.CLASS_CLOCK_PILOT_DEPARTMENT_ID;
    if (!pilotInstitutionId || !pilotDepartmentId || !UUID.test(pilotInstitutionId) || !UUID.test(pilotDepartmentId)) {
      return NextResponse.json({ error: "FUADSI Computer Science provisioning is not configured. No roster import is allowed yet." }, { status: 503 });
    }

    const seen = new Set<string>();
    const importBatchId = crypto.randomUUID();
    const rows: Array<{
      institution_id: string;
      department_id: string;
      matric_number: string;
      matric_number_normalized: string;
      display_name: string | null;
      import_batch_id: string;
      imported_by: string;
    }> = [];

    for (const value of body.rows) {
      if (!value || typeof value !== "object") return NextResponse.json({ error: "An import row is invalid." }, { status: 400 });
      const row = value as Record<string, unknown>;
      const institutionId = row.institutionId;
      const departmentId = row.departmentId;
      const matricNumber = typeof row.matricNumber === "string" ? row.matricNumber.trim() : "";
      const displayName = typeof row.displayName === "string" ? row.displayName.trim() : "";

      if (
        typeof institutionId !== "string" || !UUID.test(institutionId) ||
        typeof departmentId !== "string" || !UUID.test(departmentId) ||
        !context.institutionIds.includes(institutionId) ||
        institutionId !== pilotInstitutionId || departmentId !== pilotDepartmentId ||
        matricNumber.length < 2 || matricNumber.length > 64 ||
        displayName.length > 120
      ) {
        return NextResponse.json({ error: "An import row contains invalid or out-of-scope data." }, { status: 400 });
      }

      // FUADSI matric normalization is deliberately trim-only until the
      // institution confirms whether case folding or punctuation removal is valid.
      const normalized = matricNumber;
      const key = `${institutionId}:${normalized}`;
      if (seen.has(key)) return NextResponse.json({ error: "The file contains duplicate matric numbers." }, { status: 409 });
      seen.add(key);

      rows.push({
        institution_id: institutionId,
        department_id: departmentId,
        matric_number: matricNumber,
        matric_number_normalized: normalized,
        display_name: displayName || null,
        import_batch_id: importBatchId,
        imported_by: context.userId,
      });
    }

    const departmentIds = [...new Set(rows.map((row) => row.department_id))];
    const { data: validDepartments, error: departmentError } = await context.supabase
      .from("departments")
      .select("id,institution_id")
      .in("id", departmentIds);

    if (departmentError) return NextResponse.json({ error: "Could not validate departments." }, { status: 503 });
    const departmentInstitution = new Map((validDepartments ?? []).map((row) => [row.id, row.institution_id]));
    if (rows.some((row) => departmentInstitution.get(row.department_id) !== row.institution_id)) {
      return NextResponse.json({ error: "A department does not belong to its selected institution." }, { status: 400 });
    }

    const { data, error } = await context.supabase.from("student_roster").insert(rows).select("id");
    if (error) {
      return NextResponse.json({
        error: error.code === "23505"
          ? "One or more matric numbers already exist in this institution."
          : "The roster import was rejected by the database security policies.",
      }, { status: error.code === "23505" ? 409 : 403 });
    }

    return NextResponse.json({ importedCount: data?.length ?? 0 }, {
      status: 201,
      headers: { "Cache-Control": "private, no-store" },
    });
  }

  if (body.action === "issue-claim") {
    const rosterId = body.rosterId;
    if (typeof rosterId !== "string" || !UUID.test(rosterId)) {
      return NextResponse.json({ error: "Choose a valid roster entry." }, { status: 400 });
    }

    const { data: rosterRow, error: rosterError } = await context.supabase
      .from("student_roster").select("id").eq("id", rosterId).maybeSingle();
    if (rosterError || !rosterRow) return NextResponse.json({ error: "Roster entry is unavailable." }, { status: 404 });

    const { data: sessionData, error: sessionError } = await context.supabase.auth.getSession();
    const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const publishableKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
    if (sessionError || !sessionData.session?.access_token || !supabaseUrl || !publishableKey) {
      return NextResponse.json({ error: "Claim issuance is temporarily unavailable." }, { status: 503 });
    }

    const response = await fetch(`${supabaseUrl.replace(/\/$/, "")}/functions/v1/issue-student-claim`, {
      method: "POST",
      headers: {
        apikey: publishableKey,
        Authorization: `Bearer ${sessionData.session.access_token}`,
        "Content-Type": "application/json",
      },
      cache: "no-store",
      body: JSON.stringify({ rosterId }),
    });
    const result = await response.json() as { claimCode?: string; expiresAt?: string };
    if (!response.ok || !result.claimCode || !result.expiresAt) {
      return NextResponse.json({ error: "A claim code could not be issued. Check the roster entry and existing claim status." }, {
        status: response.status === 409 ? 409 : 503,
        headers: { "Cache-Control": "private, no-store" },
      });
    }

    return NextResponse.json(result, {
      status: 201,
      headers: { "Cache-Control": "private, no-store" },
    });
  }


  if (body.action === "reset-password") {
    const rosterId = body.rosterId;
    if (typeof rosterId !== "string" || !UUID.test(rosterId)) {
      return NextResponse.json({ error: "Choose a valid roster entry." }, { status: 400 });
    }

    const { data: rosterRow, error: rosterError } = await context.supabase
      .from("student_roster").select("id,status").eq("id", rosterId).maybeSingle();
    if (rosterError || !rosterRow || rosterRow.status !== "claimed") {
      return NextResponse.json({ error: "The student account is unavailable for recovery." }, { status: 404 });
    }

    const { data: sessionData, error: sessionError } = await context.supabase.auth.getSession();
    const supabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const publishableKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
    if (sessionError || !sessionData.session?.access_token || !supabaseUrl || !publishableKey) {
      return NextResponse.json({ error: "Password recovery is temporarily unavailable." }, { status: 503 });
    }

    const response = await fetch(`${supabaseUrl.replace(/\/$/, "")}/functions/v1/admin-reset-student-password`, {
      method: "POST",
      headers: {
        apikey: publishableKey,
        Authorization: `Bearer ${sessionData.session.access_token}`,
        "Content-Type": "application/json",
      },
      cache: "no-store",
      body: JSON.stringify({ rosterId }),
    });
    const result = await response.json() as { temporaryPassword?: string; error?: string };
    if (!response.ok || !result.temporaryPassword) {
      return NextResponse.json({ error: result.error ?? "Password recovery could not be completed." }, {
        status: response.status === 404 ? 404 : 503,
        headers: { "Cache-Control": "private, no-store" },
      });
    }

    return NextResponse.json(result, {
      status: 201,
      headers: { "Cache-Control": "private, no-store" },
    });
  }

  if (body.action === "revoke-claim") {
    const rosterId = body.rosterId;
    if (typeof rosterId !== "string" || !UUID.test(rosterId)) {
      return NextResponse.json({ error: "Choose a valid roster entry." }, { status: 400 });
    }
    const { data, error } = await context.supabase.rpc("revoke_student_claim", { p_roster_id: rosterId });
    if (error || data !== true) return NextResponse.json({ error: "The pending claim could not be revoked." }, { status: 409 });
    return NextResponse.json({ revoked: true }, { headers: { "Cache-Control": "private, no-store" } });
  }

  return NextResponse.json({ error: "Unsupported roster action." }, { status: 400 });
}

export async function PATCH(request: NextRequest) {
  if (!sameOrigin(request)) return NextResponse.json({ error: "Invalid request origin." }, { status: 403 });
  const context = await getAdminContext();
  if (!context) return denied();

  const parsed = await readJson(request, 4096);
  if (parsed.response) return parsed.response;
  if (!parsed.body || typeof parsed.body !== "object") return NextResponse.json({ error: "Invalid request." }, { status: 400 });

  const body = parsed.body as Record<string, unknown>;
  const rosterId = body.rosterId;
  const action = body.action;
  if (typeof rosterId !== "string" || !UUID.test(rosterId) || (action !== "suspend" && action !== "reactivate")) {
    return NextResponse.json({ error: "Choose a valid roster action." }, { status: 400 });
  }

  const nextStatus = action === "suspend" ? "suspended" : "claimed";
  const { data, error } = await context.supabase.from("student_roster")
    .update({ status: nextStatus })
    .eq("id", rosterId)
    .select("id,status")
    .maybeSingle();

  if (error || !data) {
    return NextResponse.json({ error: "The account status change was rejected." }, { status: 409 });
  }

  return NextResponse.json({ id: data.id, status: data.status }, {
    headers: { "Cache-Control": "private, no-store" },
  });
}
