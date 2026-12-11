# Class Clock — Delivery Progress Report

## Repository and hosting validation — 11 December 2026

- Active release candidate: PR #42, branch `feat/department-level-timetable-provisioning`, commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd`.
- The latest isolated CI run passed Student and Admin lint/type/unit/build checks, dependency audits, frontend secret scanning, Edge Function type checks, all database migrations, and **297 pgTAP assertions across 8 test files**.
- The database advisor returned no ERROR-level findings after replacing the Super Admin audit view's SECURITY DEFINER view boundary with a `security_invoker=true` view backed by a narrowly scoped, AAL2-checked private function. CI now fails on future advisor ERROR findings.
- The two release-candidate migrations after the last verified live baseline are `20261211173636_secure_reminder_dispatch_and_subscriptions.sql` and `20261211175148_scope_super_admin_governance_only.sql`. They passed in the isolated database; their live application status has **not** been verified.
- The connected Supabase integration did not expose project `mcpaofxjxtardiqiajvr`; only a different project was listed. The 10 December production snapshot below remains the last verified snapshot, not a fresh 11 December inspection. No production migrations, seeds, secrets, or Auth settings were changed.
- The connected Vercel team exposes one `class-clock` project. Its environment-variable query returned no project variables and zero hidden production variables; a separate Admin-panel project was not visible. The latest production deployment still points to `main` commit `f867efcfe7d563b40ec566c764b8a2af4d89170c`. The release-candidate preview for commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd` is READY, but it is not a production deployment.
- Do not merge PR #42, apply the two candidate migrations, or promote the preview until the owner confirms the exact Supabase project, remote migration history, required Vercel environment configuration, and production approval.

## Last verified live status — 10 December 2026 (not refreshed on 11 December)

> This is the last verified production snapshot. The target Supabase project could not be accessed through the connected integration on 11 December; do not treat this as a fresh live-state confirmation.

- Gideon's project `mcpaofxjxtardiqiajvr`, region `eu-west-2`, has **16 recorded migrations**, through `20261210083717_harden_timetable_admin_rpcs`. The repository migration filename matches that recorded version.
- The additive timetable hardening migration was applied after the isolated Supabase migration/RLS test suite passed. It adds the Admin timetable RPC protections, active-department visibility checks, conflict-review state, review invalidation on draft-entry changes, and conflict-confirmation audit logging.
- **19/19 public tables** have RLS and FORCE RLS enabled. The three Storage buckets remain private.
- `dispatch-reminders` is ACTIVE at Edge Function version 2, and its deployed source matches the repository. The database claim function and duplicate-reminder migrations are present in the live migration history.
- Live counts remain **zero institutions, zero Auth users, zero institution memberships, and zero platform roles**. No student, Admin, or Super Admin account exists yet.
- `pg_cron` and `pg_net` are available but not installed; the Vault has zero secrets and `cron.job` does not exist. Scheduled push dispatch is therefore not operational. VAPID secrets are absent.
- Read-only inspection finds 24 broad default-privilege entries owned by `supabase_admin`; the owner-level ACL hardening operation remains outstanding.
- The 10 December report recorded Student and Admin verification previews as READY. On 11 December, the connected Vercel team exposed only one `class-clock` project; its environment query returned no project variables and zero hidden production variables, and no separate Admin-panel project was visible. The latest production deployment still points to `main` commit `f867efcfe7d563b40ec566c764b8a2af4d89170c`.
- The 10 December report stated that the Student and Admin Vercel projects had only the Supabase URL and publishable key. The 11 December connected-team query returned no project-level environment variables. Reconcile the correct Vercel team/projects and configure the required Supabase URL/publishable key plus institution IDs before release.
- Google OAuth, email confirmation, SMTP/recovery delivery, and Supabase redirect allowlists still require owner-side dashboard verification. The connected project interface does not expose those Auth provider settings.

**Release remains blocked on institution provisioning, Auth configuration, the first privileged account grants, and the scheduler setup.** Do not re-run or duplicate the applied migration. No user data was seeded by the migration.


**Last updated:** 11 December 2026  
**Repository:** gideondamilare366/class-clock  
**Branch:** feat/department-level-timetable-provisioning  
**Release PR:** https://github.com/gideondamilare366/class-clock/pull/42  
**Reviewed commit:** 1981b62cd1b206a5acd8b37b5658a2518725dbbd  
**Supabase target:** Last verified target mcpaofxjxtardiqiajvr, eu-west-2; not accessible through the connected integration on 11 December  
**Production writes:** None by this session  
**Production deployment:** None by this session  
**Merge to main:** None

## Executive status

The work now covers the approved email-first Student identity design, Admin matric verification, class-scoped Storage access, private-bucket MIME/size restrictions, runtime privilege hardening, Course Representative workflow tests, and a final security review in progress.

Student and Admin/Super Admin remain separate Next.js applications. The existing Super Admin role and platform authorization model have been preserved. The Auth UUID remains the permanent identity; email/password and Google are the initial sign-in methods; matric is optional and institution-scoped.

**Current release status: NOT READY FOR PRODUCTION.** PR #42 passed the complete latest CI run: Student and Admin lint/type/unit/build checks, dependency audits, frontend secret scanning, Edge Function type checks, all migrations, migration-history verification, owner-level ACL boundary check, and 297 pgTAP assertions across 8 files. The database advisor returned no ERROR-level findings, and CI now fails on future ERROR-level advisor findings.

Production is still blocked: the connected Supabase integration did not expose the target project; the 10 December migration history must be rechecked by the owner; Vercel returned no project environment variables and no separate Admin-panel project; institution/department provisioning, Auth/OAuth/SMTP configuration, VAPID/Vault secrets, and scheduled dispatch remain owner-controlled. The two new candidate migrations were not applied by this session and their live status is unverified.

## Work completed in the candidate branch

### 1. Authentication redesign

- Replaced Student matric-number login with email/password login.
- Added Google OAuth sign-in from both login and signup.
- Added email signup with full name and a minimum 12-character password.
- Added a server-side OAuth callback that exchanges the code and rejects external, protocol-relative, and backslash-based redirects.
- Added Vitest coverage for safe callback destinations, Admin API same-origin/UUID/decision validation, bounded JSON parsing, and malformed matric-verification payloads.
- Added an institution onboarding page. Matric number is optional and can be added after email verification.
- Added generic Supabase email password recovery and a session-gated password update page; the previous temporary-password recovery flow is removed.
- Added a database registration RPC that requires confirmed email and binds the membership to auth.users.id.
- Added pending/verified/rejected matric states and institution-scoped uniqueness with a provisional case-insensitive comparison key; FUADSI normalization approval remains required.
- Added an AAL2 institution Admin verification/rejection RPC requiring a source evidence reference, audit event, cross-institution denial, self-verification denial, and one-time pending-state check.
- Protected academic-data helpers now require active verified Student membership. Course Representative access remains assignment-scoped.
- Removed the old roster claim, matric-login, and temporary-password Edge Function source paths and retired their UI routes.

### 2. Admin workflow

- Replaced the old roster operations page at /admin/students with a matric-verification queue.
- Added a server-side API that requires AAL2, resolves institution scope from trusted memberships or the separate Super Admin role, enforces same-origin POSTs, bounds request bodies, and calls the database RPC.
- The Admin UI supports verification and rejection, displays institution/department context, refreshes the pending queue, and communicates that every decision is audit logged.
- The existing Course Representative assignment/revocation workflow remains in place.
- The assignment API's historical profile lookup includes revoked/suspended representatives so audit history does not show missing names.

### 3. Database and privilege hardening

- Added optional matric identity and verification metadata to institution memberships.
- Added unique institution-scoped matric normalization.
- Prevented direct client writes to verification fields and removed table-wide authenticated UPDATE on institution_memberships; only the status column remains updateable through the normal grant.
- Revoked direct anon privileges on public application tables.
- Removed authenticated TRUNCATE, REFERENCES, TRIGGER, MAINTAIN, and sequence privileges.
- Revoked broad public-function execution and granted only the approved onboarding and verification RPCs.
- Restricted future public/private default grants created by postgres.
- Added a separate owner-run SQL operation for supabase_admin default ACLs. It cannot be executed by the normal postgres migration role and remains pending owner action.

### 4. Storage security

- Replaced institution-wide member reads for timetable/keynote objects with class-aware path authorization.
- Student reads require active enrollment in the exact class and verified matric status.
- Course Representative reads require an active, non-revoked assignment to the exact class.
- Admin reads and writes require AAL2 institution scope; writes must target an existing class or the keynote public path.
- Institution-wide keynote attachments use the explicit public path segment and active institution membership.
- Anonymous access to private buckets is denied by policy.
- Added MIME allowlists: avatars accept JPEG/PNG/WebP; timetables accept PDF/raster images/non-macro XLSX/CSV; keynote attachments accept PDF/raster images/Office Open XML/CSV/plain text.
- Kept 5/10/20 MiB size limits and added migration tests for bucket privacy, MIME types, and size limits. Live buckets were empty at audit time.
- Added Storage pgTAP tests for class scope, cross-institution denial, malformed paths, and anonymous denial.

### 5. Historical test breakdown from the 6 December candidate

The following per-feature counts describe the earlier test breakdown. The latest PR #42 suite supersedes the historical total and passes 297 pgTAP assertions across 8 SQL test files.

- Expanded Course Representative/RBAC tests to 37 assertions covering class and institution scope, revocation, suspension, duplicate assignment, immutable assignment identity, deletion denial, audit-history immutability, and Super Admin visibility.
- Added 29 email-first authentication assertions for confirmed email, optional matric, duplicate matric, pending/verified access, AAL2, self-verification, cross-institution verification, and audit events.
- Added 23 Storage authorization, Admin write-path, and bucket-configuration assertions, including MIME allowlists and upload-size limits.
- Expanded runtime privilege tests to 27 assertions.
- Total candidate pgTAP assertions: 120.
- Added OAuth redirect helper tests.

## Current CI status — passed at reviewed commit

At PR #42 commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd`, all current CI jobs passed:

1. Student ESLint, TypeScript, unit tests, production build, dependency audit, and frontend secret scan.
2. Admin ESLint, TypeScript, unit tests, focused authentication/security tests, production build, and dependency audit.
3. Deno type-check for the reminder Edge Function.
4. Fresh isolated Supabase startup and application of all repository migrations.
5. **297 pgTAP assertions across 8 SQL test files.**
6. Local migration-history verification.
7. Database security/performance advisor with no ERROR-level findings; the workflow now fails if a future ERROR-level finding appears.
8. Owner-level ACL operation correctly refuses the non-member runtime role.

Rerun all checks if PR #42's head changes.

## Remaining blockers

1. **Supabase project access and migration history:** the connected integration did not expose `mcpaofxjxtardiqiajvr`; the owner must connect the correct project and confirm the remote history before any live write.
2. **Vercel environment configuration:** the connected team returned no project environment variables; verify the correct team/projects and configure Supabase URL/publishable key plus institution IDs. A separate Admin-panel project was not visible.
3. **Institution provisioning:** FUADSI institution and Computer Science department records, approved display name/slug, and canonical matric normalization/evidence process remain owner/FUADSI decisions.
4. **Auth configuration:** verify email confirmation, Google OAuth, redirect allowlists, SMTP/recovery delivery, and privileged MFA in the live dashboard.
5. **Reminder operations:** configure VAPID keys in Supabase Vault, enable `pg_cron`/`pg_net` if approved, deploy the Edge Function, and install the schedule only after live database access and secret review.
6. **Backup/restore:** verify a production backup and a tested recovery path before applying the two new migrations.
7. **Human approval:** approve the exact target project, current remote history, candidate commit, and the two migration files before production operations.
8. **Browser/device verification:** perform real browser, mobile, accessibility, and notification-delivery checks after a properly configured preview environment is available.

## Explicitly not performed by this session

- No live Supabase migration or production table write.
- No production seed, real student/matric/roster import, or Auth account creation.
- No production secret creation/rotation, VAPID/Vault setup, or scheduler installation.
- No supabase_admin role assumption or default-ACL bypass.
- No new production Vercel deployment or promotion; only preview deployments were generated.
- No merge to main.

## Release decision

The engineering changes are substantial, but the candidate is not ready for production. Green CI from the old roster-first implementation is not transferable to this redesign. The release decision stays blocked until the exact current head passes all checks, the owner-level ACL operation is verified, FUADSI identity evidence is approved, and the project owner authorizes the exact production migration sequence.
