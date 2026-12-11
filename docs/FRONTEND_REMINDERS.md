# Class Clock class reminders

## Current behavior

- Students opt in from the Student overview.
- The browser permission prompt appears only after the student enables reminders.
- The app schedules the next 14 days of reminders from the authenticated student's published timetable.
- Timetable rows are revalidated server-side against the student's active, matric-verified institution membership, department, and academic level. The browser never chooses the user ID or class scope.
- Reminder time is calculated as 30 minutes before class start in the device's IANA timezone.
- Once the VAPID keys, Edge Function, and Cron scheduler are configured, the service worker displays incoming Web Push notifications even when the page is not open, on supported browsers and devices.
- Notification clicks open Class Clock.
- Disabling reminders removes the current device's push subscription. Other registered devices remain independent.

## Delivery requirements

A service worker alone cannot wake a closed page to calculate a timetable reminder. Closed-app delivery requires all of the following:

1. HTTPS and a supported browser with Push API and Notifications support.
2. A VAPID key pair. Generate it locally with `npx web-push generate-vapid-keys`.
3. Set `NEXT_PUBLIC_VAPID_PUBLIC_KEY` in the Vercel project environment for the Student app, then redeploy.
4. Set `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, and `VAPID_SUBJECT` as Supabase Edge Function secrets with `supabase secrets set --project-ref mcpaofxjxtardiqiajvr VAPID_PUBLIC_KEY=... VAPID_PRIVATE_KEY=... VAPID_SUBJECT=mailto:...`. Never put the private key in Git, a browser bundle, or a client-readable database column.
5. Deploy the `dispatch-reminders` Edge Function to Gideon's existing project:
   `supabase functions deploy dispatch-reminders --project-ref mcpaofxjxtardiqiajvr`.
6. Configure Supabase Cron to invoke the function every minute using the service-role JWT from Vault. The SQL template is in `supabase/operations/schedule_class_clock_reminders.sql`.

The VAPID public key must match between Vercel and Supabase. Changing either side requires re-registering device subscriptions. Without these deployment settings, the UI deliberately falls back to while-open reminders and does not claim that closed-app delivery is active. The service-role key must remain in Supabase Vault and Edge Function secrets; it must never be exposed to the browser.

## Scheduler setup

Before running the SQL template, a project owner must store the service-role key in Supabase Vault under the exact name `class_clock_service_role_key` (for example, `select vault.create_secret('<SERVICE_ROLE_JWT>', 'class_clock_service_role_key');` in the SQL Editor), enable `pg_cron` and `pg_net`, and review the SQL. Replace the placeholder locally; never commit or share the JWT. The scheduled job invokes only the existing `dispatch-reminders` function. Do not run it against another Supabase project.

## Security boundaries

- Subscription registration uses the authenticated Supabase user ID; clients cannot choose another user's ID.
- The API accepts only HTTPS push endpoints from known browser push-provider domains and validates the subscription key shape.
- The subscription table's owner-only write policies remain in force. The client cannot read stored subscription secrets.
- The Edge Function requires a verified JWT and additionally checks for the service-role role.
- The service-role key and VAPID private key are read only from Edge Function secrets.
- The server rechecks institution, department, academic level, current academic session, and published timetable status before scheduling.
- Duplicate reminder rows are prevented by a unique index on user, timetable entry, and reminder time. The dispatcher atomically claims due reminders with PostgreSQL row locks (`SKIP LOCKED`) so overlapping scheduler runs cannot claim the same row. A crashed worker's `processing` claim expires after ten minutes and becomes retryable. A timetable sync cancels obsolete pending reminders and reactivates still-valid reminders without resending already-sent alerts.
- Expired push endpoints (HTTP 404/410) are removed for that same user.
- Push delivery is best-effort. Notifications request persistent display and vibration where supported, but sound follows the device's notification settings. Android battery optimization, browser settings, revoked permission, offline devices, and vendor push-service outages can delay or prevent delivery. A PWA cannot guarantee an alarm-style full-screen ring or override Do Not Disturb; that requires a native Android app with OS-level alarm permissions.

## Verification

Vitest covers reminder timezone conversion and VAPID public-key decoding. CI must also pass lint, TypeScript, all unit tests, production build, migration/pgTAP checks, dependency audit, and secret scanning before merge.
