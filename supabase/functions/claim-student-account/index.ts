import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const responseHeaders = {
  "Content-Type": "application/json",
  "Cache-Control": "no-store, private",
};

function json(body: unknown, status = 200, origin?: string) {
  const headers = origin
    ? { ...responseHeaders, "Access-Control-Allow-Origin": origin, Vary: "Origin" }
    : responseHeaders;
  return new Response(JSON.stringify(body), { status, headers });
}

async function digestHex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function hmacHex(secret: string, value: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(value));
  return Array.from(new Uint8Array(signature), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function isUuid(value: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}

Deno.serve(async (request: Request) => {
  const origin = request.headers.get("origin");
  const allowedOrigins = (Deno.env.get("APP_ALLOWED_ORIGINS") ?? "").split(",").map((value) => value.trim()).filter(Boolean);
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
    return json({ error: "Unable to claim this account." }, 403);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const rateLimitSecret = Deno.env.get("AUTH_RATE_LIMIT_HMAC_SECRET");

  // Do not weaken throttling when configuration is missing. The HMAC key is a
  // production secret and must be provisioned only through the owner's approval.
  if (!supabaseUrl || !serviceRoleKey || !rateLimitSecret || rateLimitSecret.length < 32) {
    return json({ error: "Account activation is temporarily unavailable." }, 503, origin);
  }

  let raw = "";
  try {
    raw = await request.text();
  } catch {
    return json({ error: "Unable to claim this account." }, 400, origin);
  }
  if (new TextEncoder().encode(raw).byteLength > 8192) {
    return json({ error: "Unable to claim this account." }, 413, origin);
  }

  let body: unknown;
  try {
    body = JSON.parse(raw);
  } catch {
    return json({ error: "Unable to claim this account." }, 400, origin);
  }

  if (
    !body || typeof body !== "object" ||
    !("institutionId" in body) || typeof body.institutionId !== "string" || !isUuid(body.institutionId) ||
    !("matricNumberNormalized" in body) || typeof body.matricNumberNormalized !== "string" ||
    !("claimCode" in body) || typeof body.claimCode !== "string" ||
    !("password" in body) || typeof body.password !== "string"
  ) {
    return json({ error: "Unable to claim this account." }, 400, origin);
  }

  const institutionId = body.institutionId;
  const matric = body.matricNumberNormalized.trim();
  const claimCode = body.claimCode.trim();
  const password = body.password;
  if (
    matric.length < 2 || matric.length > 64 ||
    claimCode.length < 32 || claimCode.length > 128 ||
    password.length < 12 || password.length > 256
  ) {
    return json({ error: "Unable to claim this account." }, 400, origin);
  }

  // The trusted client IP header must be confirmed for the deployed Supabase
  // ingress before enabling this function. Never fall back to client-supplied
  // X-Forwarded-For values.
  const clientIp = request.headers.get("cf-connecting-ip");
  if (!clientIp || clientIp.length > 128) {
    return json({ error: "Account activation is temporarily unavailable." }, 503, origin);
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const ipHash = await hmacHex(rateLimitSecret, `ip:${clientIp}`);
  const matricHash = await hmacHex(rateLimitSecret, `matric:${institutionId}:${matric}`);
  const rateSettings = {
    p_limit: 5,
    p_window_seconds: 900,
    p_base_backoff_seconds: 30,
  };

  const [ipLimit, matricLimit] = await Promise.all([
    supabase.rpc("consume_auth_rate_limit", {
      p_bucket_type: "ip",
      p_bucket_hash: ipHash,
      ...rateSettings,
    }),
    supabase.rpc("consume_auth_rate_limit", {
      p_bucket_type: "matric",
      p_bucket_hash: matricHash,
      ...rateSettings,
    }),
  ]);

  if (ipLimit.error || matricLimit.error) {
    return json({ error: "Account activation is temporarily unavailable." }, 503, origin);
  }
  const ipAllowed = ipLimit.data?.[0]?.allowed === true;
  const matricAllowed = matricLimit.data?.[0]?.allowed === true;
  if (!ipAllowed || !matricAllowed) {
    return json({ error: "Unable to claim this account. Try again later." }, 429, origin);
  }

  const codeHash = await digestHex(claimCode);
  const reservationId = crypto.randomUUID();
  const { data: reserved, error: reserveError } = await supabase.rpc("reserve_student_claim", {
    p_institution_id: institutionId,
    p_matric_number_normalized: matric,
    p_code_hash: codeHash,
    p_reservation_id: reservationId,
  });

  const roster = Array.isArray(reserved) ? reserved[0] : null;
  if (reserveError || !roster?.roster_id) {
    return json({ error: "Unable to claim this account. Check the details or contact your institution." }, 400, origin);
  }

  // Supabase Auth uses a random opaque internal alias. It is not a personal
  // email address, is never shown as a login identifier, and is not used for recovery.
  const internalEmail = `student-${crypto.randomUUID()}@students.classclock.invalid`;
  const { data: created, error: createError } = await supabase.auth.admin.createUser({
    email: internalEmail,
    password,
    email_confirm: true,
  });

  if (createError || !created.user) {
    await supabase.rpc("release_student_claim", { p_reservation_id: reservationId });
    return json({ error: "Unable to claim this account. Check the details or contact your institution." }, 400, origin);
  }

  const { error: completeError } = await supabase.rpc("complete_student_claim", {
    p_reservation_id: reservationId,
    p_auth_user_id: created.user.id,
    p_auth_login_email: internalEmail,
  });

  if (completeError) {
    // Best-effort cleanup. If Auth deletion fails, the account remains unusable
    // without a linked active membership and must be reconciled by an Admin.
    await supabase.auth.admin.deleteUser(created.user.id);
    await supabase.rpc("release_student_claim", { p_reservation_id: reservationId });
    return json({ error: "Unable to complete account activation. Contact your institution." }, 503, origin);
  }

  return json({ claimed: true }, 201, origin);
});
