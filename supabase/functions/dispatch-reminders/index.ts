import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import webpush from "npm:web-push@3.6.7";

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

function isAllowedPushEndpoint(value: string): boolean {
  try {
    const url = new URL(value);
    const host = url.hostname.toLowerCase();
    const allowedHost =
      host === "fcm.googleapis.com" ||
      host.endsWith(".push.services.mozilla.com") ||
      host.endsWith(".push.apple.com") ||
      host === "notify.windows.com" ||
      host.endsWith(".notify.windows.com");
    return url.protocol === "https:" &&
      url.port === "" &&
      allowedHost &&
      !url.username &&
      !url.password;
  } catch {
    return false;
  }
}

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  // Supabase's Edge gateway verifies the JWT signature. This second check
  // restricts this scheduled dispatcher to the service-role caller only.
  if (tokenRole(request.headers.get("Authorization")) !== "service_role") {
    return jsonResponse({ error: "Forbidden" }, 403);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const vapidPublicKey = Deno.env.get("VAPID_PUBLIC_KEY");
  const vapidPrivateKey = Deno.env.get("VAPID_PRIVATE_KEY");
  const vapidSubject = Deno.env.get("VAPID_SUBJECT");

  if (!supabaseUrl || !serviceRoleKey) {
    return jsonResponse({ error: "Reminder dispatcher secrets are not configured" }, 503);
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const now = new Date().toISOString();
  // Claim due rows atomically in Postgres. SKIP LOCKED prevents overlapping
  // cron invocations from sending the same reminder concurrently.
  const { data: dueReminders, error: readError } = await supabase
    .rpc("claim_due_reminders", { p_limit: 100 });

  if (readError) return jsonResponse({ error: "Could not read due reminders" }, 500);

  let pushConfigured = false;
  if (vapidPublicKey && vapidPrivateKey && vapidSubject) {
    try {
      webpush.setVapidDetails(vapidSubject, vapidPublicKey, vapidPrivateKey);
      pushConfigured = true;
    } catch {
      console.error("Web Push VAPID configuration is invalid.");
    }
  }

  let delivered = 0;
  let failed = 0;
  let cancelled = 0;
  let expiredSubscriptions = 0;

  for (const reminder of dueReminders ?? []) {
    // Membership, verification, department, level, class, course, academic
    // session and publication state may have changed since scheduling.
    const { data: authorized, error: authorizationError } = await supabase.rpc(
      "can_dispatch_reminder",
      { p_reminder_id: reminder.id },
    );

    if (authorizationError) {
      await supabase.from("reminders")
        .update({ status: "pending", dispatch_claimed_at: null })
        .eq("id", reminder.id).eq("status", "processing");
      failed += 1;
      console.error("Reminder authorization could not be verified.");
      continue;
    }

    if (authorized !== true) {
      const { error: cancelError } = await supabase.from("reminders")
        .update({ status: "cancelled", dispatch_claimed_at: null })
        .eq("id", reminder.id).eq("status", "processing");
      if (cancelError) failed += 1;
      else cancelled += 1;
      continue;
    }

    const { error: notificationError } = await supabase
      .from("notifications")
      .upsert({
        reminder_id: reminder.id,
        user_id: reminder.user_id,
        title: reminder.title,
        body: "Your scheduled Class Clock reminder is due.",
        category: "reminder",
        data: {
          url: "/",
          timetableEntryId: reminder.timetable_entry_id,
          classId: reminder.class_id,
        },
      }, { onConflict: "reminder_id", ignoreDuplicates: true });

    if (notificationError) {
      await supabase.from("reminders")
        .update({ status: "pending", dispatch_claimed_at: null })
        .eq("id", reminder.id).eq("status", "processing");
      failed += 1;
      continue;
    }

    if (reminder.channel === "push") {
      if (!pushConfigured) {
        // Keep the reminder retryable until the owner configures VAPID secrets.
        await supabase.from("reminders")
          .update({ status: "pending", dispatch_claimed_at: null })
          .eq("id", reminder.id).eq("status", "processing");
        failed += 1;
        continue;
      }

      const { data: subscriptions, error: subscriptionsError } = await supabase
        .from("user_push_subscriptions")
        .select("id,endpoint,p256dh,auth_secret")
        .eq("user_id", reminder.user_id);

      if (subscriptionsError || !subscriptions?.length) {
        await supabase.from("reminders")
          .update({ status: "failed", dispatch_claimed_at: null })
          .eq("id", reminder.id).eq("status", "processing");
        failed += 1;
        continue;
      }

      const payload = JSON.stringify({
        title: reminder.title,
        body: "Your class starts in 30 minutes. Open Class Clock to view your timetable.",
        url: "/",
        tag: `class-clock-reminder-${reminder.id}`,
      });

      let sentToDevice = false;
      let transientFailure = false;
      let validEndpointCount = 0;
      for (const subscription of subscriptions) {
        if (!isAllowedPushEndpoint(subscription.endpoint)) {
          await supabase.from("user_push_subscriptions").delete()
            .eq("id", subscription.id).eq("user_id", reminder.user_id);
          expiredSubscriptions += 1;
          continue;
        }
        validEndpointCount += 1;
        try {
          await webpush.sendNotification({
            endpoint: subscription.endpoint,
            keys: { p256dh: subscription.p256dh, auth: subscription.auth_secret },
          }, payload, { TTL: 60 * 60 });
          sentToDevice = true;
        } catch (error) {
          const statusCode = typeof error === "object" && error !== null && "statusCode" in error
            ? Number((error as { statusCode: unknown }).statusCode)
            : 0;
          if (statusCode === 400 || statusCode === 401 || statusCode === 403 || statusCode === 404 || statusCode === 410) {
            await supabase.from("user_push_subscriptions").delete()
              .eq("id", subscription.id).eq("user_id", reminder.user_id);
            validEndpointCount -= 1;
            expiredSubscriptions += 1;
          } else {
            transientFailure = true;
            console.error("Push delivery failed for a subscription.", statusCode || "unknown");
          }
        }
      }

      if (!sentToDevice) {
        const nextStatus = transientFailure && validEndpointCount > 0
          ? "pending"
          : "failed";
        await supabase.from("reminders")
          .update({ status: nextStatus, dispatch_claimed_at: null })
          .eq("id", reminder.id).eq("status", "processing");
        failed += 1;
        continue;
      }
    }

    const { error: updateError } = await supabase
      .from("reminders")
      .update({ status: "sent", dispatch_claimed_at: null })
      .eq("id", reminder.id)
      .eq("status", "processing");

    if (updateError) {
      failed += 1;
      continue;
    }
    delivered += 1;
  }

  return jsonResponse({
    processed: (dueReminders ?? []).length,
    delivered,
    failed,
    cancelled,
    expiredSubscriptions,
    checked_at: now,
  });
});
