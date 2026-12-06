# Migration Readiness Review

**Target project:** `mcpaofxjxtardiqiajvr` (Gideon's Supabase project, eu-west-2).
**Branch:** `feat/class-clock-rbac`.
**Candidate migrations:** the four files currently on `feat/class-clock-rbac` are under redesign; the roster-first authentication migrations are not approved.
**Status:** Current-head CI at `baef5ad689c96ff0cd72b13a839b94a1d1676d8e` reports all six GitHub checks successful, including isolated migrations/pgTAP and Deno checks. This validates the existing roster-first implementation only; it does not validate the newly approved email-first design. Production application is NOT approved or performed.

## 1. Live migration history and ordering

A read-only query of the target project's `supabase_migrations.schema_migrations` and the Supabase migration listing returned exactly these six versions, in order:

1. `20261205204440_initial_class_clock_schema`
2. `20261205204549_harden_rls_and_enable_realtime`
3. `20261205204716_tighten_student_owned_writes`
4. `20261205204759_index_foreign_keys_and_split_write_policies`
5. `20261205204912_link_notifications_to_reminders`
6. `20261205204921_enforce_unique_reminder_notification`

The branch's six historical migration filenames use those same versions. The candidate migration is version `20261206150000`, which sorts after the six recorded versions. It is not present in the live migration history. No migration was applied during this review.

An earlier isolated CI job initialized a disposable Supabase stack, applied the six baseline migrations and first candidate migration, and passed the original 26-assertion pgTAP suite on an earlier branch head. A later expanded run applied candidate migrations through `20261206180000` successfully but failed in pgTAP because new assertions had malformed dollar quoting and a stale expected roster-fixture count. Those test defects have been corrected and the suite expanded to 81 declared assertions. A fresh current-head isolated run has now completed successfully on commit `baef5ad689c96ff0cd72b13a839b94a1d1676d8e` according to the six GitHub check runs. The passing database check applies and tests the current candidate migrations in an isolated CI stack. It is not a production dry-run and does not prove production compatibility or zero-downtime behavior.

## 2. Read-only production baseline

- Project status was healthy when inspected.
- Six migrations are recorded; candidate version `20261206150000` is absent.
- 17 public application tables were found; every one has both RLS and FORCE RLS enabled.
- Three Storage buckets exist and are private: `avatars`, `keynote-attachments`, and `timetable-files`.
- Storage object policies exist for owner-scoped avatars and institution-folder-scoped timetable/keynote files.
- Private helper functions use `SECURITY DEFINER` with an empty search path; their execute grants were inspected.
- No production writes were performed.

Important review findings, not automatic approval:
- The connected project has no rows in the previously inspected application tables, but this does not replace policy tests.
- Default table grants are broad for `anon` and `authenticated`; RLS currently supplies the effective row boundary. A least-privilege grant review should remove unnecessary anonymous and authenticated SQL privileges in a separately tested migration rather than relying on default grants indefinitely.
- Existing Storage read policies for timetable and keynote files are institution-member scoped. They must be reconciled with the narrower Course Representative class assignment model; table RLS alone does not prove Storage isolation.
- The current 26 pgTAP assertions do not constitute the requested full adversarial suite across every table, Storage policy, privileged function grant, authentication abuse case and all roles.
- The candidate migration adds assignment/workspace tables and replaces course/class/timetable/keynote read policies. It does not itself implement matric roster/claim authentication or Admin audit logging for every privileged mutation.

## 3. Candidate migration effects

The candidate migration:
- Creates `course_rep_assignments` with institution-safe foreign keys, active-assignment uniqueness, assignment provenance and timestamped revocation.
- Creates owner-scoped `student_workspace_data` with object/size constraints.
- Adds private authorization helper functions with fixed empty search paths and explicit execute grants.
- Enables and forces RLS on the two new tables and defines their policies.
- Removes authenticated DELETE privilege from Course Representative assignment history.
- Adds a trigger preventing assignment identity changes and destructive deletion.
- Narrows Student and Course Representative reads for courses, classes, timetables, timetable entries and keynotes.
- Adds a trigger preventing ordinary Admin self-membership changes and identity/scope takeover.

The migration does not create institution rows, departments, classes, real students, Auth accounts, claim codes, secrets or push subscriptions.

## 4. Rollback notes

Do not improvise a rollback against production. The migration is additive in its new tables but replaces existing SELECT policies and adds functions/triggers/grants. A reviewed rollback script must be prepared and tested against the same isolated schema before any production execution.

If the migration has been applied but no rows have been written to either new table:
1. Recreate the original SELECT policies from the six historical migrations for courses, classes, timetables, timetable entries and keynotes.
2. Drop the new policies from `course_rep_assignments` and `student_workspace_data`.
3. Drop the assignment and membership guard triggers and their trigger functions.
4. Drop the four new private helper functions introduced by this migration.
5. Drop the two new tables and their indexes/constraints.
6. Restore the prior grants on any objects changed by the migration.
7. Verify policy definitions, grants, helper execute privileges, table RLS/force-RLS state, Storage policies and application smoke tests.

If either new table contains data, do NOT use the destructive rollback above. First export and reconcile assignment history and student workspace data, confirm retention requirements, and prefer a forward-fix migration. Dropping student workspace snapshots or assignment audit history is a data-loss event and requires a separate explicit owner decision.

A migration rollback is not guaranteed to reverse side effects in Auth, Storage, Realtime or application clients. Use a database backup/restore plan appropriate to the project's plan and verify restore feasibility before any production change. No backup operation was performed as part of this review.

## 5. Production approval request (prepared, not submitted)

> **Approval required: apply the four reviewed Class Clock pilot migrations to the correct production project only after all current-head checks pass.**
>
> Target: Gideon's Class Clock Supabase project, reference `mcpaofxjxtardiqiajvr`, region `eu-west-2`.
>
> Exact migration sequence, in order:
> 1. `supabase/migrations/20261206150000_scope_course_representatives_and_cloud_workspace.sql`
> 2. `supabase/migrations/20261206160000_roster_claim_authentication.sql`
> 3. `supabase/migrations/20261206170000_require_mfa_for_privileged_rls.sql`
> 4. `supabase/migrations/20261206180000_block_student_data_until_password_reset.sql`
>
> Expected prior live migration head: `20261205204921_enforce_unique_reminder_notification`.
>
> Candidate branch: `feat/class-clock-rbac`. The exact commit must be refreshed in this request immediately before approval; the current progress report records the latest reviewed code head.
>
> Requested action: authorize applying **only these four files, in this exact order**, to the named project after the owner has reviewed the migration diff, the complete current-head isolated migration/81-assertion pgTAP run, all Student/Admin quality checks, Storage-policy/grant findings, backup/restore readiness and rollback plan.
>
> Exclusions: no other project, no real student imports, no Auth account creation, no claim-code delivery, no seed data, no production secret creation/change, no Vercel operations, no deployment and no merge to `main`.
>
> **Current decision: NOT READY FOR APPROVAL. No live migration has been applied.**

## 6. Authentication and MFA migrations

The second candidate migration creates the roster-first claim/login schema and functions. The third requires AAL2 in privileged Admin/Super Admin RLS helpers while preserving Super Admin and adding self-only role visibility for MFA enrollment. The fourth blocks Student data access while an Admin-assisted password reset is pending. All are ordered after the Course Representative/workspace migration. They must be reviewed and applied as a sequence only after the owner approves the exact files and commit.

## 7. Release recommendation

Do not apply any candidate migration yet. The earlier isolated run proved the SQL migrations could be applied in a disposable database, but the expanded pgTAP suite did not pass on that run. The test defects have been corrected and the current suite now declares 81 assertions; the fresh current-head run remains pending. Storage object isolation, least-privilege grants, exhaustive table-by-table adversarial tests and real Auth integration are still release gates. Approval must name all four files, the exact target project and the exact branch commit.

## 8. Expanded candidate migration set — 6 December 2026

The complete candidate sequence after the six baseline migrations is now:

1. `20261206150000_scope_course_representatives_and_cloud_workspace.sql`
2. `20261206160000_roster_claim_authentication.sql`
3. `20261206170000_require_mfa_for_privileged_rls.sql`
4. `20261206180000_block_student_data_until_password_reset.sql`

The first three were applied successfully in the isolated Supabase CI database on an earlier commit. That run's pgTAP stage failed because the test file had malformed single-dollar quoting and an expected roster-fixture count was stale. Both test defects have since been corrected. The fourth migration was added after that run. A complete current-head isolated migration + pgTAP rerun is still required. No candidate migration has been applied to the live project.

### Rollback notes by migration

- **20261206150000:** Drop only newly introduced Course Representative/workspace policies, triggers, helper functions, indexes and tables, in dependency order. Restore any replaced helper definitions from the baseline migration. If real assignment or workspace rows have been created, export them before rollback; dropping the new tables would destroy those rows. Do not drop or recreate existing institution, department, class, course, membership or Super Admin objects.
- **20261206160000:** Revoke the new RPC grants, drop the claim/login/rate-limit RPCs and triggers, then drop claim reservation, claim digest, rate-limit and roster tables in dependency order. This would destroy roster import and claim audit context. If any Auth users have been created, first perform a separately approved account-reconciliation process; never blindly delete Auth users or roster rows as part of rollback.
- **20261206170000:** Restore the prior `private.is_super_admin`, `private.is_institution_admin`, `private.is_institution_admin_text` and `private.can_view_profile` function definitions from the baseline migration, then drop only `platform_roles_read_self_for_mfa`. Reverting this migration removes the database-level AAL2 requirement and must not be done while privileged accounts are in use.
- **20261206180000:** Restore the pre-reset versions of `private.is_institution_member`, `private.is_institution_member_text`, `private.is_enrolled_in_class` and `private.can_use_student_workspace` from their original migrations. Keep the roster reset flags and audit events unless a separately approved data-retention decision says otherwise. Removing the RLS lockout before all reset-required accounts are resolved would be unsafe.

Rollback is not a routine down-migration. It requires a database snapshot, a reviewed dependency order, a reconciliation plan for Auth users and audit records, and explicit approval. Do not apply a rollback to live without the same owner approval gate as a forward migration.

### Exact live-apply approval request (prepared, not submitted)

> **Approval required: apply the Class Clock pilot schema to Gideon's existing Supabase project only.**
>
> Target: project `mcpaofxjxtardiqiajvr`, region `eu-west-2`.
>
> Candidate files, in this exact order:
> 1. `supabase/migrations/20261206150000_scope_course_representatives_and_cloud_workspace.sql`
> 2. `supabase/migrations/20261206160000_roster_claim_authentication.sql`
> 3. `supabase/migrations/20261206170000_require_mfa_for_privileged_rls.sql`
> 4. `supabase/migrations/20261206180000_block_student_data_until_password_reset.sql`
>
> Requested operation: apply these four migrations in order to the named project, and no other project. This request is valid only after the exact current branch commit is recorded, all Student/Admin lint, typecheck, build, Vitest, dependency-audit and frontend-secret-scan checks pass, the complete isolated Supabase migration and pgTAP run passes, and the owner has reviewed the SQL and rollback notes.
>
> Explicit exclusions: no real roster import, no Auth user creation, no claim-code delivery, no production secret creation/change, no Vercel action, no deployment and no merge to `main`.
>
> **Current status: not ready for approval.** The current candidate authentication migrations do not match the approved email-first design. Passing CI does not authorize live application. No live database operation has been performed.



## 10. Owner-approved authentication change — 6 December 2026

The product owner has superseded the roster-first, claim-code-only authentication direction. The approved initial experience is email/password and Google sign-in. Matric number is collected as an optional institution-scoped identifier, never required to create or sign in to the initial Auth account. If supplied, it remains pending verification until an authorized institutional process confirms ownership. Pending/unprovided matric identity cannot access protected academic data.

The permanent identity is `auth.users.id`. The existing `institution_memberships.matric_number` is nullable and already has an institution-scoped unique constraint. The migration design must add server-controlled verification metadata and safe verification/audit operations without weakening existing role, institution, RLS, or Super Admin boundaries.

### Candidate migration disposition

- `20261206150000_scope_course_representatives_and_cloud_workspace.sql`: separate RBAC/workspace candidate. Keep under review; its Storage/grant and full adversarial review gates remain.
- `20261206160000_roster_claim_authentication.sql`: **not approved as written**. It creates roster-first claims, opaque internal email aliases, and matric-number login. Revise/replace before production.
- `20261206170000_require_mfa_for_privileged_rls.sql`: MFA/RLS candidate; keep under separate review. Confirm compatibility with the revised membership verification schema and retain Super Admin scope.
- `20261206180000_block_student_data_until_password_reset.sql`: **not approved as written** because it depends on `student_roster`. Rework its lockout checks against the approved account/membership model or remove it if no longer needed.

No candidate migration has been applied to Gideon's live project. The existing branch's green CI is evidence only for the old candidate implementation. The email-first schema, UI, Google OAuth callback, identity linking, and revised pgTAP tests have not yet been implemented or tested.

### Live migration account boundary

The connected Supabase integration previously identified in this workspace belongs to the product owner's personal account, not Gideon's Class Clock project. Do not run `db push`, migration repair, SQL writes, or project configuration changes through that connection. The target project must be explicitly connected using Gideon's project-scoped access and re-verified by project reference before any live operation. Until then, work only in GitHub and isolated CI/local Supabase.

### Approval gate

Before live application, record the exact branch commit, confirm the target project's current migration history and backup/restore readiness, review the complete SQL diff and rollback/forward-repair plan, and pass current-head Student/Admin/Edge Function/database tests. Approval must name the exact project and migration files. No merge, production secret change, account creation, roster import, or deployment is included.


## 11. Live read-only security findings and new privilege migration

Read-only inspection of the connected target project on 6 December 2026 confirmed:
- Project reference and region match the documented Gideon target; status is `ACTIVE_HEALTHY`.
- The live migration history contains exactly the six baseline migrations in section 1. None of the candidate migrations is applied.
- All 17 public application tables have both RLS and FORCE RLS enabled; all inspected application tables currently contain zero rows.
- The three Storage buckets (`avatars`, `keynote-attachments`, `timetable-files`) are private.
- The only active Edge Function listed is the existing `dispatch-reminders`; it was not changed.
- Supabase's current security issue check returned no reported findings. This does not supersede manual privilege review.

### Finding: excessive runtime table privileges

The live database currently grants both `anon` and `authenticated` `TRUNCATE`, `REFERENCES`, and `TRIGGER` on all 17 public application tables. The `anon` role also has broad direct table privileges despite all application RLS policies being scoped to `authenticated`. RLS does not protect `TRUNCATE` in the same way it protects row-level DML.

The inspected default ACLs for both `postgres` and `supabase_admin` also grant broad table, sequence, and function privileges to `anon` and `authenticated` for future objects created in `public`.

A new candidate migration has been added:
- `supabase/migrations/20261206190000_restrict_runtime_default_privileges.sql`
- `supabase/tests/runtime_privileges.test.sql` (10 pgTAP assertions)

The migration removes direct anonymous privileges from existing public tables, removes non-row privileges from authenticated users, removes current runtime sequence privileges, and removes broad default grants for future public tables/sequences/functions created by the actual application migration owner, `postgres`. It preserves existing authenticated row-operation grants needed by RLS-protected application flows. All current application tables are owned by `postgres`. The separate `supabase_admin` default ACL remains unchanged because the migration role is not a member of `supabase_admin`; application migrations must continue to run as `postgres`, and app tables must not be created under `supabase_admin`. This candidate passed the isolated Supabase migration and pgTAP workflow on commit `01398e3afc7ae2c9808cb38e48517ee7c217d81c`. The full sequence of six baseline plus five candidate migrations applied successfully in CI; the 32 RBAC, 49 legacy roster/authentication, and 10 runtime-privilege pgTAP assertions all passed (91 total). It has not been applied to production.

### Finding: Storage scope does not yet match class scope

The three buckets are private, but current timetable/keynote read policies authorize by institution membership. They do not yet enforce the explicit class assignment boundary being introduced for Course Representatives. Before launch, define and test a class-aware object path/metadata contract, then update Storage policies and add cross-class/cross-institution Storage tests. Do not assume table RLS automatically protects Storage objects.

### Required next verification

1. Run the new runtime-privilege migration and its pgTAP suite in the isolated Supabase CI stack.
2. Add explicit grants for every new public table/function in its own migration and ensure the new default-privilege policy does not break intended authenticated workflows.
3. Rework the roster-first authentication migrations to the approved email-first/Google design before treating any candidate sequence as production-ready.
4. Review and test class-aware Storage object access.
5. Rerun the complete current-head Student/Admin/Edge Function/database CI.
6. Only after those gates pass, prepare the exact live migration approval request. No production SQL writes have been performed.


## Runtime privilege migration CI result — 6 December 2026

The initial isolated CI attempt failed at the attempt to change default privileges for `supabase_admin`. The CI migration role does not have permission to change that role's defaults. The unsupported statements were removed; the candidate now changes defaults only for the migration owner (`postgres`).

At feature branch commit `32126b41a37ef2b6ca100e430ce3bf5a761a573a`, all four GitHub check runs completed successfully:
- Supabase migrations and RLS tests: passed.
- Deno type checks: passed.
- Student/Admin quality: passed.
- Additional quality job: passed.

This validates the candidate migration and test sequence in the isolated GitHub Actions Supabase stack. It does **not** prove the production project's object-owner/default-ACL setup is identical. Before production use, re-check the live grants and default ACLs after applying only with explicit approval. The migration remains unapplied to the live database.


### Default ACL limitation discovered in live metadata

A deeper read-only query of `pg_default_acl` shows that current public tables are owned by `postgres` (17/17), while both `postgres` and `supabase_admin` have default grants for future public objects. The CI migration role cannot alter `supabase_admin`'s default privileges; attempting to do so caused the first CI failure. The candidate now hardens the `postgres` migration-owner defaults, which match the owner of all existing application tables.

The `supabase_admin` default ACL remains unchanged. Therefore, schema changes must continue through the approved `postgres` migration path. Do not create application tables/functions through a workflow that executes as `supabase_admin` until its defaults have been separately reviewed and restricted by an authorized Supabase owner-level operation. This limitation is not hidden by the passing CI result.
