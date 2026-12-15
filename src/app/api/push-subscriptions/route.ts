import { NextResponse, type NextRequest } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { isSameOrigin, readBoundedJsonBody } from "@/lib/security/request-validation";

export const dynamic = "force-dynamic";
const PRIVATE_HEADERS = { "Cache-Control": "private, no-store" };

type PushSubscriptionPayload = {
  endpoint: string;
  keys: { p256dh: string; auth: string };
};

function isAllowedPushEndpoint(value: unknown): value is string {
  if (typeof value !== "string" || value.length > 2048) return false;
  try {
    const url = new URL(value);
    const host = url.hostname.toLowerCase();
    const allowedHost =
      host === "fcm.googleapis.com" ||
      host.endsWith(".push.services.mozilla.com") ||
      host.endsWith(".push.apple.com") ||
      host === "notify.windows.com" ||
      host.endsWith(".notify.windows.com");
    return url.protocol === "https:" && url.port === "" && allowedHost && !url.username && !url.password;
  } catch {
    return false;
  }
}

function parseSubscription(value: unknown): PushSubscriptionPayload | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const record = value as Record<string, unknown>;
  const keys = record.keys;
  if (!keys || typeof keys !== "object" || Array.isArray(keys)) return null;
  const keyRecord = keys as Record<string, unknown>;
  const p256dh = keyRecord.p256dh;
  const auth = keyRecord.auth;
  if (
    !isAllowedPushEndpoint(record.endpoint) ||
    typeof p256dh !== "string" || !/^[A-Za-z0-9_-]{80,100}$/.test(p256dh) ||
    typeof auth !== "string" || !/^[A-Za-z0-9_-]{16,32}$/.test(auth)
  ) return null;
  return { endpoint: record.endpoint, keys: { p256dh, auth } };
}

async function authenticatedClient() {
  const supabase = await createClient();
  const { data, error } = await supabase.auth.getUser();
  if (error || !data.user?.id) return { supabase, userId: null };
  return { supabase, userId: data.user.id };
}

export async function POST(request: NextRequest) {
  if (!isSameOrigin(request.headers.get("origin"), request.nextUrl.origin)) {
    return NextResponse.json({ error: "Invalid request origin." }, { status: 403, headers: PRIVATE_HEADERS });
  }
  if (request.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
    return NextResponse.json({ error: "JSON content is required." }, { status: 415, headers: PRIVATE_HEADERS });
  }
  const parsed = await readBoundedJsonBody(request.body, 8192);
  if (!parsed.ok) {
    return NextResponse.json({ error: "Invalid push subscription." }, { status: 400, headers: PRIVATE_HEADERS });
  }
  const subscription = parseSubscription(parsed.value);
  if (!subscription) {
    return NextResponse.json({ error: "Invalid push subscription." }, { status: 400, headers: PRIVATE_HEADERS });
  }

  const { supabase, userId } = await authenticatedClient();
  if (!userId) {
    return NextResponse.json({ error: "Authentication required." }, { status: 401, headers: PRIVATE_HEADERS });
  }

  // Never transfer an endpoint from another account. Remove only this user's
  // previous copy, then insert; a globally-owned endpoint collision fails closed.
  const { error: deleteError } = await supabase
    .from("user_push_subscriptions")
    .delete()
    .eq("user_id", userId)
    .eq("endpoint", subscription.endpoint);
  if (deleteError) {
    return NextResponse.json({ error: "The device subscription could not be updated." }, { status: 503, headers: PRIVATE_HEADERS });
  }

  const { error } = await supabase.from("user_push_subscriptions").insert({
    user_id: userId,
    endpoint: subscription.endpoint,
    p256dh: subscription.keys.p256dh,
    auth_secret: subscription.keys.auth,
    user_agent: request.headers.get("user-agent")?.slice(0, 512) ?? null,
  });
  if (error) {
    const deviceLimitReached =
      error.code === "23514" &&
      error.message.toLowerCase().includes("maximum of 10 push subscriptions");
    return NextResponse.json(
      {
        error: deviceLimitReached
          ? "You can register up to 10 devices. Remove an old device before adding another."
          : "The device subscription could not be saved.",
      },
      { status: deviceLimitReached ? 429 : 409, headers: PRIVATE_HEADERS },
    );
  }

  return new NextResponse(null, { status: 204, headers: PRIVATE_HEADERS });
}

export async function DELETE(request: NextRequest) {
  if (!isSameOrigin(request.headers.get("origin"), request.nextUrl.origin)) {
    return NextResponse.json({ error: "Invalid request origin." }, { status: 403, headers: PRIVATE_HEADERS });
  }
  if (request.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") {
    return NextResponse.json({ error: "JSON content is required." }, { status: 415, headers: PRIVATE_HEADERS });
  }
  const parsed = await readBoundedJsonBody(request.body, 4096);
  if (!parsed.ok || !parsed.value || typeof parsed.value !== "object" || Array.isArray(parsed.value)) {
    return NextResponse.json({ error: "Invalid push subscription." }, { status: 400, headers: PRIVATE_HEADERS });
  }
  const endpoint = (parsed.value as Record<string, unknown>).endpoint;
  if (!isAllowedPushEndpoint(endpoint)) {
    return NextResponse.json({ error: "Invalid push subscription." }, { status: 400, headers: PRIVATE_HEADERS });
  }

  const { supabase, userId } = await authenticatedClient();
  if (!userId) {
    return NextResponse.json({ error: "Authentication required." }, { status: 401, headers: PRIVATE_HEADERS });
  }

  const { error } = await supabase
    .from("user_push_subscriptions")
    .delete()
    .eq("user_id", userId)
    .eq("endpoint", endpoint);
  if (error) {
    return NextResponse.json({ error: "The device subscription could not be removed." }, { status: 503, headers: PRIVATE_HEADERS });
  }
  return new NextResponse(null, { status: 204, headers: PRIVATE_HEADERS });
}
