# Class Clock — Supabase Architecture

> **Current live status snapshot — 10 December 2026 (read-only verification).** This snapshot supersedes contradictory historical status statements later in this document. Gideon's Supabase project `mcpaofxjxtardiqiajvr` is ACTIVE_HEALTHY and records 15 migrations through `atomic_reminder_dispatch_claims`. All 19 public tables have RLS and FORCE RLS enabled. The three configured Storage buckets are private with their expected MIME and size limits. The `dispatch-reminders` Edge Function is deployed and ACTIVE (version 2).
>
> **Production activation is NOT complete.** Live counts are zero institutions, zero Auth users and zero institution memberships. The owner-only `supabase_admin` default-ACL hardening operation remains outstanding; read-only inspection still finds broad default grants from `supabase_admin` to `anon` and `authenticated` in the public schema. `pg_cron` and `pg_net` are not installed, `cron.job` is absent, and `vault.secrets` is empty, so the scheduled reminder dispatcher is not enabled. Auth provider/email/redirect configuration and Edge Function VAPID secrets require owner-side verification. FUADSI/Computer Science provisioning, initial privileged account provisioning and an institution-approved matric verification source remain outstanding. No production writes were made during this inspection.


## Decision and scope

Supabase is the shared backend platform for all three independently owned frontends:
1. Student application at the repository root.
2. Admin Dashboard at `admin-panel/`.
3. Super Admin Panel in the same standalone admin application, under its separate route area.

All three connect directly to the same Supabase project using the Supabase JavaScript client. There is no separate custom API service in the active architecture. The old Cloudflare Workers/Hono/Hyperdrive/Neon implementation is legacy work and is not the backend to extend.

Supabase project reference: `mcpaofxjxtardiqiajvr` (eu-west-2). The project belongs to Gideon's Class Clock organization. Never switch to a different personal Supabase project.

## Supabase services

- Auth: user authentication and session management.
- PostgreSQL: canonical relational data with tenant-aware foreign keys and RLS.
- Realtime: published timetable changes, timetable entries, keynotes and per-user notifications.
- Storage: private buckets for timetable uploads, keynote attachments and profile avatars.
- Edge Functions: trusted workflows such as scheduled reminder delivery and push notification dispatch. The `dispatch-reminders` function is deployed and active; its Cron schedule and required secrets are not yet configured.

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
- [x] RLS enabled and forced on all 19 public application tables.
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


## Department- and level-scoped timetable provisioning

The feature branch adds a cohort-aware timetable flow using the existing `institution_memberships`, `classes`, `timetables` and `timetable_entries` tables. Students select their department during onboarding; an AAL2 institution Admin verifies the matric number and assigns the academic level in one audited database transaction. Students cannot set or change their own level.

Admin timetable drafts are created transactionally through an invoker-rights RPC. Drafts remain hidden from students until an authorized Admin publishes them. PostgreSQL RLS filters class, course, timetable and entry reads by verified institution membership, department, academic level and current academic session. The frontend does not rely on client-side filtering for cohort isolation.

See `docs/DEPARTMENT_LEVEL_TIMETABLE_DESIGN.md` for the workflow, acceptance criteria and implementation limits. The migration and tests are on `feat/department-level-timetable-provisioning`; they have not been applied to the production Supabase project and have not yet been executed against an isolated database. The Admin builder currently accepts structured course entries and does not parse PDFs. No Computer Science course or timetable data has been seeded.


## Department-level timetable provisioning

The Admin application publishes timetable drafts scoped to one institution, department and academic session. Each entry is assigned to an academic level. The Student application reads only the published timetable for the authenticated student's verified department and assigned level.

- Department selection is a student action; academic-level assignment is an Admin verification action.
- Admin draft creation and publication require an authenticated AAL2 Admin/Super Admin session.
- PostgreSQL validates course ownership, class-level scope, time overlaps and venue conflicts.
- Students cannot write timetable records or change their own academic level.
- The timetable UI uses private, no-store API responses and never trusts client-supplied role or institution scope.

The migration is `20261207130000_department_level_timetable_provisioning.sql`. It depends on the six preceding Supabase security/identity migrations. Its pgTAP suite covers Admin draft creation, publication, audit logging, department and level isolation, venue conflicts, unverified students, and the Admin class-insert RLS boundary. Production application is not complete until the migration sequence and initial institution records are provisioned.
