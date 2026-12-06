import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const baseHeaders = { "Content-Type": "application/json", "Cache-Control": "no-store, private" };

function json(body: unknown, status = 200, origin?: string) {
  const headers = origin
    ? { ...baseHeaders, "Access-Control-Allow-Origin": origin, Vary: "Origin" }
    : baseHeaders;
  return new Response(JSON.stringify(body), { status, headers });
}

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (request: Request) => {
  const origin = request.headers.get("origin");
  const allowedOrigins = (Deno.env.get("APP_ALLOWED_ORIGINS") ?? "")
    .split(",").map((value) => value.trim()).filter(Boolean);
  const originAllowed = Boolean(origin && allowedOrigins.includes(origin));

  if (request.method === "OPTIONS") {
    if (!originAllowed || !origin) return json({ error: "Request not accepted." }, 403);
    return new Response(null, {
      status: 204,
      headers: {
        "Access-Control-Allow-Origin": origin,
        "Access-Control-Allow-Methods": "POST, OPTIONS",
        "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
        "Access-Control-Max-Age": "600",
        Vary: "Origin",
      },
    });
  }

  if (request.method !== "POST" || !originAllowed || !origin) {
    return json({ error: "Request not accepted." }, 403);
  }

  const authorization = request.headers.get("Authorization");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!authorization?.startsWith("Bearer ") || !supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ error: "Authentication required." }, 401, origin);
  }

  let body: unknown;
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).byteLength > 4096) return json({ error: "Invalid request." }, 413, origin);
    body = JSON.parse(raw);
  } catch {
    return json({ error: "Invalid request." }, 400, origin);
  }

  if (!body || typeof body !== "object" || !("password" in body) || typeof body.password !== "string") {
    return json({ error: "Invalid request." }, 400, origin);
  }
  const password = body.password;
  if (password.length < 12 || password.length > 256) {
    return json({ error: "Use a password between 12 and 256 characters." }, 400, origin);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const [{ data: userData, error: userError }, { data: claimsData, error: claimsError }] = await Promise.all([
    userClient.auth.getUser(),
    userClient.auth.getClaims(),
  ]);
  if (userError || claimsError || !userData.user || claimsData?.claims?.sub !== userData.user.id) {
    return json({ error: "Authentication required." }, 401, origin);
  }

  const { data: pending, error: pendingError } = await userClient.rpc("get_my_password_reset_status");
  if (pendingError || pending !== true) {
    return json({ error: "No password reset is pending for this account." }, 409, origin);
  }

  const service = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: roster, error: rosterError } = await service
    .from("student_roster")
    .select("id")
    .eq("auth_user_id", userData.user.id)
    .eq("status", "claimed")
    .eq("password_reset_required", true)
    .maybeSingle();

  if (rosterError || !roster) return json({ error: "The account recovery state is unavailable." }, 409, origin);

  const newPasswordHash = await sha256Hex(password);
  const { data: isDifferent, error: validateError } = await service.rpc("validate_student_password_reset", {
    p_roster_id: roster.id,
    p_new_password_hash: newPasswordHash,
  });
  if (validateError || isDifferent !== true) {
    return json({ error: "Choose a password different from the temporary password." }, 400, origin);
  }

  const { error: updateError } = await service.auth.admin.updateUserById(userData.user.id, { password });
  if (updateError) return json({ error: "The password could not be updated. Your account remains restricted." }, 503, origin);

  const { data: completed, error: completeError } = await service.rpc("complete_student_password_reset", {
    p_roster_id: roster.id,
    p_auth_user_id: userData.user.id,
  });
  if (completeError || completed !== true) {
    return json({ error: "The password changed, but the recovery lock could not be cleared. Contact the administrator." }, 503, origin);
  }

  return json({ completed: true }, 200, origin);
});
