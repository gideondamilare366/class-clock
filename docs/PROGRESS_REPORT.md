# Class Clock — Delivery Progress Report

**Date:** 6 December 2026  
**Repository:** `gideondamilare366/class-clock`  
**Branch:** `feat/class-clock-rbac`  
**Pull request:** [#14](https://github.com/gideondamilare366/class-clock/pull/14)  
**Current reviewed feature-branch head:** `baef5ad689c96ff0cd72b13a839b94a1d1676d8e`  
**PR size at report preparation:** 215 commits, 69 changed files  
**Supabase target:** Gideon's existing project `mcpaofxjxtardiqiajvr`, region `eu-west-2`  
**Production writes:** None  
**Vercel operations:** None  
**Merge to main:** None

## Executive status

The two-application Next.js architecture and shared Gideon Supabase project are preserved. Student and Admin/Super Admin remain separate applications. The Super Admin role, schema, permissions, platform authorization helpers, routes and existing UI are retained. The FUADSI pilot's active operating workflows are Student, Course Representative and Admin for Computer Science; no Super Admin functionality has been removed, demoted or weakened.

PR #14 remains open, ready for review and unmerged. Squash remains the recommended eventual merge strategy because the PR contains one cohesive delivery rather than 215 independently releasable changes. GitHub currently reports the PR as mergeable; it remains open and unmerged. Merge is still prohibited without explicit owner approval.

The roster-first authentication, Admin MFA, Admin roster workflows and recovery code are implemented on the feature branch but are **not the approved initial authentication design**. The owner has approved email/password and Google registration, with optional institution-scoped matric collection and separate verification. The current roster-first authentication code must be redesigned before release. No real roster rows, student accounts or claim codes have been created. The four candidate migrations have not been applied to the live project. Production secrets have not been created or changed.

**Current release status: not complete.** All four current-head GitHub check runs on `e756adc58ddf5d88c09ea840341f24bf19f8069d` completed successfully: isolated migrations/pgTAP, Deno type checks, and Student/Admin quality checks. The isolated database job applied the six baseline and five candidate migrations and passed all 91 pgTAP assertions. These checks validate the current roster-first implementation and privilege hardening, not the newly approved email-first design. New checks are required after the authentication redesign.

## Phase tracker

| Phase | Status | Evidence / remaining gate |
|---|---|---|
| 1. PR hygiene | Partially complete | PR #14 reviewed; 215 commits/69 files; squash recommended; PR is ready for review and unmerged. All six checks passed on current head `baef5ad689c96ff0cd72b13a839b94a1d1676d8e`; the authentication redesign requires a new full run. |
| 2. Migration readiness | Reviewed; live apply blocked | Six live migration versions match baseline history. Four candidate migrations are ordered and rollback notes/approval request are prepared. Earlier isolated CI applied migrations through 180000 but pgTAP failed due test SQL quoting and a fixture count. Both defects were corrected; a fresh current-head migration/pgTAP run is pending. |
| 3. Authentication | Implementation present; integration gates open | Auth design was written first. Roster-first claim, matric login, opaque Auth aliases, IP+matric throttling, Admin AAL2 MFA, suspension/reactivation and Admin-assisted temporary-password recovery are implemented. Real Auth session refresh/expiry, alias acceptance, trusted IP header and first-Admin bootstrap still need isolated integration verification. |
| 4. Institution setup | Schema ready; provisioning blocked | Institution/department/session/course/class/enrollment relationships are institution-scoped. Pilot imports are server-restricted to configured FUADSI and Computer Science IDs. Those IDs and real institutional records have not been provisioned. |
| 5. Admin workflows | Implemented on branch; tests/activation pending | Course Representative assignment/revocation, roster CSV preview/import, one-time claim issue/revoke, suspension/reactivation and temporary-password reset UI/API exist. Database audit events cover roster status and claim/reset mutations. Full adversarial verification and real Admin operation are still blocked. |
| 6. Student integration | Partial | Authenticated owner-scoped workspace persistence remains. Student login, account claim and forced password-change screens are added. Other normalized academic features, cross-device verification, offline/retry/conflict and device behavior remain incomplete. |
| 7. Notifications | Partial / secret gate | Existing reminder dispatcher is unchanged. Cron scheduling, Web Push, VAPID, delivery failure/retry and real Android device verification remain open. No background alarm reliability is advertised. |
| 8. Security verification | Expanded tests authored; current run pending | `rbac_scoping.test.sql` declares 32 assertions and `auth_roster_claim.test.sql` declares 49, 81 total. Deno tests now compare login failure response shapes. Current-head pgTAP/Deno checks passed in CI. The 49 auth assertions cover the superseded roster-first flow and must be replaced; exhaustive table-by-table adversarial tests and Storage object tests remain required. |
| 9. UI, accessibility and performance | Partial | Admin MFA and roster operations UI, Student login/claim/password reset UI and responsive roster styles are present. Full keyboard/screen-reader/contrast/reduced-motion/low-end Android/bundle/memory review remains open. |
| 10. Launch review | Not started | Written checklist only. No deployment. |

## Phase 1 — PR hygiene

### What changed / reviewed

- Reviewed PR #14 and its existing two-app architecture.
- Confirmed the Student app remains at repository root and Admin/Super Admin remains in `admin-panel/`.
- Preserved Super Admin role, schema, permissions, routes and existing UI.
- Added a PR description with the current scope, migrations, tests, hard stops and release blockers.
- Recommended **squash** for the eventual merge. Do not merge without explicit owner authorization.

### Verification evidence

Earlier workflow runs on earlier branch heads reported:
- Student ESLint, TypeScript, Vitest, production build, dependency audit and frontend secret scan passed.
- Admin ESLint, TypeScript, production build, dependency audit and frontend secret scan passed.
- Deno Edge Function type checks passed on the recorded Edge Function commit.

Current-head quality, Deno, and database checks have now passed on `e756adc58ddf5d88c09ea840341f24bf19f8069d`. The authentication redesign will require another full run.

### Remaining

- Fresh Student and Admin lint, typecheck, tests, build, dependency audit and frontend secret scan.
- Human review of the expanded security implementation.
- No merge performed.

## Phase 2 — Migration readiness

### Live baseline

The connected project's recorded migration history contained these six versions, in order:

1. `20261205204440_initial_class_clock_schema`
2. `20261205204549_harden_rls_and_enable_realtime`
3. `20261205204716_tighten_student_owned_writes`
4. `20261205204759_index_foreign_keys_and_split_write_policies`
5. `20261205204912_link_notifications_to_reminders`
6. `20261205204921_enforce_unique_reminder_notification`

The following four candidate migrations are ordered after that baseline:

1. `20261206150000_scope_course_representatives_and_cloud_workspace.sql`
2. `20261206160000_roster_claim_authentication.sql`
3. `20261206170000_require_mfa_for_privileged_rls.sql`
4. `20261206180000_block_student_data_until_password_reset.sql`

### What was tested / found

- Read-only inspection confirmed the six-version live history and target project identity.
- An earlier isolated CI run applied the repository migrations through the four candidate migrations successfully.
- That run's pgTAP stage failed on malformed dollar quoting in newly added assertions and an expected roster row count that did not include the second synthetic fixture.
- The SQL test delimiters and expected count have been corrected. Additional password-reset tests were added after that run.
- A fresh current-head isolated migration + pgTAP run is still pending.

### Rollback and approval

- Migration-by-migration rollback notes are in `docs/MIGRATION_READINESS.md`.
- The exact approval request names all four migration files and the only permitted target project.
- The request is explicitly marked **not ready for approval** until current-head tests pass and the owner reviews the SQL.

**Hard Stop 1 remains active:** no migration has been applied to the live project. No production migration command has been run.

## Phase 3 — Authentication

### Implemented on the feature branch

- `docs/AUTH_DESIGN.md) was written before implementation.
- Matric number is an institution-scoped identifier, not a credential.
- A student can only claim an Admin-imported roster row.
- Claim codes are high entropy, single-use, hashed at rest, expiring, revocable and issued through an Admin-only AAL2 path.
- Claim reservation is atomic; completion creates a Student membership and consumes the claim.
- Internal Auth email aliases are random opaque values, not roster IDs or matric-derived values.
- Student matric resolution occurs in the server-side Edge Function.
- Unknown matric, wrong password, suspended account and Auth identity mismatch use a shared generic login failure shape.
- Login and claim functions enforce configured Origin allowlists, IP+matric rate buckets and progressive backoff. They fail closed if required configuration is absent.
- Student login, claim and forced password-change pages are implemented.
- Admin TOTP enrollment/challenge UI and AAL2 route/API guards are implemented.
- A new migration requires AAL2 in Admin and Super Admin RLS authorization helpers while preserving the Super Admin role.
- Admin-assisted password reset uses a random temporary password, one-time Admin display and out-of-band delivery. Student data access is blocked by RLS until the Student changes the password and completes the reset RPC.
- Suspension/reactivation changes roster and linked membership state. RLS denies data access immediately for a suspended Student; reactivation restores only the Student's own scoped access.

### Tests authored

- Roster isolation and claim-code issuance.
- Cross-matric claim denial.
- Claim reservation/reuse/revocation.
- Claim digest not exposed through status RPC.
- AAL2 required for claim issue/revoke and password reset.
- Separate IP and matric rate-limit buckets.
- Suspension removes existing Student session RLS access; reactivation restores scoped access.
- Admin-assisted reset locks Student data until the Student completes the reset.
- Deno tests compare unknown-matric, wrong-password and suspended-account failure response shapes.

### Not verified

- Real Supabase Auth acceptance of the `students.classclock.invalid` alias domain.
- Actual Auth session refresh rotation and access-token expiry against the isolated Auth service.
- MFA challenge/enrollment end-to-end against the isolated Auth service.
- Managed Supabase ingress trust for `cf-connecting-ip`; a forged-header probe is required.
- The first-Admin provisioning runbook still requires owner review and a controlled operator process.
- FUADSI must approve matric normalization; current implementation is trim-only exact matching.
- `APP_ALLOWED_ORIGINS` is not configured.
- `AUTH_RATE_LIMIT_HMAC_SECRET` is a production secret and has not been created or changed.

## Phase 4 — Institution setup

### Implemented

- Institution-scoped foreign keys and relationships across institutions, departments, sessions, courses, classes, enrollments, representative assignments and roster rows.
- Server-side roster import requires configured FUADSI institution and Computer Science department IDs.
- Import API verifies department belongs to the selected institution and uses a single atomic insert batch.
- Cross-institution access is tested in the existing RLS suite.

### Not done

- No FUADSI institution, Computer Science department, semester/session, course or class has been created by this work.
- No real student roster has been imported.
- No matric number or academic result has been fabricated.
- Owner must supply/confirm the real provisioning IDs and roster source.

## Phase 5 — Admin workflows

### Implemented on branch

- Course Representative assignment and revocation with immutable assignment identity/history.
- Roster CSV preview and validated import, limited to configured FUADSI/Computer Science IDs.
- One-time claim-code issuance and revocation.
- Account suspension and reactivation.
- Admin-assisted temporary-password reset with audit entry and forced Student password change.
- Admin TOTP MFA and AAL2 enforcement in route guards, API handlers and privileged RLS helpers.
- Sensitive operations derive actor identity from verified claims; the UI does not supply role authority.

### Remaining

- Current-head tests must pass.
- Full adversarial review of every sensitive mutation.
- Recovery delivery and first-Admin provisioning runbook require owner approval.
- No real roster import, real account creation or claim-code distribution is permitted in this work.

## Phase 6 — Student integration

- Existing Student workspace uses authenticated GET/PUT and owner-derived identity.
- RLS enforces owner-only workspace access and membership status.
- Cloud sync states are based on confirmed server responses.
- Student login, roster claim and forced password reset are now implemented.
- Password-reset-required and suspended Students are blocked from normal Student data queries by RLS helpers.
- Next.js proxy files refresh SSR sessions in both applications.

Still outstanding: normalized attendance/exam/assignment records, cross-device persistence test, offline/retry/conflict handling, complete error/loading states and real-device validation. The JSON workspace snapshot is not the canonical model for future institutional features.

## Phase 7 — Notifications

- Existing deployed `dispatch-reminders` Edge Function remains unchanged.
- No Cron schedule has been created or changed.
- Web Push and VAPID delivery are not implemented/verified.
- No VAPID secret has been created or changed.
- No background alarm reliability is advertised.
- Android device-test checklist and actual developer device run remain outstanding.

## Phase 8 — Security verification

### Test inventory

- `supabase/tests/rbac_scoping.test.sql`: 32 declared pgTAP assertions.
- `supabase/tests/auth_roster_claim.test.sql`: 49 declared pgTAP assertions.
- Total declared pgTAP assertions: **81**.
- `supabase/functions/_shared/auth-responses.test.ts`: Deno tests for generic failure equivalence and Auth identity mismatch.
- Existing Student/Admin CI includes frontend secret scanning.
- Edge Function CI type-checks the reminder dispatcher and new auth/reset functions.

### Remaining security work

- Current-head isolated migration and pgTAP run.
- Current-head Deno test/type-check run.
- Table-by-table adversarial test matrix for every public table: attempt to read and modify another student's row.
- Storage bucket/object policy adversarial tests, including representative assignment scope.
- Explicit privileged function grant review after all migrations.
- Audit-log immutability and completeness tests for every privileged mutation.
- Real Auth session refresh/expiry integration tests.
- Confirm no frontend secret in source, build output or client chunks on the current head.

## Phase 9 — UI, accessibility and performance

New UI includes Student login/claim/password reset, Admin MFA enrollment, and responsive Admin roster operations. The existing two-app layout and visual architecture are preserved.

Still required: keyboard-only navigation, screen-reader labels/announcements, focus order, contrast, reduced motion, empty/loading/success/error review, responsive checks, low-end Android testing, bundle-size and memory measurement. No decorative motion has been added to conceal unfinished functionality.

## Phase 10 — Launch review

Not started. Produce a written checklist only after all prior phases are verified. No deployment or Vercel operation is authorized.

## Hard stops

1. **Live migrations:** no migration of any kind may be applied to the live Supabase project without explicit owner approval naming the exact files and project.
2. **Vercel:** no Vercel action.
3. **Merge:** do not merge PR #14 or any branch into `main`.
4. **Real student operations:** do not import real students, create real accounts or send real claim codes.
5. **Production secrets:** do not create/change service-role, HMAC, VAPID or other production secrets.

## Engineering invariants

- Use only Gideon's Supabase project `mcpaofxjxtardiqiajvr` in `eu-west-2`.
- Preserve Student/Admin application separation and Super Admin architecture.
- Pilot is FUADSI Computer Science; institution-management UI is not part of this pilot.
- No fabricated students, matric numbers, enrollments, attendance or results.
- Authorization is enforced server-side and in RLS, never by UI visibility.
- No privileged key in frontend code.
- Never show data as cloud-synced unless the write was confirmed.
- Do not advertise background alarms until real-device validation.
- Do not start the Personalized Behaviour Learning System.
- Keep all unverified work labelled as unverified.


## Owner-approved authentication correction — 6 December 2026

The product owner has approved email/password and Google as the initial registration/sign-in methods. Matric number is not required to create or sign in to an account. It may be collected at registration or later onboarding, stored against the institution membership, and remains pending until institution-approved verification. Pending or missing matric identity cannot access protected academic data. The permanent identity remains the Supabase Auth UUID.

This changes the release assessment:
- The current code and migrations implement roster-first claim-code activation and matric-number login. They are not the approved initial authentication flow.
- The current CI is green for the old implementation, not for the approved replacement.
- The roster/claim migration and its password-reset dependent migration must be revised before any production migration.
- Google OAuth callback, verified identity linking, email signup, optional matric onboarding, verification state, and revised authorization tests remain to be implemented.
- The existing RBAC and Admin/Super Admin separation must be preserved.

The privilege-migration implementation commit `01398e3afc7ae2c9808cb38e48517ee7c217d81c` passed all six checks generated for that commit. The latest feature branch head `e756adc58ddf5d88c09ea840341f24bf19f8069d` also passed its four current-head checks. The 49 authentication assertions still cover the superseded roster-first flow and must be replaced. This is not a production migration approval. No live Supabase migration, Vercel operation, deployment, or merge was performed.

The follow-up repair work is tracked on `fix/auth-migration-reconciliation`. The live migration target remains Gideon's project `mcpaofxjxtardiqiajvr`; the currently connected Supabase account is not that project and must not be used for production operations.


## Live Supabase inspection — 6 December 2026

The Supabase connector was checked against project reference `mcpaofxjxtardiqiajvr`. The project name is `gideondamilare36@gmail.com's Project`, region `eu-west-2`, status `ACTIVE_HEALTHY`. This is the documented Gideon-owned Class Clock target. The live migration history was read and contains the six expected baseline migrations only. No candidate migration was applied.

Read-only schema inspection found:
- 17 public application tables, all with RLS and FORCE RLS enabled.
- All 17 inspected public tables currently contain zero rows.
- Three private Storage buckets: `avatars`, `keynote-attachments`, and `timetable-files`.
- Only `dispatch-reminders` is currently listed as an active Edge Function.
- The Supabase security issue check returned no findings.

A manual privilege audit found an important issue not surfaced by the advisor check: `anon` and `authenticated` both hold TRUNCATE, REFERENCES and TRIGGER privileges on all 17 public tables. The current default ACLs for both `postgres` and `supabase_admin` also grant broad privileges on future public tables, sequences and functions. This must be corrected before launch. A candidate least-privilege migration and a 10-assertion pgTAP test were added to `feat/class-clock-rbac`. The first CI attempt failed because the migration tried to alter `supabase_admin` defaults without role membership. Live inspection confirmed all 17 app tables are owned by `postgres`; the migration and tests were corrected to target the actual migration owner. The corrected CI run passed on commit `01398e3afc7ae2c9808cb38e48517ee7c217d81c`. The isolated database applied all six baseline and five candidate migrations, and all 91 pgTAP assertions passed. No production write occurred.

The current Storage policies for timetable and keynote files are institution-member scoped rather than class-assignment scoped. A class-aware object-path contract and adversarial Storage tests remain required.


## Latest verification update — 6 December 2026

Feature branch `feat/class-clock-rbac`, commit `32126b41a37ef2b6ca100e430ce3bf5a761a573a`: all four GitHub Actions checks passed. The isolated Supabase migration/RLS job passed after correcting the runtime privilege migration so it changes default ACLs only for the migration owner. Deno type checks and both quality jobs also passed.

This green run verifies the current candidate code, including the new runtime-privilege migration, in isolated CI. It does not mean the approved email-first/Google authentication design has been implemented. The current app and auth migrations still contain the superseded roster-first flow and remain a release blocker. No live migration, merge, or deployment has occurred.
