# Class Clock — Delivery Progress Report

**Date:** 6 December 2026
**Repository:** gideondamilare366/class-clock
**Branch:** feat/class-clock-rbac
**Pull request:** https://github.com/gideondamilare366/class-clock/pull/14
**Current branch head at report preparation:** 709ee2b92cea6f0f4de23d500fad4c86efbf12db
**Supabase target:** Gideon's project mcpaofxjxtardiqiajvr (eu-west-2)
**Production writes:** None
**Vercel operations:** None

## Executive status

The existing two-app Next.js/Supabase architecture is preserved. Student and Admin/Super Admin remain separate applications. Super Admin schema, role, authorization helpers, policies, routes and existing UI are retained; no Super Admin removal is proposed. The pilot's active operating scope is FUADSI Computer Science with Student, Course Representative and Admin workflows, while institution-scoped multi-tenant foundations and Super Admin platform governance remain intact.

PR #14 has been marked **Ready for review**, remains open and unmerged, and is reported mergeable by GitHub. The recommended merge method, if and when the owner authorizes a merge, is **squash** because the PR contains 104 commits for one cohesive RBAC foundation and 39 changed files. No merge has occurred.

## Phase tracker

| Phase | Status | Evidence / remaining gate |
|---|---|---|
| 1. PR hygiene | Partially complete | PR #14 reviewed at 104 commits/39 files; squash recommended; marked ready for review; CI green on head 709ee2b. Code review and owner merge approval remain open. |
| 2. Migration readiness | Reviewed; production gate blocked | Six live migration versions match repository history; candidate migration 20261206150000 is next and absent from production history; isolated CI applied repository migrations and pgTAP passed. Rollback notes and exact approval request are in docs/MIGRATION_READINESS.md. Do not apply without explicit approval. |
| 3. Authentication | Design written; implementation pending | docs/AUTH_DESIGN.md created before implementation. Real roster, claim issuance, matric login, MFA, recovery, suspension and attack tests remain unimplemented. Roster and recovery operating rules must be supplied by FUADSI. |
| 4. Institution setup | Partially present; provisioning not done | Schema supports institution/department/session/course/class/enrollment scope and composite tenant-safe relationships. No FUADSI or Computer Science records have been inserted. Controlled provisioning and relationship tests remain. |
| 5. Admin workflows | Partially implemented | Course Representative assignment/revocation UI/API exists and 26 pgTAP assertions pass in isolated CI. Roster import, claim-code issuance, reset/recovery, suspension/reactivation, audit logging for every privileged mutation and adversarial tests remain. |
| 6. Student integration | Partial | Authenticated workspace GET/PUT and owner RLS are implemented with explicit sync states. Other student features remain prototype/local or incomplete; normalized attendance/exam/assignment integration, cross-device verification, offline/retry/error coverage remain. |
| 7. Notifications | Partial / production secret gate | Existing dispatch-reminders Edge Function is deployed and handles in-app reminders. Cron scheduling and Web Push/VAPID delivery are not verified. VAPID secret creation/change is prohibited without separate approval. Android device test checklist remains to be completed. |
| 8. Security verification | Partial; release blocker | Current isolated suite has 26 pgTAP assertions. All 17 existing public tables have RLS and FORCE RLS in the live baseline; three Storage buckets are private. Full per-table cross-user tests, Storage representative scoping, privileged grants, function grants, audit tests and authentication attack tests remain. |
| 9. UI, accessibility, performance | Partial | Existing Student/Admin/Super Admin UI is preserved; auth holding/access-denied pages and sync states exist. Full keyboard/screen-reader/contrast/reduced-motion/responsive/low-end Android/bundle/memory review is outstanding. |
| 10. Launch review | Not started | Written-only launch checklist remains; no deployment is authorized. |

## Phase 1 — PR hygiene

### Changed / reviewed
- PR #14 contains 104 commits and 39 changed files.
- Student and Admin/Super Admin app boundaries remain separate.
- Existing Super Admin architecture and functionality are preserved.
- PR marked Ready for review. It remains open, unmerged and mergeable.
- Recommended eventual merge method: squash, for a coherent RBAC milestone and readable main history.

### Verification on current recorded head
- Student ESLint: passed.
- Student TypeScript: passed.
- Student Vitest: passed.
- Student production build: passed.
- Student dependency audit: passed.
- Student frontend secret scan: passed.
- Isolated Supabase migration/RLS job: passed; supabase test db ran on disposable CI database.
- Admin ESLint: passed.
- Admin TypeScript: passed.
- Admin production build: passed.
- Admin dependency audit: passed.
- Admin frontend secret scan: passed.

Runs: https://github.com/gideondamilare366/class-clock/actions/runs/47666468626 (Student app CI and isolated database tests), https://github.com/gideondamilare366/class-clock/actions/runs/47666468620 (Admin quality CI).

### Not verified
- Human review/approval of the PR.
- The expanded test requirements in this delivery prompt.
- Any production migration or launch behavior.

## Phase 2 — Migration readiness

The target project's recorded migration history contains exactly six versions:
- 20261205204440
- 20261205204549
- 20261205204716
- 20261205204759
- 20261205204912
- 20261205204921

The candidate 20261206150000_scope_course_representatives_and_cloud_workspace.sql is the next version and is not recorded in the live migration history. The isolated CI database job applied the repository migrations and ran the 26-assertion pgTAP file successfully. This is not production approval.

Read-only baseline inspection found 17 public tables with RLS and FORCE RLS enabled; private Storage buckets avatars, keynote-attachments and timetable-files; and private SECURITY DEFINER helpers with fixed empty search paths. Review findings include broad default SQL grants (RLS currently supplies the effective boundary) and institution-wide Storage read policies that need review against assigned-class Course Representative access.

Rollback notes and the exact approval request are recorded in docs/MIGRATION_READINESS.md. **The candidate migration has not been applied.**

## Phase 3 — Authentication

docs/AUTH_DESIGN.md is written first. It defines:
- A separate roster relation because current memberships require an Auth user and cannot represent an unclaimed roster row.
- Institution-scoped matric identifiers that are never credentials.
- Single-use high-entropy claim codes stored only as digests.
- Out-of-band code delivery.
- Server-side matric-to-Auth resolution and generic enumeration-resistant responses.
- IP+matric rate limiting, progressive backoff and fail-closed handling.
- Admin-assisted recovery only.
- Server-enforced Admin MFA/AAL2 and controlled first-Admin provisioning.
- Suspension/revocation semantics and mandatory attack tests.

Implementation is not complete. No real roster data, student account, claim code or production secret has been created.

## Phase 4 — Institution setup

The schema is institution-scoped, with departments, academic sessions, courses, classes and enrollments tied through tenant-aware foreign keys. The current pilot has not been provisioned with real FUADSI records. Do not insert guessed institution, department, session, course, class or student records. A controlled FUADSI/Computer Science provisioning plan and isolated cross-institution tests are still required.

## Phase 5 — Admin workflows

Existing Course Representative assignment management:
- Reads classes and active representative memberships within the Admin's allowed institutions.
- Assigns only existing active Course Representative memberships to active classes.
- Records assignment actor/time.
- Revokes with a timestamped transition and retains history.
- Denies assignment deletion.
- Supports revocation after representative suspension.

Still required:
- Validated roster import with preview and duplicate/error reporting.
- Claim-code generation, one-time display, revocation and re-issue.
- Admin-assisted account reset/recovery.
- Account suspension/reactivation and session invalidation.
- Immutable audit coverage for every privileged mutation.
- Adversarial route/API/RLS tests for each operation.
- Admin MFA/AAL2 enforcement before privileged mutations.

## Phase 6 — Student integration

The existing student workspace has authenticated GET/PUT persistence through a server Route Handler, owner-derived identity, payload validation, same-origin write checks, owner-scoped RLS, no-store responses and visible sync states. It must not show “synced” unless the save request succeeds.

Remaining work includes normalized institution/course-linked attendance, exam and assignment tables; RLS ownership tests; retry and offline behavior; conflict handling; cross-device persistence verification; and accessible loading/error states. A JSON workspace snapshot is transitional and must not be treated as the canonical data model for institutional features.

## Phase 7 — Notifications

A deployed Edge Function dispatch-reminders currently creates in-app notifications for due reminders and uses the existing service-role secret already configured in the project. This review did not change that secret or deploy code.

Supabase Cron scheduling, Web Push delivery, subscription lifecycle, delivery failure/retry handling and real-device validation remain open. VAPID secret creation or modification is a Hard Stop. Do not advertise reliable background alarms until tested on real Android devices.

## Phase 8 — Security verification

The current pgTAP file declares 26 assertions and passed in isolated CI. It covers scoped Course Representative access, student workspace ownership, membership privilege restrictions, assignment revocation, suspended-representative revocation, revocation actor and assignment deletion denial.

The complete requested suite must be expanded beyond 26 assertions. For each application table, tests must explicitly attempt to read and modify another student's row. Include Student, Course Representative, Admin and preserved Super Admin boundaries; suspended/revoked accounts; function execute grants; Storage object paths; audit immutability; and auth abuse cases.

## Phase 9 — UI, accessibility and performance

The existing visual architecture and dashboards must be preserved. The remaining review must cover keyboard operation, screen-reader names and announcements, focus order, contrast, reduced motion, empty/loading/success/error states, responsive layouts, low-end Android performance, bundle size and memory. No decorative work should conceal unfinished data or authorization behavior.

## Phase 10 — Launch review

A written launch checklist is still required. It must cover data provenance, Auth and MFA, RLS, Storage, auditability, backup/restore, monitoring, notification delivery, accessibility, performance, privacy, support and rollback. No deployment or Vercel action is authorized.

## Hard stops

1. **Live migration:** Do not apply 20261206150000_scope_course_representatives_and_cloud_workspace.sql or any other migration to the live project without explicit approval naming the exact migration and target project. Approval request is prepared in docs/MIGRATION_READINESS.md.
2. **Vercel:** No Vercel action.
3. **Merge:** Do not merge PR #14 or any branch into main.
4. **Real student operations:** Do not import real students, create real accounts or send real claim codes.
5. **Production secrets:** Do not create/change service-role, VAPID or other production secrets.

## Engineering invariants

- Preserve the two Next.js app boundary and shared Gideon Supabase project.
- Preserve Super Admin role, schema, route boundary, policies and existing UI; do not remove or weaken it.
- Pilot is FUADSI Computer Science; no institution-management UI is part of pilot delivery.
- No fabricated students, matric numbers, enrollments or results.
- Authorization is server-side and in RLS, never UI-only.
- No privileged key in browser code.
- Cloud sync status only after confirmed writes.
- Do not claim background alarms work until real-device validation.
- Do not start the Personalized Behaviour Learning System.
- Keep all unresolved checks marked unverified.
