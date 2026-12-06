import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store, private" },
  });
}

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function temporaryPassword(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST" || request.headers.has("origin")) {
    return json({ error: "Request not accepted." }, 403);
  }

  const authorization = request.headers.get("Authorization");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!authorization?.startsWith("Bearer ") || !supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ error: "Administrator verification required." }, 401);
  }

  let body: unknown;
  try {
    const raw = await request.text();
    if (new TextEncoder().encode(raw).byteLength > 4096) return json({ error: "Invalid request." }, 413);
    body = JSON.parse(raw);
  } catch {
    return json({ error: "Invalid request." }, 400);
  }
  if (!body || typeof body !== "object" || !("rosterId" in body) || typeof body.rosterId !== "string") {
    return json({ error: "Invalid request." }, 400);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const [{ data: userData, error: userError }, { data: claimsData, error: claimsError }] = await Promise.all([
    userClient.auth.getUser(),
    userClient.auth.getClaims(),
  ]);

  if (userError || claimsError || !userData.user || claimsData?.claims?.aal !== "aal2") {
    return json({ error: "Verified administrator MFA is required." }, 403);
  }

  const { data: roster, error: rosterError } = await userClient
    .from("student_roster")
    .select("id,auth_user_id,status")
    .eq("id", body.rosterId)
    .maybeSingle();

  if (rosterError || !roster || roster.status !== "claimed" || !roster.auth_user_id) {
    return json({ error: "The student account is unavailable for recovery." }, 404);
  }

  const { data: markedUserId, error: markError } = await userClient.rpc("mark_student_password_reset", {
    p_roster_id: roster.id,
  });
  if (markError || markedUserId !== roster.auth_user_id) {
    return json({ error: "The password reset could not be authorized." }, 403);
  }

  const password = temporaryPassword();
  const service = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { error: updateError } = await service.auth.admin.updateUserById(roster.auth_user_id, {
    password,
  });

  if (updateError) {
    // Keep password_reset_required=true. Existing passwords can still reach
    // only the forced password-change screen, not Student data protected by RLS.
    return json({ error: "The account is locked to password recovery, but the temporary credential could not be issued. Retry or escalate to the project owner." }, 503);
  }

  const { error: proofError } = await service.rpc("record_student_password_reset_proof", {
    p_roster_id: roster.id,
    p_temporary_password_hash: await sha256Hex(password),
  });
  if (proofError) {
    // Without this server-recorded hash proof, the Student cannot clear the reset lock.
    return json({ error: "The temporary password was set, but reset verification could not be recorded. Retry through the administrator." }, 503);
  }

  // This credential is returned once to the authenticated Admin for delivery
  // through the institution's approved out-of-band channel. Never log it.
  return json({ temporaryPassword: password }, 201);
});
