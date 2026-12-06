import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import { shapeStudentLoginResponse } from "../_shared/auth-responses.ts";

const headers = {
  "Content-Type": "application/json",
  "Cache-Control": "no-store, private",
};

function json(body: unknown, status = 200, origin?: string) {
  const responseHeaders = origin
    ? { ...headers, "Access-Control-Allow-Origin": origin, Vary: "Origin" }
    : headers;
  return new Response(JSON.stringify(body), { status, headers: responseHeaders });
}

async function sha256Hex(value: string): Promise<string> {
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

async function normalizeFailureTiming(startedAt: number) {
  const remaining = 300 - (performance.now() - startedAt);
  if (remaining > 0) await new Promise((resolve) => setTimeout(resolve, remaining));
}

Deno.serve(async (request: Request) => {
  const startedAt = performance.now();
  const origin = request.headers.get("origin");
  const allowedOrigins = (Deno.env.get("APP_ALLOWED_ORIGINS") ?? "").split(",").map((value) => value.trim()).filter(Boolean);
  const originAllowed = Boolean(origin && allowedOrigins.includes(origin));
  const genericFailure = async (status = 401) => {
    await normalizeFailureTiming(startedAt);
    return json({ error: "Unable to sign in with those details." }, status, originAllowed ? origin ?? undefined : undefined);
  };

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

  if (request.method !== "POST" || !originAllowed || !origin) return genericFailure(403);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const rateLimitSecret = Deno.env.get("AUTH_RATE_LIMIT_HMAC_SECRET");
  if (!supabaseUrl || !serviceRoleKey || !anonKey || !rateLimitSecret || rateLimitSecret.length < 32) {
    return json({ error: "Sign-in is temporarily unavailable." }, 503, origin);
  }

  let raw = "";
  try {
    raw = await request.text();
  } catch {
    return genericFailure();
  }
  if (new TextEncoder().encode(raw).byteLength > 8192) return genericFailure();

  let body: unknown;
  try {
    body = JSON.parse(raw);
  } catch {
    return genericFailure();
  }

  if (
    !body || typeof body !== "object" ||
    !("institutionId" in body) || typeof body.institutionId !== "string" || !isUuid(body.institutionId) ||
    !("matricNumberNormalized" in body) || typeof body.matricNumberNormalized !== "string" ||
    !("password" in body) || typeof body.password !== "string"
  ) return genericFailure();

  const institutionId = body.institutionId;
  const matric = body.matricNumberNormalized.trim();
  const password = body.password;
  if (matric.length < 2 || matric.length > 64 || password.length < 1 || password.length > 256) {
    return genericFailure();
  }

  // Only use the platform-provided client IP header after verifying that the
  // Supabase ingress overwrites it. Never trust arbitrary X-Forwarded-For.
  const clientIp = request.headers.get("cf-connecting-ip");
  if (!clientIp || clientIp.length > 128) {
    return json({ error: "Sign-in is temporarily unavailable." }, 503, origin);
  }

  const service = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const anon = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const ipHash = await hmacHex(rateLimitSecret, `ip:${clientIp}`);
  const matricHash = await hmacHex(rateLimitSecret, `matric:${institutionId}:${matric}`);
  const settings = { p_limit: 5, p_window_seconds: 900, p_base_backoff_seconds: 30 };

  const [ipLimit, matricLimit] = await Promise.all([
    service.rpc("consume_auth_rate_limit", { p_bucket_type: "ip", p_bucket_hash: ipHash, ...settings }),
    service.rpc("consume_auth_rate_limit", { p_bucket_type: "matric", p_bucket_hash: matricHash, ...settings }),
  ]);
  if (ipLimit.error || matricLimit.error) {
    return json({ error: "Sign-in is temporarily unavailable." }, 503, origin);
  }
  if (ipLimit.data?.[0]?.allowed !== true || matricLimit.data?.[0]?.allowed !== true) {
    return genericFailure(429);
  }

  const { data: resolved, error: resolveError } = await service.rpc("resolve_student_login", {
    p_institution_id: institutionId,
    p_matric_number_normalized: matric,
  });
  if (resolveError) return json({ error: "Sign-in is temporarily unavailable." }, 503, origin);

  const account = Array.isArray(resolved) ? resolved[0] : null;
  const loginEmail = account?.auth_login_email
    ? account.auth_login_email
    : `unknown-${await sha256Hex(`${institutionId}:${matric}`)}@students.classclock.invalid`;

  const { data: authData, error: authError } = await anon.auth.signInWithPassword({
    email: loginEmail,
    password,
  });

  const shaped = shapeStudentLoginResponse({
    resolvedUserId: account?.auth_user_id ?? null,
    authenticatedUserId: authError ? null : authData.user?.id ?? null,
    session: authError || !authData.session ? null : {
      access_token: authData.session.access_token,
      refresh_token: authData.session.refresh_token,
      expires_at: authData.session.expires_at ?? null,
      expires_in: authData.session.expires_in,
      token_type: authData.session.token_type,
    },
    passwordResetRequired: account?.password_reset_required === true,
  });
  if (shaped.status !== 200) return genericFailure();

  // Return only session material. Never return the internal email alias or roster mapping.
  return json(shaped.body, 200, origin);
});
