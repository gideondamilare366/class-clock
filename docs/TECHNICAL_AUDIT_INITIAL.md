# Class Clock technical audit — initial findings

**Audit date:** 6 December 2026  
**Baseline:** `main` at `45d47dd677de83ecef7480fbbc9c8195368d191d`  
**Working branch:** `feat/class-clock-study-tools`  
**Mode:** Read-only repository and live Supabase inspection, followed by isolated feature implementation and documented fixes on the feature branch. No production data, Supabase project settings, secrets, schema migrations, or deployments were changed.

## Executive summary

The repository is a foundation, not yet a complete student product. The student app has a small local-only workspace for courses, weekly class entries and study tasks. The Admin/Super Admin app is a preview shell with placeholder sections and no live authentication or data mutations. Supabase schema and reminder infrastructure exist, but the frontends are not yet fully integrated with the shared project.

A full release of the requested feature set by 13 December is high risk unless delivery is staged and existing owners can validate the shared Supabase project, Android notification behaviour and production configuration promptly.

## Confirmed findings

| ID | Area | Finding | Severity | Action |
|---|---|---|---|---|
| AUD-01 | Student workspace | Courses, timetable and tasks persist in browser localStorage only. They do not sync across devices or accounts. | High product limitation | Replace local-only persistence with authenticated Supabase access after schema/RLS verification. Keep an explicit local/offline cache strategy. |
| AUD-02 | Student UI | The original baseline had Overview, Timetable, My courses and Study planner. This branch now adds Exams, Focus Timer and Habits; opportunities, assignments, notes, flashcards, expenses, timetable import, widgets and preference controls remain outstanding. | High product gap | Continue in separately tested feature slices. |
| AUD-03 | Student notifications | The current UI has no class alarm settings or reliable device notification scheduling. | High product gap | Design occurrence-based reminders, cancellation/rescheduling and Android delivery; do not claim PWA alarms are guaranteed while the app is closed. |
| AUD-04 | Reminder backend | The Edge Function processes due `in_app` reminders and writes database notifications. It does not send Web Push or native Android notifications. Cron scheduling and push delivery configuration remain separate release requirements. | High | Complete scheduling, delivery, retries, idempotency and device tests before describing alarms as delivered. |
| AUD-05 | Admin/Super Admin | The separate admin app displays preview-only metrics and placeholder workspace pages. README states it does not authenticate or perform live mutations. | High | Add real data workflows only after shared auth and server/RLS permissions are validated. |
| AUD-06 | Schema coverage | Existing Supabase tables cover institutions, memberships, courses/classes, timetable, keynotes, reminders, notifications, subscriptions and audit logs. They do not yet provide complete domain models for attendance, exams, assignments, study sessions, habits, expenses or opportunities. | High | Design migrations and RLS for each approved domain before frontend integration. |
| AUD-07 | Documentation | The initial audit contained infrastructure guidance that no longer matched the approved Supabase architecture. | Medium | Reconcile stale documentation and keep active guidance aligned with Supabase. |
| AUD-08 | CI coverage | Student CI path filters now include `supabase/**`; however, there is still no dedicated automated database migration/RLS integration test suite. At the time of this historical audit, a separate CI workflow tested a retired service tree. That service tree and workflow are removed by the Supabase-only cleanup. | High | Add database migration/RLS checks for the Supabase schema before live schema changes. |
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

The initial npm audit found three vulnerabilities in the student test toolchain: `@vitest/mocker` (moderate) and `tinypool` (critical, two advisories), pulled in through the older Vitest 3.2.x dependency. The branch upgraded Vitest to 5.1.2. The Student App CI now runs `npm audit --audit-level=high` and passed after the upgrade.

Both the student app and Admin Panel now have committed npm lockfiles. Their CI workflows use `npm ci` rather than unconstrained `npm install`. A separate dependency-lock workflow regenerates lockfiles when their package manifests change, with lifecycle scripts disabled during lock generation. Both applications also have high-severity npm audit gates.

The Admin Panel build initially failed because its isolated package manifest did not declare `@tailwindcss/postcss` and had no local PostCSS configuration. This was corrected by adding the dependency and an Admin-specific PostCSS config. The subsequent Admin lint, typecheck, production build and dependency audit passed.

## Current implementation and CI status (6 December 2026)

- Student features added on `feat/class-clock-study-tools`: Exams, Focus Timer and Habits.
- Student workspace storage moved to v3 while preserving v1/v2 courses, timetable, tasks and attendance data.
- Admin navigation now includes an Opportunities moderation preview. It is intentionally not connected to live data.
- A review found and fixed an additional habit-tracker issue: the daily completion date now follows the shared clock snapshot across midnight.
- Latest Student App CI passed ESLint, TypeScript, 45 unit tests, production build and high-severity dependency audit.
- Latest Admin Panel CI passed ESLint, TypeScript, production build and high-severity dependency audit.
- The feature is still not merged. Exams and habits remain local to the browser; Admin opportunity moderation is preview-only; no production migrations or deployments were made.

## Security and architecture gates

1. Treat the Supabase schema and migrations as the sole active backend. Connect the Student and Admin applications only through the approved Supabase clients and server-side authorization boundaries.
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

## Verified bug fixes on this branch

**AUD-09:** toast notifications could be dismissed by an older timer after a newer notification had appeared. The student workspace now clears the previous timer before scheduling the next one and clears the active timer when the component unmounts.

**Study tools:** exam countdowns now mark an exam earlier today as completed; the focus timer remains mounted during navigation and uses an absolute end timestamp; the habit tracker rolls over to the next local date at midnight.

## Not yet verified

- Live Supabase project settings, deployed migrations and live RLS policies.
- Actual Cron schedule and Edge Function deployment/configuration.
- Web Push VAPID configuration and delivery.
- Android battery-optimization behaviour, permission prompts, notification channels and native alarm reliability.
- Real Admin/Super Admin authentication and role provisioning.
- Full end-to-end flows against a staging environment.

This is an initial code and configuration audit, not a production security certification or a claim that all features have been tested.
