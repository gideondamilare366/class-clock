# Class Clock — Supabase Architecture

## Decision and scope

Supabase is the shared backend platform for all three independently owned frontends:
1. Student application at the repository root.
2. Admin Dashboard at `admin-panel/`.
3. Super Admin Panel in the same standalone admin application, under its separate route area.

All three connect directly to the same Supabase project using the Supabase JavaScript client. Supabase is the only active and approved backend for Class Clock.

The Student and Admin applications use the shared Supabase project directly; no separately deployed application API is part of the active architecture.

Supabase project reference: `mcpaofxjxtardiqiajvr` (eu-west-2). The project belongs to Gideon's Class Clock organization. Never switch to a different personal Supabase project.

## Supabase services

- Auth: user authentication and session management.
- PostgreSQL: canonical relational data with tenant-aware foreign keys and RLS.
- Realtime: published timetable changes, timetable entries, keynotes and per-user notifications.
- Storage: private buckets for timetable uploads, keynote attachments and profile avatars.
- Edge Functions: trusted workflows such as scheduled reminder delivery, push notification dispatch and audited privileged operations. These are not yet deployed.

## Data model

The initial schema includes:
- `institutions`, `departments`, `academic_sessions`
- `profiles`, `platform_roles`, `institution_memberships`
- `courses`, `classes`, `enrollments`
- `timetables`, `timetable_entries`
- `keynotes`, `reminders`, `notifications`, `user_push_subscriptions`
- `audit_logs`, `system_settings`

Matric numbers are unique within an institution, not globally. Institution ownership is reinforced by composite foreign keys. No institution or real student data is seeded.

## Role and authorization model

- Student: own profile, enrollments, reminders, notifications and published academic content for their active institution.
- Course Representative: not yet granted broad admin access by default. Course-scoped capabilities require explicit assignment design and policies before use.
- Admin: manages academic operations within their institution. Cannot grant Super Admin.
- Super Admin: platform-wide governance, institution provisioning and privileged administrator management.

Roles are stored in protected database tables, never trusted from browser metadata or local storage. RLS is enabled and forced on all application tables. Privileged audit writes and super-admin provisioning are intentionally not exposed as ordinary client writes.

## Storage

All buckets are private:
- `timetable-files` (10 MiB max)
- `keynote-attachments` (20 MiB max)
- `avatars` (5 MiB max)

Timetable and keynote paths begin with the institution UUID. Avatar paths begin with the authenticated user's UUID. Storage object policies enforce these boundaries.

## Frontend integration

Both Next.js applications use `@supabase/ssr` and `@supabase/supabase-js`, pinned to exact versions. Each application has:
- `src/lib/supabase/client.ts` for Client Components.
- `src/lib/supabase/server.ts` for Server Components, Server Actions and Route Handlers.
- A local `.env.example` containing only the project URL and publishable key placeholders.

Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` in each deployment. A publishable key is expected to be public; RLS is the security boundary. Never expose a secret key or legacy service-role key in browser code or any `NEXT_PUBLIC_*` variable.

## Current implementation status

- [x] Supabase project reachable and healthy.
- [x] Initial multi-institution database schema applied.
- [x] RLS enabled and forced on all 17 application tables.
- [x] Role and tenant-scoped database policies created.
- [x] Private Storage buckets and policies created.
- [x] Realtime publication includes timetables, timetable entries, keynotes and notifications.
- [x] Supabase browser/server client utilities added to both Next.js applications.
- [x] Exact dependency versions pinned in both package manifests.
- [x] Generated database types committed to both frontends from the live Supabase schema.
- [x] Next.js Proxy refreshes Supabase auth cookies in both applications.
- [x] In-app reminder dispatcher Edge Function deployed with JWT verification and service-role-only execution check.
- [ ] Authentication screens and full session-refresh Proxy integration.
- [ ] First Super Admin provisioned through a controlled, audited process.
- [ ] Institution and initial FUADSI/Computer Science records provisioned.
- [ ] Schedule the deployed in-app reminder dispatcher with Supabase Cron after its service-role invocation secret is configured.
- [ ] Implement Web Push delivery using VAPID secrets and verified device subscriptions.
- [ ] Frontend feature queries and mutations connected and tested.
- [ ] Automated RLS integration tests across student, admin, super-admin and cross-institution cases.
- [ ] Auth provider, email/phone verification, recovery and redirect settings reviewed in the Supabase dashboard.

## Migrations and workflow

SQL migrations are stored under `supabase/migrations/`. Apply them to the correct Supabase project in order. The database was updated through Supabase migration execution and the same SQL is committed here for reproducibility. Future schema changes must be additive, reviewed, and tested before production data is introduced.

## Security caveats before production

A synthetic authenticated-user smoke test returned zero rows across institution, membership, class, timetable, keynote, reminder and notification data when no membership existed. The security advisor currently reports no findings. Performance advisor reports unused-index INFO findings because the new tables have not yet seen application query traffic; foreign-key index and overlapping-policy warnings were addressed. The current schema is a foundation, not a production launch certificate. Super Admin bootstrap, account recovery, Course Representative delegation, audited privileged mutations, scheduled reminders and end-to-end authorization tests remain to be completed. Do not import real student records or open public registration until these are resolved.
