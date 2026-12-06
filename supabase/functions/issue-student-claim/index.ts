import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const jsonHeaders = {
  "Content-Type": "application/json",
  "Cache-Control": "no-store, private",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: jsonHeaders });
}

async function sha256Hex(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
}

function randomClaimCode(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") return json({ error: "Request not accepted." }, 405);

  // This endpoint is intended to be called server-to-server by the Admin app.
  // Browser-origin calls are rejected; the Next.js route must enforce same-origin.
  if (request.headers.has("origin")) return json({ error: "Request not accepted." }, 403);

  const authorization = request.headers.get("Authorization");
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!authorization?.startsWith("Bearer ") || !supabaseUrl || !anonKey) {
    return json({ error: "Request not accepted." }, 401);
  }

  let raw = "";
  try {
    raw = await request.text();
  } catch {
    return json({ error: "Request not accepted." }, 400);
  }
  if (new TextEncoder().encode(raw).byteLength > 4096) {
    return json({ error: "Request not accepted." }, 413);
  }

  let body: unknown;
  try {
    body = JSON.parse(raw);
  } catch {
    return json({ error: "Request not accepted." }, 400);
  }

  if (!body || typeof body !== "object" || !("rosterId" in body) || typeof body.rosterId !== "string") {
    return json({ error: "Request not accepted." }, 400);
  }

  const client = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const [{ data: userData, error: userError }, { data: claimsData, error: claimsError }] = await Promise.all([
    client.auth.getUser(),
    client.auth.getClaims(),
  ]);

  if (userError || claimsError || !userData.user || claimsData?.claims?.aal !== "aal2") {
    return json({ error: "Administrator MFA verification is required." }, 403);
  }

  const code = randomClaimCode();
  const codeHash = await sha256Hex(code);
  const expiry = new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString();

  const { data: claimId, error } = await client.rpc("issue_student_claim", {
    p_roster_id: body.rosterId,
    p_code_hash: codeHash,
    p_expires_at: expiry,
  });

  if (error || typeof claimId !== "string") {
    return json({ error: "A claim code could not be issued for this roster entry." }, 409);
  }

  // The plaintext code is returned once. Never log it or persist it in audit data.
  return json({ claimCode: code, expiresAt: expiry }, 201);
});
