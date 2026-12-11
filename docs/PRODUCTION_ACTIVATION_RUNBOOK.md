# Class Clock Production Backend Activation Runbook

## Repository and hosting validation — 11 December 2026

- Active release candidate: PR #42, branch `feat/department-level-timetable-provisioning`, commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd`.
- The latest isolated CI run passed Student and Admin lint/type/unit/build checks, dependency audits, frontend secret scanning, Edge Function type checks, all database migrations, and **297 pgTAP assertions across 8 test files**.
- The database advisor returned no ERROR-level findings after replacing the Super Admin audit view's SECURITY DEFINER view boundary with a `security_invoker=true` view backed by a narrowly scoped, AAL2-checked private function. CI now fails on future advisor ERROR findings.
- The two release-candidate migrations after the last verified live baseline are `20261211173636_secure_reminder_dispatch_and_subscriptions.sql` and `20261211175148_scope_super_admin_governance_only.sql`. They passed in the isolated database; their live application status has **not** been verified.
- The connected Supabase integration did not expose project `mcpaofxjxtardiqiajvr`; only a different project was listed. The 10 December production snapshot below remains the last verified snapshot, not a fresh 11 December inspection. No production migrations, seeds, secrets, or Auth settings were changed.
- The connected Vercel team exposes one `class-clock` project. Its environment-variable query returned no project variables and zero hidden production variables; a separate Admin-panel project was not visible. The latest production deployment still points to `main` commit `f867efcfe7d563b40ec566c764b8a2af4d89170c`. The release-candidate preview for commit `1981b62cd1b206a5acd8b37b5658a2518725dbbd` is READY, but it is not a production deployment.
- Do not merge PR #42, apply the two candidate migrations, or promote the preview until the owner confirms the exact Supabase project, remote migration history, required Vercel environment configuration, and production approval.

**Status:** Prepared for owner review. No production writes authorized by this document; PR #42 remains an unmerged release candidate.

## Live project correction — 10 December 2026

> This read-only snapshot supersedes the historical baseline and migration-count statements in the sections below. Those sections document the earlier release plan and must not be used as a description of the current live database.

The last verified live target was Gideon's Supabase project `mcpaofxjxtardiqiajvr` in `eu-west-2`. Inspection on 10 December 2026 found the following. This snapshot was not refreshed on 11 December because the connected Supabase integration could not access that project; treat it as last-known state, not a current confirmation:

- **16 recorded migrations** applied, through `20261210083717_harden_timetable_admin_rpcs` (the repository file is `20261210083717_harden_timetable_admin_rpcs.sql`). This additive migration was applied after the isolated migration/RLS suite passed.
- **19/19 public tables** have both RLS and FORCE RLS enabled.
- The three configured Storage buckets are private.
- The `dispatch-reminders` Edge Function is deployed and ACTIVE (version 2); its deployed `index.ts` exactly matches the repository source.
- Security Advisor currently reports five authenticated `SECURITY DEFINER` RPCs and one multiple-permissive-policy performance warning. The five RPCs are intentionally callable by authenticated clients and each performs its own identity, AAL2, institution-scope or service-role checks; review the function definitions and tests rather than blindly revoking them.
- **Zero institutions, zero Auth users, zero institution memberships, and zero platform roles.** No student, Admin, or Super Admin account currently exists.
- `pg_cron` and `pg_net` are available in the extension catalogue but are not installed; `cron.job` is absent; the Vault contains zero secrets. The scheduled dispatcher therefore is not operational.
- On 10 December, the owner reported two Vercel projects with only the Supabase URL and publishable key. An 11 December read-only inspection of the connected Vercel team found one `class-clock` project, no project-level environment variables (`hiddenProductionEnvCount` was zero), and no separately visible Admin-panel project. Reconcile this discrepancy in the correct Vercel team before release. `NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID`, `CLASS_CLOCK_PILOT_INSTITUTION_ID`, and `CLASS_CLOCK_PILOT_DEPARTMENT_ID` still require owner-side confirmation after institution provisioning.
- Google OAuth, email confirmation, redirect allowlists, recovery templates, and SMTP delivery require owner-side dashboard verification; the connected read-only project interface does not expose those Auth provider settings.

One additive production migration was applied on 10 December 2026: department timetable RPC hardening, archived-department visibility enforcement, conflict-review fields, draft-review invalidation, and conflict-confirmation audit logging. The live migration history was re-read afterward and contains 16 versions. Do not re-run this migration or any earlier migration. The owner-level `supabase_admin` default-ACL operation remains outstanding; live read-only inspection currently finds 24 broad default-privilege entries. This is a managed-platform ownership limitation described in Section 3, not a task to work around.

## Account and role provisioning model

All people authenticate through the same Supabase Auth service. Supabase Auth stores and hashes passwords; Class Clock must never store a second plaintext password or invent an application-managed password hash.

- **Student:** create an account through the Student `/signup` flow, verify the email, then complete institution onboarding. Matric number is optional at signup and remains pending until an authorized FUADSI Admin verifies it.
- **Institution Admin:** the person first creates/verifies an Auth account. The project owner then grants that Auth UUID an active `admin` membership for the correct institution. The Admin app requires AAL2 authenticator MFA.
- **Super Admin:** the person first creates/verifies an Auth account. The project owner grants that Auth UUID the `super_admin` row in `public.platform_roles`. Super Admin access is platform-wide and also requires AAL2 MFA.

Admin and Super Admin are separate authorization roles, not separate password databases. If different people hold those roles, they should have separate Auth accounts and their own passwords. A user must never be able to self-assign either role from signup or user metadata. For the first Super Admin, use the owner-controlled template `supabase/operations/bootstrap_pilot_admin_accounts.sql` after both intended emails have been verified and the FUADSI institution has been provisioned; replace the placeholders, review the identities, and run it as the project owner. Do not embed a shared bootstrap password in the app or repository.

Before student onboarding can complete, the owner must provision the approved FUADSI institution and Computer Science department, then add the resulting institution UUID as `NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID` to the Student Vercel project. Until then, signup and email authentication can work, but institution onboarding and protected academic data cannot.
  
**Target project:** `mcpaofxjxtardiqiajvr` (Gideon's project, `eu-west-2`, PostgreSQL 17).  
**Candidate branch:** `feat/department-level-timetable-provisioning`  
**Candidate commit reviewed:** `1981b62cd1b206a5acd8b37b5658a2518725dbbd`  
**Release PR:** https://github.com/gideondamilare366/class-clock/pull/42  
**Last verified CI:** Student, Admin, Edge Function, dependency/secret checks and isolated Supabase migration/RLS/advisor checks passed; database suite passed 297 assertions across 8 test files. Re-run all checks if the branch head changes.

## 1. Historical initial production baseline — 5 December 2026 (superseded)

The six migrations below are the original schema baseline only. The last verified full live history is 16 migrations through `20261210083717_harden_timetable_admin_rpcs` as recorded in the 10 December snapshot above. This older six-migration list is retained for history and must not be treated as the complete current migration history:

1. `20261205204440_initial_class_clock_schema`
2. `20261205204549_harden_rls_and_enable_realtime`
3. `20261205204716_tighten_student_owned_writes`
4. `20261205204759_index_foreign_keys_and_split_write_policies`
5. `20261205204912_link_notifications_to_reminders`
6. `20261205204921_enforce_unique_reminder_notification`

The 10 December snapshot reported zero institutions, Auth users, institution memberships, and platform roles. The two current candidate migrations are listed in Section 5; their production application status has not been verified.

## 2. Release gates and ownership

This runbook separates actions by authority:

- **Repository maintainer:** review the exact candidate commit, run CI, and prepare a release tag/record.
- **Supabase project owner (Gideon):** approve the target project and migration sequence, take/verify backups, configure Auth providers, provision the institution and privileged accounts, and perform the production migration.
- **FUADSI authority:** approve the institution's official display name, matric-number normalization rule, and the evidence source/process used for matric verification.
- **Application deploy owner:** configure the public publishable key and institution IDs in each app's hosting environment. Never place a secret/service-role key in a browser environment.

Do not merge PR #42 to `main`, deploy a new application version, or apply production migrations merely because CI is green. CI validates the candidate in isolation; it does not approve production changes.

## 3. Important correction: the supabase_admin default-ACL script

The earlier readiness notes described `supabase/operations/restrict_supabase_admin_default_privileges.sql` as an owner-run operation. **Do not ask the project owner to log in as `supabase_admin`, grant that role to `postgres`, or attempt `SET ROLE supabase_admin`.**

Supabase's current hosted-platform guidance says `supabase_admin` is an internal reserved role and its default privileges cannot be changed by the customer `postgres` role. The prepared script's role precondition therefore cannot be satisfied through the normal hosted project connection. This is a managed-platform limitation, not a missing password or a reason to weaken role boundaries.

The actionable application control is migration `20261206190000_restrict_runtime_default_privileges.sql`: it restricts grants and default privileges for application objects created by `postgres`, which owns the Class Clock application tables. Keep application objects owned/created by `postgres`, do not create app objects as `supabase_admin`, and do not install extensions into exposed schemas without a separate review of their ownership and grants. Re-audit actual object ownership and effective grants after migration. If the team still believes a specific `supabase_admin`-owned application object is exposed, open a Supabase support case with the exact object and grants rather than trying to assume the reserved role.

The existing operation SQL is retained as an audit artifact, but it is **not a production release gate for this hosted project** unless Supabase provides a supported, project-specific procedure that changes this conclusion.

## 4. Pre-migration checks

The owner should complete all of these before applying anything:

1. Confirm the dashboard project reference is exactly `mcpaofxjxtardiqiajvr`, region `eu-west-2`. Stop if it differs.
2. Freeze schema changes from other contributors during the release window. Only one operator should push migrations.
3. Confirm PR #42's head is still the reviewed commit above. If it moved, rerun all CI and review the changed migrations.
4. Confirm the remote migration history still matches the last verified 16-version history through `20261210083717_harden_timetable_admin_rpcs`. Stop on drift or any unexpected migration.
5. Take a database backup and confirm that the owner knows how to restore it. Include schema, data, and role information as appropriate; separately record that Storage object bytes, Auth provider settings, Edge Functions, and other project settings may require separate backup/configuration steps.
6. Review the exact two candidate migration files in Section 5. Do not use an unreviewed local directory or another branch.
7. Confirm FUADSI has approved:
   - Its official institution display name and `fuadsi` slug.
   - Whether uppercase(trimmed) is the correct matric-number normalization rule. It is provisional in the candidate migration.
   - The authoritative source and accountable reviewer for matric verification. A student's own declaration or email confirmation is not evidence of matric ownership.
8. Confirm the application release version will not expose protected academic data before a student's matric status is verified.

**Backup note:** use Supabase's current Backup and Restore guide and the project's supported backup method. A backup is not verified until restore/recovery has been rehearsed or the owner has a documented tested restore path.

## 5. Exact candidate migration order

The last verified live migration history ended at `20261210083717_harden_timetable_admin_rpcs` (16 recorded migrations). The connected Supabase integration could not access the target project during the 11 December review, so the remote history must be re-read by the project owner before any push.

The current release candidate contains these two additive migrations after that last verified baseline:

| Order | Migration | Purpose |
|---:|---|---|
| 1 | `20261211173636_secure_reminder_dispatch_and_subscriptions.sql` | Revalidates recipient membership/cohort/course/timetable state at dispatch time, restricts dispatcher authorization, and hardens push-subscription endpoint/key/device limits. |
| 2 | `20261211175148_scope_super_admin_governance_only.sql` | Separates Super Admin governance from institution operations, restricts membership and role scope, and exposes a redacted audit summary through an invoker-secured view backed by a private AAL2-checked helper. |

Both migrations pass the isolated Supabase migration and pgTAP suite at the reviewed commit. This does not prove they are absent from or present in the live project. Before production, the owner must compare the remote history against the 16-version last-known baseline and confirm whether either candidate migration has already been applied.

Do not re-run any migration. Do not mark a migration applied manually. Do not paste SQL into the production SQL Editor. If the remote history differs from the reviewed baseline, stop and reconcile the actual schema/history before proceeding.

## 6. Post-migration database verification

After the migration push, verify all of the following before provisioning accounts:

- The remote migration history contains the 16 last-verified versions plus the two approved candidate versions, with no missing or duplicate versions. Confirm the actual remote history first; do not assume the 10 December snapshot is still current.
- All application tables remain RLS-enabled and FORCE RLS remains enabled where required.
- `anon` has no direct application-table privileges.
- `authenticated` no longer has TRUNCATE, REFERENCES, TRIGGER, or MAINTAIN on application tables, nor broad sequence privileges.
- Authenticated clients cannot directly insert, update, or delete audit records.
- Only the two approved onboarding/verification RPCs are executable as authenticated public RPCs; internal trigger-only functions are not client-callable.
- Default privileges for future `postgres`-owned application objects are restricted.
- Storage buckets `avatars`, `timetable-files`, and `keynote-attachments` remain private with their intended 5 MiB, 10 MiB, and 20 MiB limits and allowlists.
- The Supabase Security Advisor and manual grants/RLS/Storage review show no unresolved critical findings.

Do not treat a clean Security Advisor result as a substitute for checking effective grants, object ownership, RLS policies, Storage policies, and application authorization.

## 7. Supabase Auth configuration

Configure Auth in the owner-controlled dashboard only after confirming the app release URLs:

### Email/password

- Enable email/password sign-in.
- Turn **Confirm email** on. Unconfirmed email must not be treated as institution identity.
- Set the server-side minimum password length to **12 characters**, matching the candidate application requirement.
- Verify the confirmation and password-recovery email templates send users back to the intended app routes.
- Test signup, confirmation, login, generic password-recovery response, and password update end to end.

### Google OAuth

- Create/verify the Google OAuth client in the owner-controlled Google Cloud project.
- In Google Cloud's OAuth client, set the authorized redirect URI to the Supabase callback:
  `https://mcpaofxjxtardiqiajvr.supabase.co/auth/v1/callback`
- Add the Google Client ID and Client Secret to Supabase Auth's Google provider configuration. Keep the secret in Supabase's provider settings; never add it to the repository, a browser bundle, or a `NEXT_PUBLIC_*` variable.
- Configure the Supabase Auth Site URL to the selected production application URL.
- Add only exact, known application callback URLs to the Supabase Redirect URL allowlist. The student candidate callback route is `/auth/callback`; the deployed Admin callback URL must be confirmed from its actual route and hosting domain before adding it. Do not use broad production wildcards.
- Test OAuth state handling, callback exchange, redirect allowlisting, and identity linking. Do not merge accounts merely because two client-supplied email strings match.

### MFA

- Ensure TOTP MFA is available for privileged users.
- The initial Super Admin and every institution Admin must enroll and reach AAL2 before using privileged Admin/Super Admin operations.
- Test that AAL1 sessions are denied privileged mutations and AAL2 sessions succeed.
- Do not require MFA for ordinary Student accounts unless a separate product decision approves it.

Supabase Auth settings and provider secrets have not been configured by this runbook.

## 8. Institution and privileged-account bootstrap

Do this only after the six migrations have applied and the owner has approved the actual people and institution identity. Do not invent an administrator email, Auth UUID, official institution name, matric record, or roster.

### 8.1 Create the initial Super Admin Auth user

1. The owner invites or creates the named Super Admin through the Supabase Auth dashboard using the owner's verified email address.
2. The person accepts the invitation/confirms the email and signs in.
3. They enroll TOTP MFA and verify that their session reaches AAL2.
4. The owner obtains the resulting Auth user UUID from the Auth dashboard. Never use the email as the database key.

Then, using the trusted SQL Editor as the normal project database owner, bootstrap the first platform role. Replace the UUID placeholder with the verified Auth UUID:

```sql
insert into public.platform_roles (user_id, role)
values ('<VERIFIED_SUPER_ADMIN_AUTH_UUID>'::uuid, 'super_admin')
on conflict (user_id, role) do nothing;
```

The first platform role is a controlled owner bootstrap. Do not expose this operation through public registration or an application API. Verify exactly one active `super_admin` row exists for the intended Auth UUID and that no other account received the role.

### 8.2 Create FUADSI and Computer Science

Use the institution's owner-approved official display name. Do not guess its legal name. First check whether the slug already exists:

```sql
select id, name, slug, country_code, status
from public.institutions
where slug = 'fuadsi';
```

If no row exists, insert the approved institution:

```sql
insert into public.institutions (name, slug, country_code, status)
values ('<FUADSI_APPROVED_DISPLAY_NAME>', 'fuadsi', 'NG', 'active')
returning id, name, slug;
```

Capture the returned institution UUID. Check whether the Computer Science department already exists under that institution. If not, create it:

```sql
insert into public.departments (institution_id, name, code, status)
values ('<FUADSI_INSTITUTION_UUID>'::uuid, 'Computer Science', NULL, 'active')
returning id, institution_id, name;
```

Capture the department UUID. The example leaves the department code NULL; replace NULL only if FUADSI has supplied an approved code.

### 8.3 Provision the institution Admin separately

The Admin must first exist as a confirmed Supabase Auth user. Use the exact owner-approved person and Auth UUID. Then create only the institution-scoped Admin membership:

```sql
insert into public.institution_memberships
  (institution_id, user_id, department_id, role, status)
values
  (
    '<FUADSI_INSTITUTION_UUID>'::uuid,
    '<CONFIRMED_ADMIN_AUTH_UUID>'::uuid,
    '<COMPUTER_SCIENCE_DEPARTMENT_UUID>'::uuid,
    'admin',
    'active'
  );
```

If that Admin is not assigned to Computer Science, use NULL for `department_id`. Do not give this user the platform `super_admin` role. The Admin must enroll MFA and reach AAL2 before privileged operations.

The Super Admin and institution Admin are distinct authorization concepts. Provision only the people explicitly approved by the project owner.

### 8.4 Verify bootstrap

Run read-only checks and confirm:

- Exactly one intended FUADSI institution exists with active status.
- The Computer Science department belongs to that institution.
- The intended Super Admin Auth UUID has an active `platform_roles.super_admin` row.
- The intended Admin has exactly one active `admin` membership in the FUADSI institution.
- No student or Course Representative membership was fabricated.
- No matric number was marked verified during bootstrap.
- Audit and RLS behaviour remains correct.

Do not create courses, classes, enrollments, student memberships, or matric verification records until the institution supplies approved source data and an accountable owner.

## 9. Application environment configuration

Only after institution provisioning succeeds, the application deploy owner should set:

**Student app**
- `NEXT_PUBLIC_SUPABASE_URL=https://mcpaofxjxtardiqiajvr.supabase.co`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=<current publishable key>`
- `NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID=<FUADSI institution UUID>`

**Admin app**
- `NEXT_PUBLIC_SUPABASE_URL=https://mcpaofxjxtardiqiajvr.supabase.co`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY=<current publishable key>`
- `CLASS_CLOCK_PILOT_INSTITUTION_ID=<FUADSI institution UUID>`
- `CLASS_CLOCK_PILOT_DEPARTMENT_ID=<Computer Science department UUID>`

The publishable key is public by design. Never use a Supabase secret key or legacy `service_role` key in a browser-facing variable, source file, build artifact, or client-side request. Keep the Admin pilot IDs server-side. The repository's current engineering rules prohibit this runbook from operating Vercel; the authorized deploy owner must configure the hosting environment separately.

## 10. Controlled end-to-end verification

Use dedicated test accounts and synthetic test records. Do not test with real student records until the institution approves the data and process.

1. Email signup with no matric number: account creation and email confirmation work; academic data remains blocked.
2. Email signup with a matric number: it remains pending; student cannot self-verify or access protected academic data.
3. Google signup: callback works and creates one Auth identity/profile; test verified identity linking without duplicate accounts.
4. Student onboarding calls the trusted registration RPC only after email confirmation.
5. AAL1 Admin cannot verify matric or perform privileged operations; AAL2 Admin can only review students within the assigned institution.
6. Self-verification, cross-institution verification, duplicate matric, forged role, and client-side verification metadata are denied.
7. A student with pending/rejected/unprovided matric cannot access courses, classes, enrollment, timetable, attendance, exams, or protected academic records.
8. A verified test student can access only the records permitted by their active institution membership and exact class enrollment.
9. Course Representative reads are limited to explicitly assigned active classes; revocation and suspension remove access; assignment deletion remains denied.
10. Storage denies anonymous access and cross-institution/cross-class reads; Admin writes require AAL2 and valid object paths.
11. Student workspace changes persist to Supabase across a fresh browser session/device, not only browser local storage.
12. Password recovery, session refresh, sign-out, account suspension, and stale-session denial work as expected.

Do not declare production launch while the FUADSI matric source and review process are unresolved. Basic account creation can be tested, but protected academic access must remain closed.

## 11. Reminders and Edge Functions

The reminder dispatcher is not part of the Student login flow. Before enabling scheduled delivery:

- Review the deployed function source and its authentication/authorization model.
- Configure only the required secrets through Supabase's function secrets mechanism.
- Use a least-privilege scheduler credential; do not put service-role or secret keys in the browser.
- Confirm the function is deployed, schedule is configured, retries are bounded, duplicate delivery is prevented, and logs contain no secrets or unnecessary student data.
- Run a synthetic reminder delivery test and verify the resulting notification state.

No reminder scheduling or production function secret is configured by this runbook.

## 12. Go / no-go checklist

A release is **GO** only when all are true:

- [ ] Exact candidate commit reviewed and all CI checks green.
- [ ] Remote migration history matches the 16-version last-verified history plus the two approved candidate migrations, with no drift or duplicates.
- [ ] Backup/restore path documented and verified.
- [ ] Production grants, RLS, Storage, and Supabase advisors manually rechecked.
- [ ] FUADSI name, slug, matric normalization and verification evidence process approved.
- [ ] Email confirmation, 12-character password minimum, Google OAuth, exact redirects and recovery flow tested.
- [ ] Super Admin and institution Admin provisioned from real owner-approved identities; privileged users reach AAL2.
- [ ] Student and Admin environment variables set by the authorized deploy owner.
- [ ] Synthetic end-to-end isolation and cloud persistence tests pass.
- [ ] Reminder workflow is either explicitly disabled or separately configured and tested.
- [ ] Gideon approves the exact project reference, commit SHA, and six migration filenames before production writes.

Any unchecked item means **NO-GO** for production launch. No merge to `main`, production migration, Auth setting change, account bootstrap, or deployment is implied by this document.

## References

- Supabase [Deploy database migrations](https://supabase.com/docs/guides/deployment/database-migrations)
- Supabase [Backup and Restore using the CLI](https://supabase.com/docs/guides/platform/migrating-within-supabase/backup-restore)
- Supabase [Password-based Auth](https://supabase.com/docs/guides/auth/passwords)
- Supabase [Redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls)
- Supabase [Email templates](https://supabase.com/docs/guides/auth/auth-email-templates)
- Supabase [Can't change the default privileges of supabase_admin](https://supabase.com/kb/troubleshooting/cant-change-the-default-privileges-of-supabase_admin-in-the-public-schema-448af9)
- Supabase [Postgres roles](https://supabase.com/docs/guides/database/postgres/roles)
