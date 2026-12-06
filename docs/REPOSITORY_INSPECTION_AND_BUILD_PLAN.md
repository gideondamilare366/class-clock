# Class Clock — Repository Inspection & Build Plan

**Inspection date:** 6 December 2026  
**Repository:** `gideondamilare366/class-clock`  
**Active backend:** Gideon's Supabase project `mcpaofxjxtardiqiajvr` (eu-west-2, PostgreSQL 17.12)  
**Working RBAC branch:** `feat/class-clock-rbac`  
**Current RBAC review:** Draft PR [#14](https://github.com/gideondamilare366/class-clock/pull/14), not merged

## 1. Purpose

This document is the source of truth for the repository inspection, security blockers, and ordered delivery plan. It is based on the current GitHub tree and source files, the open RBAC pull request, Supabase's live schema and policies inspected read-only, and current Supabase/OWASP security guidance.

It is not a claim that RBAC is complete or production-ready. The goal is to prevent new feature work from being layered on top of incomplete authorization.

## 2. Architecture confirmed

The active architecture is **Supabase**, shared by:
- Student application at the repository root.
- Standalone Admin/Super Admin application under `admin-panel/`.

The applications use Supabase Auth, PostgreSQL with RLS, Realtime, private Storage, and Edge Functions. The authoritative references are:
- `docs/ARCHITECTURE.md`
- `docs/SUPABASE_ARCHITECTURE.md`
- `admin-panel/docs/ARCHITECTURE.md` (its opening decision note supersedes older sections)

The old Cloudflare Workers + Hono + Hyperdrive + Neon implementation under `backend/` is explicitly marked legacy by `backend/README.md`. Do not extend, deploy, or connect the active frontends to it. Its old architecture/research text and CI workflow remain in the repository and should be clearly labelled or retired through a separate reviewed cleanup, not silently treated as the active backend.

## 3. Repository structure and current state

| Area | Current responsibility | Inspection result |
|---|---|---|
| Root Next.js app | Student workspace | Existing UI and browser-local workspace state; Supabase SSR clients and proxy exist |
| `admin-panel/` | Institution Admin and Super Admin frontend | Separate Next.js app, Supabase SSR clients and proxy exist |
| `supabase/migrations/` | Active database schema and policies | Six migrations are recorded in the connected project |
| `supabase/functions/` | Trusted backend workflows | Reminder dispatcher function exists |
| `backend/` | Historical Cloudflare/Neon API | Legacy/inactive; its SQL tests target a different schema and runtime role |
| `.github/workflows/` | CI | Student and Admin quality pipelines exist; legacy backend workflow tests the Neon schema, not active Supabase RLS |
| `docs/` | Architecture, security and product decisions | Useful baseline, but status notes need to stay synchronized |

### Existing database model

The active Supabase project contains 17 public tables:
- Institutions, departments and academic sessions.
- Profiles, institution memberships and platform roles.
- Courses, classes and enrollments.
- Timetables and timetable entries.
- Keynotes, reminders and notifications.
- Push subscriptions, audit logs and system settings.

The live database inspection confirmed all 17 public tables have RLS enabled and `FORCE ROW LEVEL SECURITY` enabled. The project was healthy at inspection time. The Supabase Security Issues check completed with no reported findings. These are baseline observations, not proof that every policy matches the product's authorization rules.

The current schema does not contain dedicated attendance, exam, or assignment tables. Existing student workspace attendance, exams and tasks are browser-local prototype data, not secure multi-user cloud records.

## 4. RBAC work already present on PR #14

The draft PR currently adds 11 files/changes, including:
- Student route guard using verified Supabase claims and active institution membership.
- Institution Admin guard using active Admin membership or Super Admin role.
- Separate Super Admin guard.
- Guard placement in the Student home page and Admin/Super Admin layouts.
- Login-pending and access-denied pages.
- Confirmed development scope and initial RBAC security audit documentation.

The existing StudentWorkspace and Admin/Super Admin dashboard UIs were preserved. This PR does not redesign or implement Attendance, Exams/Tests, or Assignments/Deadlines. It does not connect matric-number/password authentication because verified institutional identity data is not available yet.

GitHub currently reports PR #14 as open, draft, and mergeable. It must remain unmerged until all RBAC release gates below pass.

## 5. Security findings and release blockers

### Blocker A — Course Representative access is not course-scoped

The schema has a `course_rep` membership role, but there is no representative-to-course/class assignment table in the active Supabase schema.

The live policies for courses and classes use general active institution membership. Published timetable and keynote policies also rely on institution membership. Consequently, a Course Representative can inherit broad institution-wide read access rather than being restricted to explicitly assigned courses/classes.

**Required work:** define the assignment unit from the existing academic model (course, class/cohort, or course offering), add explicit assignment records with institution-consistent foreign keys, and split student/representative/admin read policies. The representative must be unable to read or mutate unassigned course/class records, even by changing IDs in a request.

### Blocker B — Membership and role mutation governance needs adversarial tests

Current membership policies permit institution Admins to create/update student and Course Representative memberships in their own institution, while preventing them from assigning the Admin role through the policy check. Super Admin provisioning is separate and no client-side self-service grant should be introduced.

The intended rules still need explicit tests for:
- Admin cannot grant or modify Super Admin.
- Admin cannot create an Admin membership.
- Admin cannot modify memberships in another institution.
- A user cannot self-promote, change their own role, or take over another user's membership by altering `user_id`.
- Suspended, revoked, or inactive membership immediately loses access.
- Role changes and sensitive assignments are attributable and auditable.

**Required work:** inspect every writable membership column and decide which fields an Admin may change. Prefer narrow, audited server-side operations for role grants and sensitive changes instead of broad unrestricted row updates.

### Blocker C — No active Supabase RLS integration suite is present

The repository's `backend/tests/rls.integration.sql` tests a different legacy Neon schema (`class_clock_runtime`, `user_profiles`, `course_offerings`, etc.). It does not test the active Supabase schema (`institution_memberships`, `platform_roles`, `courses`, `classes`, etc.).

The legacy `backend-ci.yml` workflow therefore cannot be counted as evidence that Supabase RLS is correct. The current Student and Admin CI pipelines run application quality checks, not adversarial Supabase RLS integration tests. No `supabase/tests/` SQL policy suite was found in the inspected repository tree.

**Required work:** add Supabase-native database tests in the active migration/test workflow, run them against a disposable local Supabase/Postgres environment in CI, and assert both allowed and denied outcomes for SELECT/INSERT/UPDATE/DELETE as applicable. Never run destructive test fixtures against Gideon's production project.

### Blocker D — Route guards do not protect every data operation

The PR adds route-level protection. This is necessary but insufficient. Every future Server Action, Route Handler, server-side query/mutation, Edge Function, and privileged workflow must independently validate the actor, role, institution, and resource scope. RLS must remain the final data boundary for exposed tables.

### Blocker E — Controlled Super Admin bootstrap is not finished

The first Super Admin must be provisioned through a controlled, audited operator process. Do not add a public browser flow, ordinary Admin button, or self-grant RPC for Super Admin privileges. The bootstrap path needs a documented owner, approval, audit evidence, and a revocation/recovery procedure.

### Other important limitations

- Matric-number login and real account provisioning remain blocked until verified institution identity records and account-recovery rules are supplied.
- An empty database and a clean security-advisor result cannot prove cross-user or cross-institution isolation.
- The current frontend is a prototype for several student-owned records; localStorage is not a secure multi-device persistence layer.
- Do not expose Supabase secret/service-role keys in browser code or `NEXT_PUBLIC_*` variables.
- Avoid broad `SECURITY DEFINER` functions. Existing private helper functions use a fixed empty search path and explicit grants, but their call paths and ownership must remain reviewed because they execute with elevated privileges.

## 6. Research basis and engineering rules

Research was checked before proposing further implementation. The main sources are:
- Supabase RLS guide: https://supabase.com/docs/guides/database/postgres/row-level-security
- Supabase custom claims and RBAC: https://supabase.com/docs/guides/api/custom-claims-and-role-based-access-control-rbac
- Supabase SSR authentication: https://supabase.com/docs/guides/auth/server-side
- Supabase changelog, breaking changes: https://supabase.com/changelog?types=breaking-change
- OWASP Authorization Cheat Sheet: https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html
- OWASP Multi-Tenant Security Cheat Sheet: https://cheatsheetseries.owasp.org/cheatsheets/Multi_Tenant_Security_Cheat_Sheet.html
- OWASP IDOR Prevention Cheat Sheet: https://cheatsheetseries.owasp.org/cheatsheets/Insecure_Direct_Object_Reference_Prevention_Cheat_Sheet.html

These sources support the following rules:
1. Deny by default and grant the minimum permission required.
2. Authenticate identity separately from authorizing a role/action/resource.
3. Validate authorization on every request and at the data boundary.
4. Derive tenant context from verified membership, never from a client-supplied institution ID alone.
5. Test negative cases, not only successful user journeys.
6. In Supabase, enable RLS and appropriate SQL grants for every exposed table, then test policies using Supabase's database test workflow.
7. Use verified claims for server-side identity. Never authorize from editable user metadata.
8. Keep privileged credentials server-only. Review all elevated database functions as security-sensitive code.

## 7. Ordered implementation plan

No next feature starts until the current feature is complete, reviewed, documented, and merged.

### Phase 0 — Research and repository baseline
- Keep this inspection report current.
- Reconcile stale architecture and legacy CI documentation without deleting historical work casually.
- Review all active migrations, RLS policies, grants, helper functions, Storage policies, and Edge Functions.
- Confirm the exact Course Representative assignment model before implementing it.
- Establish local Supabase test execution in CI.

### Phase 1 — Finish RBAC
1. Complete the four-role permission matrix: Student, Course Representative, Institution Admin, Super Admin.
2. Implement explicit Course Representative assignments and scoped policies.
3. Harden membership mutation and Super Admin provisioning governance.
4. Complete route, Server Action, Route Handler and Edge Function authorization checks.
5. Add isolated Supabase/Postgres RLS integration tests, including forbidden cross-user, cross-course, cross-institution and privilege-escalation cases.
6. Run lint, typecheck, unit tests, production builds, dependency audit, local database tests and Supabase advisors.
7. Update the security audit with evidence, unresolved limitations and exact CI runs.
8. Review PR #14, merge only after every gate passes, then delete only the completed feature branch. Never delete `main`.

### Phase 2 — Attendance calendar and calculator
Research and design first. Then implement:
- Course/class session model and attendance status lifecycle.
- Calendar/history views.
- Student-owned attendance records.
- Attendance percentage, remaining allowable absences, sessions needed to reach a target.
- Clear distinction between institution/lecturer-verified attendance and student-entered records.
- RLS and server checks so students only access their own records; authorized staff can record/verify only within assigned scope.
- Unit, integration, RLS and UI tests before merge.

### Phase 3 — Exams and tests
Research and design first. Then implement:
- Institution/admin-managed exam and test schedule.
- Course and academic-session linkage.
- Student calendar, countdown and reminders.
- Separate official schedule data from student-specific reminder preferences.
- RLS, auditability, timezone handling and tests before merge.

### Phase 4 — Assignments and deadlines
Research and design first. Then implement:
- Course-linked assignments and due dates.
- Student-specific progress/status.
- Authorized staff/representative creation or updates only within explicitly assigned scope.
- RLS, auditability, validation and tests before merge.

## 8. Explicitly deferred

Do not build or expand these in this delivery:
- Study planner.
- Focus timer.
- Habit tracker.
- Expense tracker.
- Student opportunities directory.
- GPA/CGPA or grade calculator.
- AI study assistant.

Do not delete existing merged code for deferred features during unrelated work.

## 9. Definition of done for every feature

A feature is complete only when:
- Its requirements and architecture have been researched and documented first.
- The role/permission matrix and threat cases are explicit.
- Database constraints, grants and RLS are reviewed.
- All server-side operations enforce authorization.
- Positive and negative tests pass against an isolated database.
- Lint, typecheck, unit tests, production builds and dependency audits pass.
- Responsive and accessibility checks pass for the UI.
- The feature report lists changed files, evidence, CI runs, limitations and release steps.
- The PR is reviewed and merged before the next feature begins.

## 10. Environment and change-safety rules

- Use GitHub feature branches; preserve existing teammate code.
- Do not force-push, rewrite shared history, or delete `main`.
- Do not apply development migrations or test fixtures to the production Supabase project.
- Do not create paid Supabase branches.
- Do not fabricate matric numbers, real student accounts, or production seed data.
- Keep this report and the RBAC audit synchronized with actual code and test evidence.


## 11. Current execution constraint

The available build environment for this inspection does not have the Supabase CLI, Docker, or PostgreSQL client installed, and outbound network access is unavailable. The repository also does not currently contain `supabase/config.toml`. Therefore I cannot honestly claim that a local Supabase stack or RLS integration suite has been run from this environment.

This is a hard verification constraint, not a reason to test against production. The safe path is to establish the local Supabase project configuration using the official CLI workflow, create new migration files with `supabase migration new`, and run the local database/RLS suite in an isolated environment. GitHub Actions runners can provide the disposable Docker-backed test environment. Pin the CLI version explicitly: Supabase CLI v3 is now the default and changes database-command targeting and CI confirmation behavior. Follow the official migration guide before wiring the workflow:
- https://supabase.com/docs/guides/local-development/cli/getting-started
- https://supabase.com/docs/guides/local-development/cli/migrating-to-v3
- https://supabase.com/changelog/supabase-cli-v3

Until the isolated test path is available and passing, RBAC must remain unmerged and later feature work must remain blocked. Do not use production SQL execution as a substitute.


## 12. Delivery-cycle clarification — 6 December 2026

The owner has confirmed that RBAC, Attendance, Exams/Tests, and Assignments/Deadlines are intended to be delivered in one continuous work cycle next week, rather than being deferred to separate future weeks. This is a sequencing instruction, not permission to skip quality gates or promise a fixed completion date before the work is estimated.

Required sequence remains strict:
1. Finish and merge RBAC.
2. Research, implement, test, security-review, document and merge Attendance calendar/calculator.
3. Research, implement, test, security-review, document and merge Exams/Tests.
4. Research, implement, test, security-review, document and merge Assignments/Deadlines.

The owner has chosen not to spend time fixing the local tooling limitation at this stage. Leave the local environment as-is. This does not waive database security verification. Supabase's official guidance documents running pgTAP database tests in GitHub Actions with `supabase/setup-cli`, `supabase db start`, and `supabase test db`. Prefer that isolated CI path, after adding the required Supabase project configuration and test suite, rather than testing against the production database. If the isolated CI path cannot be established, report the limitation plainly and do not claim the affected security gates passed.

### Research references checked for this delivery decision

- Supabase testing and linting: https://supabase.com/docs/guides/local-development/cli/testing-and-linting
- Supabase automated testing with GitHub Actions: https://supabase.com/docs/guides/deployment/ci/testing
- Supabase database testing: https://supabase.com/docs/guides/database/testing
- Supabase pgTAP RLS testing: https://supabase.com/docs/guides/database/postgres/testing-row-level-security
- Supabase RLS policy and grants guidance: https://supabase.com/docs/guides/database/postgres/row-level-security
- OWASP Authorization Cheat Sheet: https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html

The Supabase documentation specifically recommends testing RLS allow/deny behavior against a local database and provides a GitHub Actions workflow for this. OWASP recommends deny-by-default and permission validation on every request. These are release requirements, not optional polish.
