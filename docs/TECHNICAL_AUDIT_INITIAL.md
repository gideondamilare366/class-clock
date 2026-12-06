# Class Clock technical audit — initial findings

**Audit date:** 6 December 2026  
**Baseline:** `main` at `45d47dd677de83ecef7480fbbc9c8195368d191d`  
**Working branch:** `feat/class-track-student-experience`  
**Mode:** Read-only inspection followed by one narrowly scoped, documented bug fix. No production data, Supabase project settings, secrets, or deployments were changed.

## Executive summary

The repository is a foundation, not yet a complete student product. The student app has a small local-only workspace for courses, weekly class entries and study tasks. The Admin/Super Admin app is a preview shell with placeholder sections and no live authentication or data mutations. Supabase schema and reminder infrastructure exist, but the frontends are not yet fully integrated with the shared project.

A full release of the requested feature set by 13 December is high risk unless delivery is staged and existing owners can validate the shared Supabase project, Android notification behaviour and production configuration promptly.

## Confirmed findings

| ID | Area | Finding | Severity | Action |
|---|---|---|---|---|
| AUD-01 | Student workspace | Courses, timetable and tasks persist in browser localStorage only. They do not sync across devices or accounts. | High product limitation | Replace local-only persistence with authenticated Supabase access after schema/RLS verification. Keep an explicit local/offline cache strategy. |
| AUD-02 | Student UI | Only Overview, Timetable, My courses and Study planner are implemented. Attendance, exams, assignments, opportunities, expenses, focus timer, habits, import, widgets and preference controls are absent. | High product gap | Build in separately tested feature slices. |
| AUD-03 | Student notifications | The current UI has no class alarm settings or reliable device notification scheduling. | High product gap | Design occurrence-based reminders, cancellation/rescheduling and Android delivery; do not claim PWA alarms are guaranteed while the app is closed. |
| AUD-04 | Reminder backend | The Edge Function processes due `in_app` reminders and writes database notifications. It does not send Web Push or native Android notifications. Cron scheduling and push delivery configuration remain separate release requirements. | High | Complete scheduling, delivery, retries, idempotency and device tests before describing alarms as delivered. |
| AUD-05 | Admin/Super Admin | The separate admin app displays preview-only metrics and placeholder workspace pages. README states it does not authenticate or perform live mutations. | High | Add real data workflows only after shared auth and server/RLS permissions are validated. |
| AUD-06 | Schema coverage | Existing Supabase tables cover institutions, memberships, courses/classes, timetable, keynotes, reminders, notifications, subscriptions and audit logs. They do not yet provide complete domain models for attendance, exams, assignments, study sessions, habits, expenses or opportunities. | High | Design migrations and RLS for each approved domain before frontend integration. |
| AUD-07 | Documentation | Some older architecture/security documents still describe Cloudflare Workers, Hono and Neon, while current architecture selects Supabase. | Medium | Reconcile stale documentation; do not revive the legacy backend. |
| AUD-08 | CI coverage | Student CI pull-request path filters omit `supabase/**`, so a PR changing only Supabase migrations/functions may not run the student quality workflow. The separate backend workflow tests the legacy `backend/**` tree, not Supabase migrations. | High | Include Supabase paths in student PR CI and add database migration/RLS checks for the Supabase schema. |
| AUD-09 | Student toast feedback | Repeated actions started independent 3.5-second toast timers. An earlier timer could clear a newer message prematurely. | Medium | Fixed on this branch by cancelling the previous timer and cleaning it up on unmount. |
| AUD-10 | Product truthfulness | Current UI labels local browser storage as saved on this device, which is accurate; avoid changing this to imply account/cloud sync until that is implemented and verified. | Medium | Preserve clear persistence status during the migration. |

## Live Supabase verification (6 December 2026)

The connected Supabase project was inspected read-only. The live project is `ACTIVE_HEALTHY` and reports PostgreSQL 17.12.

- All six repository migrations are recorded in the live migration history.
- All expected current public tables were present and reported RLS enabled.
- The live project currently has **0 Auth users, 0 institutions, 0 institution memberships, 0 active Super Admin roles, 0 reminders and 0 notifications**. No production student/admin dataset is present.
- The deployed `dispatch-reminders` Edge Function is ACTIVE, version 1, with gateway JWT verification enabled.
- The function only handles the `in_app` channel and creates database notifications. It does not currently send Web Push or native Android alarms.
- `pg_cron` and `pg_net` are not installed; the `cron` schema does not exist. A PostgreSQL cron job therefore cannot currently invoke the reminder function.
- Supabase security, performance and health advisor checks completed and returned no warning-or-higher findings. The all-severity response contained unused-index informational findings only; with an empty database, this is expected and not evidence of a production workload issue.

**Operational blocker:** before a real student or Admin can use the application, the project needs institution bootstrap, a first Super Admin provisioning path, approved Auth configuration, and test identities. The first Super Admin cannot be self-assigned through the normal client-side application.

**Reminder blocker:** scheduling requires enabling the supported scheduler/networking extensions and securely provisioning the Edge Function invocation credential (prefer Supabase Vault or another approved secret store). Do not put the service-role key in browser code or commit it to GitHub. Physical Android notification behaviour still needs device testing.

## Dependency and reproducibility findings

The latest Student App CI dependency-install log reported **3 npm vulnerabilities: 2 critical and 1 moderate**. The install output did not include the advisory/package details, so the affected packages have not yet been identified. Do not run `npm audit fix --force` blindly; first retrieve the full audit JSON, trace direct versus transitive dependencies, then apply targeted compatible upgrades and rerun the complete suite.

The repository tree currently contains no npm lockfiles for either the student app or Admin Panel. CI therefore uses `npm install` and can resolve different transitive versions on later runs. Generate and commit lockfiles for both applications, then switch CI to `npm ci` for deterministic builds. CI also warns that ESLint 9.39.5 is deprecated; upgrade the lint toolchain after resolving the security advisories.

## Security and architecture gates

1. Treat the Supabase schema and migrations as the active backend. The old Cloudflare/Neon backend is legacy and must not be connected to either frontend.
2. Keep Supabase service-role credentials server-side only. Browser clients use the publishable/anon key with RLS.
3. Authenticate each Admin/Super Admin request and enforce role plus institution scope in trusted server/database policy. Navigation visibility is not authorization.
4. Verify Course Representative assignment boundaries. They must not gain institution-wide Admin permissions.
5. Add explicit RLS tests for every new table and every sensitive mutation.
6. Protect opportunity submissions and publishing against spam, unsafe links, duplicate records and unauthorized edits.
7. Validate push subscription ownership and never expose subscription secrets.
8. Treat imported timetable files as untrusted input. Limit file types and size, scan/parse safely, and require student review before saving extracted classes.
9. Use synthetic records in development and testing.
10. Keep the student, Admin and Super Admin applications as distinct access surfaces while sharing approved backend contracts.

## CI and verification observations

- The latest observed `main` commit was `45d47dd`.
- The latest observed Admin Panel quality workflow on that commit completed successfully.
- Earlier PR workflows for the Supabase foundation reported success, but that does not prove the new feature branch or every requested flow passes.
- The Admin Panel package has lint, typecheck and build scripts, but no dedicated test script was present in its package manifest.
- The student package has lint, typecheck, Vitest and build scripts.
- No local test execution or physical Android notification test has been performed in this audit.

## Verified bug fix on this branch

**AUD-09:** toast notifications could be dismissed by an older timer after a newer notification had appeared. The student workspace now clears the previous timer before scheduling the next one and clears the active timer when the component unmounts.

## Not yet verified

- Live Supabase project settings, deployed migrations and live RLS policies.
- Actual Cron schedule and Edge Function deployment/configuration.
- Web Push VAPID configuration and delivery.
- Android battery-optimization behaviour, permission prompts, notification channels and native alarm reliability.
- Real Admin/Super Admin authentication and role provisioning.
- Full end-to-end flows against a staging environment.

This is an initial code and configuration audit, not a production security certification or a claim that all features have been tested.
