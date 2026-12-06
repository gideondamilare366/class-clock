# Role-Based Access Control — Security Audit

**Repository:** gideondamilare366/class-clock  
**Audit date:** 6 December 2026  
**Scope:** Student, Course Representative, Institution Admin and Super Admin access  
**Environment:** GitHub source review plus read-only inspection of the connected Supabase project. No production database writes or migrations were performed.

## Executive summary

The repository has useful Supabase foundations, but application-wide role-based access is not yet complete. The student and admin Next.js applications had session-refresh proxies but no server-side role guards on their main application routes.

The roster-first matric-number authentication implementation now exists on the feature branch, including one-time claim codes, server-side matric resolution, opaque Auth aliases, generic login failures, rate limits, Admin AAL2 and Admin-assisted recovery. Activation remains blocked until FUADSI supplies verified roster data, confirms matric normalization, approves origins and the owner approves the required production secret.

## Findings

### 1. Route protection was incomplete — implementation started

Before this branch:
- `src/app/page.tsx` rendered `StudentWorkspace` without an authentication or membership guard.
- The Admin home route redirected to `/admin`, but did not verify an Admin/Super Admin role.
- Both Supabase proxies called `getClaims()` to refresh/validate claims, but did not make route authorization decisions.

Changes now on `feat/class-clock-rbac`:
- Added a Student server-side guard that verifies claims and requires an active `student` or `course_rep` institution membership.
- Added an Admin server-side guard that requires an active institution Admin membership or active Super Admin platform role.
- Added a separate Super Admin guard that requires an active `super_admin` platform role.
- Applied guards in the Student home route and Admin/Super Admin route layouts.
- Added explicit sign-in-pending and access-denied pages. They do not collect passwords or pretend authentication is available before identity provisioning.
- Protected routes are marked dynamic so Supabase cookie-dependent checks are not attempted during static prerender.

All guards fail closed: invalid claims, query errors or missing active roles result in denial/redirect rather than access.

**Important limitation:** these are route-level guards, not a replacement for RLS. Every future Server Action, Route Handler and data mutation must independently enforce authorization. The database remains the final data boundary.

### 2. Course Representative scope — implementation added; verification pending

The RBAC branch now adds:
- `course_rep_assignments`, linked to both the class and institution through a composite foreign key and to the representative's institution membership.
- Active/revoked assignment state, unique active assignments, and immutable assignment identity/provenance.
- RLS that lets representatives read only their own active assignments while institution Admins manage assignments within their institution.
- Scoped course, class, published timetable, timetable-entry and class-keynote read policies. Student reads are based on active class enrolments; representative reads are based on active class assignments.
- SECURITY DEFINER lookup helpers in the private schema with a fixed empty search path and explicit authenticated-only execute grants. The timetable helper avoids recursive policy evaluation.

The pgTAP suite now includes allowed and denied cross-course/cross-institution cases, suspended representative access, successful revocation of active and suspended representatives, loss of class access after revocation, and denial of assignment-history deletion. The migration uses timestamped revocation, immutable assignment identity and restrictive foreign keys so deleting a class or membership cannot silently erase assignment history. The updated RBAC test file declares 32 assertions and the authentication test file declares 49 assertions. The expanded suite's current-head pgTAP run remains pending after earlier test quoting/fixture-count failures were corrected.

### 3. Membership mutation governance — guard added; broader review remains

- `platform_roles` remains without authenticated client write policies. Super Admin provisioning stays outside the browser and requires a controlled operator process.
- A database trigger now prevents ordinary administrators from changing or deleting their own membership and prevents membership identity/institution fields from being reassigned.
- Existing membership RLS continues to limit ordinary Admin grants to Student and Course Representative roles within the actor's institution.
- pgTAP tests cover Admin-role grant denial, self-membership modification denial and attempted user-ID takeover.

The controlled Super Admin bootstrap/recovery procedure and a full review of all privileged server workflows remain release gates.

### 4. Student workspace persistence — cloud-backed personal snapshot added

The branch now adds:
- A private `student_workspace_data` table keyed by the authenticated user's UUID.
- RLS and explicit grants restricting SELECT/INSERT/UPDATE/DELETE to the row owner with an active Student or Course Representative membership.
- A server Route Handler that verifies the Supabase session with `auth.getUser()`, validates payload shape/size, checks same-origin writes, and never accepts a client-supplied owner ID.
- A frontend cloud load/save queue with visible connecting, syncing, synced and failure states.
- A one-time import path for validated existing local browser data when no cloud row exists. Ongoing workspace writes no longer use localStorage.

This is private personal workspace persistence, not yet normalized institutional attendance/exam/assignment records. The later feature work must replace the relevant prototype structures with institution/course-linked tables and their own RLS. The current cloud snapshot does not make those feature schemas complete.

### 5. Live Supabase read-only check

The connected project was confirmed `ACTIVE_HEALTHY` on Postgres 17.12. A read-only table inspection found 17 public tables, all with RLS enabled; all 17 reported zero rows. The Security Issues check completed with no reported findings at the time of inspection.

This is not proof that the policies are correct. An empty database cannot demonstrate real cross-user isolation, and an advisor scan cannot replace adversarial RLS tests. No production data was inserted or changed.

### 6. CI verification

The latest completed PR checks on code head `1fa1d6810508177ceb0a295ce3328ae1b02b26e7` passed before the test suite was expanded:
- Student CI: ESLint, TypeScript, unit tests, production build, dependency audit, isolated Supabase migrations and pgTAP suite. [Run 47661388810](https://github.com/gideondamilare366/class-clock/actions/runs/47661388810)
- Supabase database job: the then-current 18 RLS assertions passed in the isolated CI database. Three additional denial assertions have since been added; the expanded 21-test suite is awaiting a fresh completed run.
- Admin panel CI: lint, typecheck, production build and dependency audit. [Run 47661388833](https://github.com/gideondamilare366/class-clock/actions/runs/47661388833)

These checks verify the branch migration and tested policy behavior in an isolated environment. They do not mean the new migration has been applied to the live project.

## Target role model

| Role | Intended authority |
|---|---|
| Student | Read published institution academic information; manage only their own attendance, exam reminders and assignment progress |
| Course Representative | Access only explicitly assigned courses/classes and only approved representative workflows |
| Institution Admin | Manage academic operations within their own institution; no access to private student-only data unless specifically authorized |
| Super Admin | Platform governance and institution administration; privileged actions must be audited |

A role label in the UI is never an authorization control. The database and trusted server must enforce every protected operation.

## Front-end work in this branch

- Existing StudentWorkspace UI and Admin/Super Admin dashboards were preserved.
- Student and Admin access-denied screens were added.
- Student and Admin sign-in holding pages were added to explain that account activation is pending verified institution identity data.
- No matric-number/password form was connected to a fake or unsafe lookup.
- No attendance, exam or assignment interface was redesigned or newly built in this RBAC slice.

The existing Student workspace includes basic attendance, exam/test and task screens, but they currently use local browser storage and are not yet secure, cloud-backed multi-user features. Focus timer and habit tracker remain deferred, not expanded or deleted.

## Delivery sequence

1. Finish RBAC: server-side route guards, role resolver, course-representative assignments, membership governance and local Supabase RLS tests.
2. Attendance: calendar/history, status model, student-owned records, calculator and verified-vs-student-entered distinction.
3. Exams and tests: course-linked schedule, student-owned records, calendar/countdown and reminders.
4. Assignments and deadlines: course-linked records, due dates, status and student-specific progress.

The matric-number sign-in mapping and first real-user provisioning remain deferred until verified institution identity data is supplied. Synthetic Auth UUIDs may be used only in isolated automated tests.

## Release gates

- No production database migration is applied during development.
- SQL migrations and RLS policies must be tested against an isolated local database in CI.
- Course Representative assignment and scoped RLS must be implemented and tested.
- Student/Admin/Super Admin route checks must fail closed.
- Every future Server Action and Route Handler must enforce authorization independently.
- Type checks, lint, unit/integration tests, production builds and dependency audits must pass.
- Security tests must include forbidden-access cases, not only successful flows.
- No merge to `main` until all release gates, review and the feature report pass.


## Re-inspection update — 6 December 2026

The repository-wide inspection report is now recorded in [REPOSITORY_INSPECTION_AND_BUILD_PLAN.md](./REPOSITORY_INSPECTION_AND_BUILD_PLAN.md).

Additional evidence gathered:
- The active Supabase project remains healthy on PostgreSQL 17.12.
- A direct read-only inspection of PostgreSQL catalogs confirms all 17 public tables have both RLS enabled and FORCE RLS enabled.
- The live `pg_policies` output confirms that `courses_read_member` and `classes_read_member` authorize all active institution members. Published timetable/keynote policies also use institution membership. There is no Course Representative assignment relation or course-specific representative policy in the active schema. This confirms the representative overbreadth is a real authorization gap, not merely a missing UI feature.
- The live Supabase Security Issues check completed with no reported findings. That result does not validate whether the policies match Class Clock's intended course-level permissions.
- The existing `backend/tests/rls.integration.sql` and `backend-ci.yml` target the inactive Cloudflare/Neon schema and role names. They do not test the active Supabase schema. No `supabase/tests/` policy test suite was found in the inspected repository tree.
- The active architecture is Supabase. The old Cloudflare/Neon implementation is explicitly labelled legacy in `backend/README.md` and superseded by the current architecture decisions. Do not extend it.

### Updated release gates

RBAC remains blocked until all of the following are completed:
1. Define and implement the exact Course Representative assignment scope.
2. Split broad institution-member read policies where the representative must be limited to assigned courses/classes.
3. Restrict and test membership mutation fields, including attempts to alter `user_id`, self-promote, grant Admin/Super Admin, or edit another institution.
4. Add a Supabase-native RLS test suite against an isolated local database and wire it into CI. The legacy Neon tests do not satisfy this gate.
5. Verify every sensitive Server Action, Route Handler, Edge Function and server query independently enforces authorization.
6. Document and test the controlled Super Admin bootstrap and revocation process.
7. Re-run all application and database checks, then update this audit with actual passing evidence before merging PR #14.

No production database writes or migrations were performed during this re-inspection.


## Latest branch implementation update — 6 December 2026

The following changes are committed on `feat/class-clock-rbac` and remain unmerged:
- Explicit class-level Course Representative assignments and scoped read policies.
- Membership identity/self-change trigger guard.
- Twenty-one pgTAP assertions are now defined for representative scope, student enrolment scope, workspace ownership, cross-institution membership changes and role-escalation denial. The 18-test predecessor passed; the expanded suite still requires a green run.
- Isolated Supabase database CI job using the Supabase CLI and Docker-backed GitHub runner.
- Private cloud workspace table, owner-only RLS, authenticated Route Handler, schema validation, and one-time localStorage import.
- Student UI sync states and retry action. Admin preview notice now accurately describes the route-level RBAC foundation and the remaining data-workflow limitations.

### Production migration-history reconciliation

The six repository migration filenames have now been aligned to the six versions recorded by the live project (`20261205204440` through `20261205204921`). Before renaming, the stored SQL statements were compared with the repository files: four matched exactly, and the other two matched after removing comment-only differences. The new RBAC/workspace migration uses a later version (`20261206150000`). This resolves the filename/version drift, but the new migration still must pass isolated CI and receive review before any production application. No production migration has been applied.

No production migration, data write, Vercel project action, or Vercel deployment has been performed.


## Course Representative assignment workflow review

The Admin Panel now includes an institution-scoped Course Representative assignment screen and same-origin Route Handler. Server code derives the acting user from verified Supabase claims; RLS remains the final authorization boundary. Active representative memberships and active classes are selectable only within institutions administered by the actor. Revocation is a one-way timestamped update. A database trigger records the verified actor and database timestamp, assignment identity is immutable, and authenticated clients have no DELETE privilege. Restrictive foreign keys prevent class or membership deletion from silently cascading away assignment history.

The pgTAP suite contains 26 assertions, including active assignment revocation, loss of class access after revocation, revocation after membership suspension, revocation actor attribution and deletion denial. Latest isolated database test run: `47664439270`, 26 tests passed. Admin lint, typecheck, production build, dependency audit and frontend secret scan passed in run `47664489086`. Student quality and frontend secret scan passed in run `47664439270`.

The migration remains unapplied to Gideon's live Supabase project. Explicit product-owner approval is still required before production application.


## 6. Authentication implementation update — 6 December 2026

The authentication design is no longer only deferred/planned. The feature branch now contains:
- Roster-first student claim and matric login Edge Functions.
- Single-use hashed claim codes with reservation, expiry, revocation and re-issue controls.
- Opaque random internal Auth aliases; no matric or roster identifier is embedded in the alias.
- Generic login failure shaping tested with Deno for unknown matric, wrong password, suspended account and Auth identity mismatch.
- IP and matric HMAC rate buckets with backoff. The required HMAC secret is not configured.
- Admin TOTP enrollment/verification, AAL2 route/API guards and database helper enforcement for Admin and Super Admin.
- Admin CSV roster preview/import, claim issuance/revocation, suspension/reactivation and temporary-password reset UI/API.
- Password-reset-required state that blocks Student data access through RLS until the Student completes a password change.

The expanded pgTAP files declare 81 assertions (32 RBAC + 49 roster/authentication). A previous isolated migration run applied the candidate SQL through the password-reset RLS migration, but the pgTAP stage failed on test quoting and a stale fixture count. Those test defects have been corrected. Current-head pgTAP and full application quality checks remain pending.

### Current security limitations

- Supabase Auth session refresh/expiry and MFA enrollment have not yet been exercised end-to-end in the isolated Auth service.
- Suspension immediately removes Student data access through RLS, but it does not cryptographically revoke an already-issued JWT. The existing token may remain valid until expiry; refresh/expiry integration tests are still required.
- The managed ingress trust boundary for `cf-connecting-ip` has not been verified with a forged-header probe.
- `APP_ALLOWED_ORIGINS` is not configured, and `AUTH_RATE_LIMIT_HMAC_SECRET` has not been created.
- No real FUADSI roster rows, student accounts, claim codes or reset credentials have been created or delivered.
- Storage object policy tests and the complete per-table read/write adversarial matrix remain open.

