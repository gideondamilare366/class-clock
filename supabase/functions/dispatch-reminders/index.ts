import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";

function tokenRole(authorization: string | null): string | null {
  if (!authorization?.startsWith("Bearer ")) return null;
  const parts = authorization.slice(7).split(".");
  if (parts.length !== 3) return null;
  try {
    const payload = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const decoded = JSON.parse(atob(payload));
    return typeof decoded.role === "string" ? decoded.role : null;
  } catch {
    return null;
  }
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: { "Content-Type": "application/json", "Allow": "POST" },
    });
  }

  // Scheduled privileged task: only service-role JWTs may trigger delivery.
  if (tokenRole(request.headers.get("Authorization")) !== "service_role") {
    return new Response(JSON.stringify({ error: "Forbidden" }), {
      status: 403,
      headers: { "Content-Type": "application/json" },
    });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return new Response(JSON.stringify({ error: "Function secrets are not configured" }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const now = new Date().toISOString();
  const { data: dueReminders, error: readError } = await supabase
    .from("reminders")
    .select("id,user_id,title,remind_at")
    .eq("status", "pending")
    .eq("channel", "in_app")
    .lte("remind_at", now)
    .order("remind_at", { ascending: true })
    .limit(100);

  if (readError) {
    return new Response(JSON.stringify({ error: "Could not read due reminders" }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }

  let delivered = 0;
  let failed = 0;
  for (const reminder of dueReminders ?? []) {
    const { error: notificationError } = await supabase
      .from("notifications")
      .upsert({
        reminder_id: reminder.id,
        user_id: reminder.user_id,
        title: reminder.title,
        body: "Your scheduled Class Clock reminder is due.",
        category: "reminder",
      }, { onConflict: "reminder_id", ignoreDuplicates: true });

    if (notificationError) {
      failed += 1;
      continue;
    }

    const { error: updateError } = await supabase
      .from("reminders")
      .update({ status: "sent" })
      .eq("id", reminder.id)
      .eq("status", "pending");

    if (updateError) {
      failed += 1;
      continue;
    }
    delivered += 1;
  }

  return new Response(JSON.stringify({
    processed: (dueReminders ?? []).length,
    delivered,
    failed,
    channel: "in_app",
    checked_at: now,
  }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
});
