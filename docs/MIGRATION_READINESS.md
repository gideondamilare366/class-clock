# Class Clock Migration and Security Readiness

## Repository and hosting validation — 11 December 2026

- Active release candidate: PR #42, branch `feat/department-level-timetable-provisioning`, commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd`.
- The latest isolated CI run passed Student and Admin lint/type/unit/build checks, dependency audits, frontend secret scanning, Edge Function type checks, all database migrations, and **297 pgTAP assertions across 8 test files**.
- The database advisor returned no ERROR-level findings after replacing the Super Admin audit view's SECURITY DEFINER view boundary with a `security_invoker=true` view backed by a narrowly scoped, AAL2-checked private function. CI now fails on future advisor ERROR findings.
- The two release-candidate migrations after the last verified live baseline are `20261211173636_secure_reminder_dispatch_and_subscriptions.sql` and `20261211175148_scope_super_admin_governance_only.sql`. They passed in the isolated database; their live application status has **not** been verified.
- The connected Supabase integration did not expose project `mcpaofxjxtardiqiajvr`; only a different project was listed. The 10 December production snapshot below remains the last verified snapshot, not a fresh 11 December inspection. No production migrations, seeds, secrets, or Auth settings were changed.
- The connected Vercel team exposes one `class-clock` project. Its environment-variable query returned no project variables and zero hidden production variables; a separate Admin-panel project was not visible. The latest production deployment still points to `main` commit `f867efcfe7d563b40ec566c764b8a2af4d89170c`. The release-candidate preview for commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd` is READY, but it is not a production deployment.
- Do not merge PR #42, apply the two candidate migrations, or promote the preview until the owner confirms the exact Supabase project, remote migration history, required Vercel environment configuration, and production approval.

## Last verified live status — 10 December 2026 (not refreshed on 11 December)

> This is the last verified production snapshot and supersedes the historical status, migration-count, and release statements below. The target project could not be accessed through the connected Supabase integration on 11 December; do not treat this snapshot as a fresh live-state confirmation.

- Gideon's project `mcpaofxjxtardiqiajvr`, region `eu-west-2`, has **16 recorded migrations**, through `20261210083717_harden_timetable_admin_rpcs`. The repository migration filename matches that recorded version.
- The additive timetable hardening migration was applied after the isolated Supabase migration/RLS test suite passed. It adds the Admin timetable RPC protections, active-department visibility checks, conflict-review state, review invalidation on draft-entry changes, and conflict-confirmation audit logging.
- **19/19 public tables** have RLS and FORCE RLS enabled. The three Storage buckets remain private.
- `dispatch-reminders` is ACTIVE at Edge Function version 2, and its deployed source matches the repository. The database claim function and duplicate-reminder migrations are present in the live migration history.
- Live counts remain **zero institutions, zero Auth users, zero institution memberships, and zero platform roles**. No student, Admin, or Super Admin account exists yet.
- `pg_cron` and `pg_net` are available but not installed; the Vault has zero secrets and `cron.job` does not exist. Scheduled push dispatch is therefore not operational. VAPID secrets are absent.
- Read-only inspection finds 24 broad default-privilege entries owned by `supabase_admin`; the owner-level ACL hardening operation remains outstanding.
- The 10 December report recorded Student and Admin verification previews as READY. On 11 December, the connected Vercel team exposed only one `class-clock` project; its environment query returned no project variables and zero hidden production variables, and no separate Admin-panel project was visible. The latest production deployment still points to `main` commit `f867efcfe7d563b40ec566c764b8a2af4d89170c`; the new release-candidate preview is not a production release.
- The 10 December report stated that the Student and Admin Vercel projects had only the Supabase URL and publishable key. The 11 December connected-team query returned no project-level environment variables. Reconcile the correct Vercel team/projects and configure the required Supabase URL/publishable key plus institution IDs before release.
- Google OAuth, email confirmation, SMTP/recovery delivery, and Supabase redirect allowlists still require owner-side dashboard verification. The connected project interface does not expose those Auth provider settings.

**Release remains blocked on institution provisioning, Auth configuration, the first privileged account grants, and the scheduler setup.** Do not re-run or duplicate the applied migration. No user data was seeded by the migration.


**Last updated:** 11 December 2026  
**Repository:** gideondamilare366/class-clock  
**Working branch:** feat/department-level-timetable-provisioning  
**Release pull request:** https://github.com/gideondamilare366/class-clock/pull/42  
**Reviewed candidate commit:** 1981b62cd1b206a5acd8b37b5658a2518725dbbd  
**Supabase target:** Last verified target is mcpaofxjxtardiqiajvr, eu-west-2; not accessible through the connected integration on 11 December  
**Production migration:** No 11 December candidate migration verified/applied  
**Production Auth changes:** None by this session  
**Production deployment or merge:** None by this session

## 1. Executive status

The candidate branch now reflects the approved email/password + Google authentication direction. Supabase Auth UUID is the permanent identity. Matric number is optional, institution-scoped, and pending until an AAL2 institution Admin verifies it. Students without verified matric identity cannot access protected academic data.

The candidate also includes class-scoped private Storage reads, a new Admin matric-verification workflow, expanded assignment/audit tests, and tighter runtime privileges.

**Release status: NOT READY FOR PRODUCTION.** PR #42's exact reviewed commit passed Student, Admin, Edge Function, dependency/secret, isolated migration, 297 pgTAP assertion, migration-history, owner-ACL-boundary, and database-advisor checks. Production remains blocked because the target Supabase project could not be accessed, the remote migration history needs owner verification, required Vercel environment variables were not returned by the connected team, and institution/Auth/scheduler setup remains owner-controlled.

The two 11 December candidate migrations were not applied by this session; their live status is unverified because the target project was inaccessible. No production secrets, Auth settings, accounts, or student data were changed.

## 2. Historical initial project baseline — 6 December 2026 (superseded)

This 6 December snapshot is retained for historical context only. The later 10 December snapshot above supersedes its six-migration/17-table counts. The connected project identity was confirmed as mcpaofxjxtardiqiajvr in eu-west-2 at that time.

The live migration history contains exactly these six baseline versions:

1. 20261205204440_initial_class_clock_schema
2. 20261205204549_harden_rls_and_enable_realtime
3. 20261205204716_tighten_student_owned_writes
4. 20261205204759_index_foreign_keys_and_split_write_policies
5. 20261205204912_link_notifications_to_reminders
6. 20261205204921_enforce_unique_reminder_notification

Read-only inspection found:

- 17 public application tables; all 17 had RLS enabled and FORCE RLS enabled.
- All 17 inspected application tables were empty at the time of inspection.
- All 17 public application tables were owned by postgres.
- Three private Storage buckets: avatars, keynote-attachments, timetable-files.
- Supabase Security Advisor returned no findings at that inspection.
- Manual privilege inspection found excessive privileges not surfaced by the advisor: anon held broad direct table privileges, authenticated held TRUNCATE/REFERENCES/TRIGGER on application tables, and default ACLs were broad for objects created by postgres and supabase_admin.

The Security Advisor result does not replace manual grant, RLS, Storage, or application-level testing.

### Detailed privilege audit — 6 December 2026 (historical)

A second read-only query against the live project confirmed at that time:

- 17/17 public tables have RLS and FORCE RLS enabled; all 17 are owned by postgres.
- anon currently has at least one direct table privilege on all 17 public tables.
- authenticated currently has TRUNCATE, REFERENCES, TRIGGER, and PostgreSQL 17 MAINTAIN on all 17 public tables.
- authenticated currently has direct INSERT, UPDATE, and DELETE privileges on audit_logs. The candidate privilege migration explicitly removes those three privileges; trusted trigger/RPC code remains able to append audit events.
- The live public schema has only two public functions, and neither anon nor authenticated currently has EXECUTE on them. The candidate migration explicitly grants EXECUTE only to the two approved email-first RPCs.
- anon cannot CREATE in public or use the private schema; authenticated cannot CREATE in public and retains private schema USAGE. The candidate migration preserves these boundaries and adds explicit schema tests.
- postgres is not a member of supabase_admin. All inspected application tables, sequences, and public/private functions are postgres-owned; no inspected public/private application object was owned by supabase_admin.
- Current postgres default ACLs include broad grants in public and storage. Current supabase_admin defaults include broad grants in public, graphql, and graphql_public. The candidate migration hardens postgres defaults for the application public/private schemas. The owner-level operation targets supabase_admin defaults for public/private only. Supabase-managed storage and GraphQL schema-specific defaults are intentionally left untouched pending a separate Supabase service-compatibility review.
- The three live Storage buckets are private and currently contain zero objects. Their existing size limits are 5 MiB (avatars), 10 MiB (timetable-files), and 20 MiB (keynote-attachments). Their MIME allowlists were null before the candidate migration.


## 3. Historical migration sequence — applied by 10 December 2026

These six migrations were validated in CI and were included in the last verified 10 December live history. They follow the original six schema-baseline migrations:

1. 20261206150000_scope_course_representatives_and_cloud_workspace.sql
2. 20261206160000_email_first_student_identity.sql
3. 20261206170000_require_mfa_for_privileged_rls.sql
4. 20261206180000_require_verified_matric_and_class_storage_scope.sql
5. 20261206190000_restrict_runtime_default_privileges.sql
6. 20261206200000_restrict_storage_bucket_upload_types.sql

These six migrations were validated in isolated CI and were included in the last verified 10 December live history. They must not be re-run. The two new 11 December candidate migrations are documented in Section 3A.

### Migration 150000: class and Course Representative scope

- Adds institution/class-scoped Course Representative assignment and cloud workspace controls.
- Assignment identity is immutable after creation.
- Revocation records actor and timestamp; assignment deletion is denied.
- Student, Course Representative, Admin, and Super Admin reads are constrained by institution/class scope.
- Existing Super Admin platform role remains separate.

### Migration 160000: email-first Student identity

- Uses auth.users.id as the permanent identity.
- Removes the superseded roster/claim/matric-login schema from the candidate sequence.
- Adds optional matric number and institution-scoped uniqueness using a provisional uppercase comparison key; FUADSI must approve or replace this normalization rule before production.
- Adds not_provided, pending_verification, verified, rejected states.
- Requires confirmed email before Student institution onboarding.
- Exposes a narrow self-registration RPC and an AAL2 Admin verification/rejection RPC.
- Blocks self-verification and cross-institution verification.
- Audit logs verification decisions and a required source/evidence reference; unsupported external-registry methods are rejected until a trusted integration exists.
- Removes table-wide authenticated UPDATE from institution_memberships and grants only status-column updates.

### Migration 170000: privileged MFA

- Requires AAL2 for privileged Admin and Super Admin operations.
- Retains the separate Super Admin role and its platform scope.
- Keeps self-role visibility limited to the account's own MFA enrollment flow.

### Migration 180000: verified matric and class-scoped Storage

- Requires verified matric for Student academic-data access.
- Keeps Course Representative access assignment-scoped.
- Restricts timetable and keynote Storage reads to exact class enrollment/assignment scope or AAL2 institution Admin scope.
- Institution-wide keynote objects use a separate public path segment and require active institution membership.
- Bulk timetable source files remain Admin-only unless split into class-scoped objects.

### Migration 190000: runtime privileges

- Revokes direct public-table privileges from anon.
- Removes TRUNCATE, REFERENCES, TRIGGER, MAINTAIN and sequence privileges from authenticated.
- Removes direct INSERT, UPDATE and DELETE on audit_logs from authenticated; trusted trigger/RPC code remains the only append path.
- Restricts CREATE on public/private schemas and keeps private schema usage for authenticated/service_role only.
- Revokes broad execute privileges on public functions and grants only the approved Student registration and Admin verification RPCs.
- Removes broad global and schema-scoped default grants for future public/private objects created by postgres.
- Does not change supabase_admin default ACLs because the normal migration role is not a member of supabase_admin.

Migration 200000: Storage upload restrictions

- Creates or updates avatars, timetable-files, and keynote-attachments as private buckets, so clean local Supabase stacks and the hosted project use the same configuration.
- Restricts avatars to JPEG, PNG, and WebP.
- Restricts timetable uploads to PDF, supported raster images, non-macro XLSX, and CSV.
- Restricts keynote attachments to PDF, supported raster images, Office Open XML, CSV, and plain text.
- Preserves 5/10/20 MiB per-bucket size limits.
- The live buckets contained zero objects at the read-only audit.

## 3A. Current release-candidate migrations — not verified on production

After the last verified 16-version live baseline ending at `20261210083717_harden_timetable_admin_rpcs`, the active release branch contains:

1. `20261211173636_secure_reminder_dispatch_and_subscriptions.sql`
2. `20261211175148_scope_super_admin_governance_only.sql`

Both pass in the isolated Supabase database at PR #42 commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd`. The second migration now uses an invoker-secured public audit view and a private, pinned-search-path helper that returns only redacted audit fields after checking AAL2 Super Admin authorization. The latest database advisor run reported no ERROR-level findings.

The connected Supabase integration did not expose the target project on 11 December. Therefore these two migrations must be treated as **not verified on production** until the project owner checks the remote migration history. Do not push either migration without exact project confirmation, backup/restore readiness, and owner approval.

## 4. Owner-level supabase_admin ACL operation

The file `supabase/operations/restrict_supabase_admin_default_privileges.sql` is retained as an audit artifact. Supabase's hosted-platform guidance identifies `supabase_admin` as an internal reserved role; its default privileges cannot be changed by the customer `postgres` role through the normal project connection.

**This is not a production release gate for the current hosted project. Do not ask the owner to assume `supabase_admin`, grant it to `postgres`, or weaken role boundaries.** The actionable application control is `20261206190000_restrict_runtime_default_privileges.sql`, which restricts grants/default privileges for `postgres`-owned application objects. If a specific exposed `supabase_admin`-owned object is discovered, open a Supabase support case with its exact grants rather than attempting to assume the reserved role.

## 5. Tests added on the candidate branch

Current declared pgTAP assertions:

| Suite | Assertions | Main coverage |
|---|---:|---|
| rbac_scoping.test.sql | 37 | Class/institution scope, assignment revocation, suspension, duplicate assignment, immutable identity/history, deletion denial, Admin/Super Admin boundaries |
| email_first_auth.test.sql | 29 | Email confirmation, optional matric, pending/verified/rejected gates, duplicate matric, cross-institution isolation, AAL2, self-verification denial, audit |
| storage_class_scope.test.sql | 23 | Course Rep assignment scope, Student enrollment scope, Admin read/write path validation, cross-institution denial, MIME/size restrictions, malformed paths, anonymous denial |
| runtime_privileges.test.sql | 31 | anon/authenticated grants, MAINTAIN denial, audit immutability, function execution, trigger-only function denial, SECURITY DEFINER search_path, global/schema postgres defaults, schema CREATE/USAGE, table ownership |
| **Total** | **120** | |

Vitest also covers OAuth redirect safety, Admin API same-origin/UUID/decision validation, bounded JSON parsing (including UTF-8 byte limits), and malformed matric-verification payloads.

These are authored assertions, not evidence of a passing current-head run. The exact current branch head must pass the complete isolated migration + pgTAP workflow and all Student/Admin/Edge CI jobs before the candidate can be considered ready.

## 6. Admin workflow and security changes

The Admin /admin/students screen is now a matric-verification queue. Its API:

- Requires a valid authenticated identity and AAL2.
- Resolves institution scope from trusted database membership or the separate Super Admin role.
- Uses same-origin POST validation and bounded JSON input.
- Calls the database verification RPC rather than writing verification fields directly.
- Returns no-store responses.
- Relies on database-side institution, self-verification, state, and audit checks as the final authority.

Course Representative assignment/revocation remains separate. The Admin API history lookup includes profiles for historical assignment holders, including suspended/revoked representatives. The database denies assignment deletion and preserves revocation history.

## 7. Storage security and compatibility

New object read paths:

- institution-uuid/class-uuid/filename for class-specific timetable and keynote objects.
- institution-uuid/public/filename for institution-wide keynote attachments only.

Students require verified matric and active enrollment in the exact class. Course Representatives require a non-revoked assignment to the exact class. Institution Admin reads and writes require AAL2; writes must use exactly three path segments and target an existing class under the correct institution or the institution-wide keynote public path. Nested folders and `.`/`..` filename segments are rejected. Anonymous access is denied because the buckets are private.

The repository currently has no timetable/keynote upload client, so no client path migration was needed. The bucket MIME allowlists are defense in depth, not content sniffing; future upload handlers must validate file signatures and reject mismatched extensions/content types. Before adding one, use the exact path contract and validate file content rather than trusting the MIME header alone. Existing bulk timetable source files must remain Admin-only or be split into class-specific objects. Do not assume the policy change automatically migrates existing object names.

## 8. Authentication and institution integration gates

The code supports email/password registration and login, Google OAuth, generic email password recovery, safe callback handling, optional matric onboarding, and the Admin verification queue. The following project-level work is still required:

- Enable and verify email confirmation and a server-side minimum password length of 12 in Supabase Auth.
- Configure Google OAuth provider credentials in the owner-controlled Supabase project.
- Add exact Student and Admin callback URLs to the Auth redirect allowlist.
- Test email/Google identity linking and duplicate-account behavior using Supabase's supported linking flow.
- Set NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID only after the approved FUADSI institution record exists.
- Obtain a real FUADSI-approved matric verification source and document who may review it.
- Do not mark any student verified based only on self-attestation or email ownership.

No production Auth settings or secrets have been changed.

## 9. Rollback and forward-repair posture

The candidate migrations have not been applied to production, so there is no live data to roll back from these changes. The six baseline migrations must remain untouched.

If the candidate is deployed later:

- Prefer a forward repair over dropping verification metadata or audit history.
- Do not remove the verified-matric RLS gate while unverified accounts may have access to academic records.
- Do not restore broad anon/authenticated grants as a rollback shortcut.
- Do not delete assignment history or audit events.
- Storage policy rollback must not reopen institution-wide reads to all members.
- Any account reconciliation must preserve auth.users UUIDs and foreign keys.

Before production, add a project-specific backup/restore test and a reviewed forward-repair plan for the exact migration commit.

## 10. Explicit exclusions and release conditions

Not performed:

- No live migration application.
- No production table writes or fixture inserts.
- No real student/matric/roster imports.
- No Auth account creation.
- No production secret creation or rotation.
- No supabase_admin ACL operation.
- No Vercel operations or deployment.
- No merge to main.

Release conditions:

1. Exact current-head Student, Admin, Edge Function, database migration, pgTAP, dependency, and secret-scan checks pass.
2. The owner-level supabase_admin ACL operation is executed and verified.
3. Supabase email/Google provider settings and redirect allowlists are configured and tested.
4. The FUADSI matric verification source and review process are approved.
5. Storage upload clients conform to class-scoped paths.
6. Backup/restore and forward-repair plans are reviewed.
7. Gideon explicitly approves the exact project, commit, and migration files before any production write.


## 11. Hosted Supabase managed-role clarification (7 December 2026)

The earlier Section 4 and Release Condition 2 describe the `supabase_admin` default-ACL script as an owner-run operation. This instruction is superseded for the hosted Supabase project. Supabase's current managed-platform guidance states that `supabase_admin` is reserved for Supabase and its default privileges cannot be changed by the customer `postgres` role; role membership and `SET ROLE` are not supported workarounds. Do not ask an owner to sign in as `supabase_admin`, grant that role to `postgres`, or attempt to bypass the reserved-role boundary. The prepared SQL file remains an audit artifact, not an executable production step.

The Class Clock application control is migration `20261206190000_restrict_runtime_default_privileges.sql`, which hardens grants and defaults for application objects created by `postgres`. After deployment, verify actual object ownership, direct grants, effective privileges, RLS, and schema exposure. Keep application objects owned by `postgres`; do not create application objects as `supabase_admin`. If a specific Supabase-managed object remains concerning, request a supported resolution from Supabase rather than attempting privileged role access. This correction removes the `supabase_admin` operation as a release gate, but does not waive any other production gate in this document or in `docs/PRODUCTION_ACTIVATION_RUNBOOK.md`.
