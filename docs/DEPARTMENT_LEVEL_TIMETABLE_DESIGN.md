# Department and Level Timetable Provisioning

**Status:** Feature branch implementation in progress; isolated database and application verification must pass before merge.  
**Initial rollout:** Computer Science only.  
**Academic session:** 2026/2027 first semester, once the institution's session record is provisioned.

## Product behaviour

1. A student signs in and completes institution membership onboarding.
2. The student selects their department from active departments belonging to their institution.
3. The student submits their matric number for institution review.
4. An AAL2 institution Admin verifies the matric number against an approved source and assigns the student's academic level. A student cannot set or change their own level.
5. An Admin creates a timetable draft for one institution, department and academic session. Every class entry includes its level, course code/title, weekday, start/end time and optional venue/lecturer.
6. The database rejects overlapping bookings for the same named venue. Same-level time overlaps are preserved as review warnings because the official timetable may schedule different student groups concurrently.
7. An authorized Admin records department confirmation for each draft containing same-level overlaps. The confirmation is audit logged and automatically invalidated if any draft entry changes.
8. An authorized Admin reviews and publishes the draft. Drafts are not visible to students.
8. The student application reads published entries through RLS. The database only returns entries matching the student's verified institution membership, department, assigned level and current academic session.

## Data model

- institution_memberships.department_id: student-selected department, constrained to the student's institution.
- institution_memberships.academic_level: assigned by an institution Admin during matric verification; accepted values are 100, 200, 300, 400, 500, 600.
- classes.academic_level: the cohort level for a course class in a specific academic session.
- Existing timetables and timetable_entries: retained as the canonical published schedule model.

No parallel timetable tables or student-side course copies are introduced.

## Authorization

- Students may select their department only before matric verification.
- Students cannot set or change academic_level.
- Admin verification and cohort assignment are one database transaction, require AAL2, are institution-scoped and audit logged.
- Timetable draft creation and publication use invoker-rights database functions and the existing Admin RLS boundary. No service-role key is used by the frontend.
- Draft creation, publication, replacement archival and department confirmation of same-level overlaps are recorded by a private database trigger in the append-only audit log. The trigger function is not executable by authenticated clients.
- A timetable with same-level overlaps cannot be published until an AAL2 Admin records a 10–500 character department confirmation note. Any later timetable-entry insert, update or delete clears that confirmation.
- Student reads are filtered at PostgreSQL RLS, not merely hidden in the UI.
- The class/course/timetable policies replace the previous broad member-read policies so one level cannot read another level's schedule.
- The timetable API verifies the authenticated user and sends private, no-store responses.

## Current UI scope and known limits

- Admin Panel: structured draft builder plus bounded CSV bulk import (maximum 200 rows / 96 KB), entry-by-entry review, overlap warnings, recorded department confirmation and explicit publish action. The CSV parser validates required columns, levels, weekdays, time ranges and row limits before populating the draft.
- Student Panel: the existing Timetable section renders the published departmental timetable instead of asking students to manually add every official class.
- Student onboarding and the Admin timetable builder list active departments only. For the initial rollout, keep Computer Science active and leave other departments archived; activating a department later is the explicit expansion control. The level remains pending until an Admin verifies matric identity and assigns it.
- The Admin builder supports structured timetable drafts, a complete-row CSV import, and a two-source matcher. The matcher takes a department course catalogue (course_code, course_title, academic_level, optional explicit schedule_code alias) and an institution master timetable (course_code, day, time, venue), then exact-matches codes and assigns each slot to the level in the department catalogue. Unmatched course codes and unrelated master timetable rows are reported. No fuzzy matching is used. It does not extract course rows from PDF files or perform OCR. All imports remain drafts until reviewed and published.
- No Computer Science course catalogue or timetable rows are seeded. The course-code list and exact approved mapping are still required.
- Source reconciliation is a release blocker: the supplied 200-level departmental timetable image places COS 201 on Monday 12:00–1:00 pm, while the approved university master timetable PDF (page 1) places COS 201 on Monday 10:00–11:00 am. Do not silently choose either time. The master timetable also lists ENT 211 and FUADSI CSC 111 in the same Tuesday 8:00–9:00 am slot; confirm the applicable group before publishing a student schedule.
- The database now denies student timetable reads for archived departments, even if an old membership or timetable row still references one.
- The student root route remains in its existing preview mode until the separate authentication integration is completed. The timetable endpoint itself requires an authenticated Supabase user.

## Migration and verification boundary

Migration: supabase/migrations/20261207130000_department_level_timetable_provisioning.sql

Tests: supabase/tests/department_level_timetable.test.sql

The migration is committed only to the feature branch. It has not been applied to the connected Supabase production project. The pgTAP test file has not been executed against an isolated database in this session. Do not publish the timetable or enable student access until the migration has been reviewed, applied through the approved migration workflow, and the RLS tests pass.

## Release acceptance criteria

- [ ] Migration applies cleanly after the existing migrations on a fresh isolated database.
- [ ] Archived departments return no student classes, courses or timetable entries.
- [ ] Admin can inspect every timetable entry in a review view before publishing.
- [ ] CSV importer rejects malformed, oversized, unsupported or room-conflicting input before draft creation.
- [ ] Same-level overlaps remain visible, require an audit-logged department confirmation before publication, and show a warning to affected students.
- [ ] Any timetable-entry mutation invalidates the previous overlap confirmation.
- [ ] 100 Level cannot read 200 Level classes, courses or timetable entries, and vice versa.
- [ ] Unverified, suspended and unassigned students receive no academic timetable data.
- [ ] Department selection cannot change a verified student's cohort.
- [ ] Only AAL2 Admins can assign a level, create drafts or publish schedules.
- [ ] Draft entries remain invisible to students.
- [ ] Cohort and venue overlap validation passes both API and database tests.
- [ ] Student UI handles missing membership, department selection, pending verification, pending level assignment, empty timetable, loading and error states.
- [ ] Both affected applications pass lint, typecheck and production build.
- [ ] Product owner reviews the Computer Science course mapping before publication.
