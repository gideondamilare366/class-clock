# Migration Readiness Review

**Target project:** `mcpaofxjxtardiqiajvr` (Gideon's Supabase project, eu-west-2).
**Branch:** `feat/class-clock-rbac`.
**Candidate migration:** `supabase/migrations/20261206150000_scope_course_representatives_and_cloud_workspace.sql`.
**Status:** Reviewed; isolated CI dry-run passed; production application NOT approved or performed.

## 1. Live migration history and ordering

A read-only query of the target project's `supabase_migrations.schema_migrations` and the Supabase migration listing returned exactly these six versions, in order:

1. `20261205204440_initial_class_clock_schema`
2. `20261205204549_harden_rls_and_enable_realtime`
3. `20261205204716_tighten_student_owned_writes`
4. `20261205204759_index_foreign_keys_and_split_write_policies`
5. `20261205204912_link_notifications_to_reminders`
6. `20261205204921_enforce_unique_reminder_notification`

The branch's six historical migration filenames use those same versions. The candidate migration is version `20261206150000`, which sorts after the six recorded versions. It is not present in the live migration history. No migration was applied during this review.

The existing PR's isolated GitHub Actions database job initialized a disposable Supabase stack, started the local database, applied the repository migrations, ran `supabase test db`, and stopped the stack. The job completed successfully on PR head `709ee2b92cea6f0f4de23d500fad4c86efbf12db` (run 47666468626). The pgTAP file declares `plan(26)`; the job success is evidence that this migration sequence and current 26-assertion suite passed in that isolated CI environment. This is not a production dry-run and does not prove production compatibility or zero-downtime behavior.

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

> **Approval required: apply one reviewed database migration to the correct production project**
>
> Target: Gideon's Class Clock Supabase project, reference `mcpaofxjxtardiqiajvr`, region `eu-west-2`.
>
> Exact migration: `supabase/migrations/20261206150000_scope_course_representatives_and_cloud_workspace.sql`.
>
> Expected prior migration head: `20261205204921_enforce_unique_reminder_notification`.
>
> Candidate code head at review: `709ee2b92cea6f0f4de23d500fad4c86efbf12db` on `feat/class-clock-rbac`.
>
> Isolated CI evidence: GitHub Actions run [47666468626](https://github.com/gideondamilare366/class-clock/actions/runs/47666468626), including migration application and the current 26-assertion pgTAP suite.
>
> Requested action: authorize applying **only** the exact migration named above to the exact project reference above, after the owner has reviewed the migration diff, the outstanding Storage-policy/grant findings, backup/restore readiness and rollback plan.
>
> Exclusions: no other migrations, no real student imports, no account creation, no claim-code delivery, no seed data, no production secrets, no Vercel operations, and no merge to `main`.
>
> **Current decision: NOT APPROVED. No live migration has been applied.**

## 6. Additional pending authentication migration

A subsequent feature-branch migration, `20261206160000_roster_claim_authentication.sql`, has now been added after the Course Representative/workspace migration. It introduces the student roster, one-time claim-code digest store, claim reservations, rate-limit buckets, Admin AAL2 policies and claim lifecycle functions. It is not in the live migration history and has not been applied to any production database. Its isolated pgTAP verification is pending. It is **not included** in the approval request in section 5. It requires a separate review, rollback plan and exact approval request after its CI tests pass. Do not interpret approval of the first candidate migration as approval of this second migration.

## 7. Release recommendation

Do not apply either candidate migration yet. The first migration passed isolated CI at the recorded 26-assertion baseline; the second authentication migration is pending isolated CI. The broader release gate remains open because Storage Course Representative scoping, least-privilege grants, comprehensive table-by-table adversarial tests, complete audit coverage, and the authentication UI/session integration are not complete. Each migration must be reviewed separately; approval must name the exact file(s), target project and commit.
