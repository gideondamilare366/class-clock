# Feature report — Exams, focus timer and habits

**Branch:** `feat/class-clock-study-tools`  
**Status:** Implemented in draft PR #13; ESLint, TypeScript, unit tests and production build passed on commit `16eea6a`. Dependency security audit remains a release gate.  
**Design reference:** ClassTrack's exam countdown, focus timer and habit tracker  
**Persistence:** Browser-local prototype storage only

## Delivered

### Exams and tests
- Add an assessment linked to a course with title, local date/time, optional venue and notes.
- Reject duplicate exams with the same course, title and start time.
- Show countdown labels: Today, Tomorrow, In N days and Completed.
- Mark an exam earlier today as completed, not upcoming.
- Sort future exams first and past exams afterward.
- Remove an exam from the student's calendar.

### Focus timer
- Focus and break modes.
- Configurable focus durations: 15, 25, 45 or 50 minutes.
- Configurable break durations: 5, 10 or 15 minutes.
- Start, pause and reset controls.
- Completed focus-session count.
- Timer remains mounted while the student navigates between workspace sections.
- Remaining time is recalculated from an end timestamp when the browser resumes, reducing timer drift after background throttling.

### Habit tracker
- Create and remove student-selected habits.
- Mark a habit complete or incomplete for the current local date.
- Show daily completion count and current streak.
- Keep yesterday's streak alive until the current day ends.
- Prevent duplicate habit names.

### Admin build and dependency repair
- Fixed the Admin production build failure by declaring `@tailwindcss/postcss` in the Admin app and adding its own PostCSS config.
- Generated and committed an Admin-specific package lockfile.
- Updated Admin CI to use `npm ci` and run a high-severity dependency audit.

### Admin opportunity moderation foundation
- Added an Opportunities destination to the Institution Admin navigation.
- Defined the moderation/publishing responsibility and privacy boundary in the Admin section preview.
- This is a design/architecture placeholder only: no live records, publish actions, Supabase writes or role checks are enabled because Admin authentication and data access are not yet implemented.

### Safe local-data migration
- Workspace storage is now v3.
- Existing v2 attendance data and v1 course/timetable/task data are preserved during migration.
- Invalid exams, habit completion dates and malformed data are rejected safely.
- Legacy keys are removed after a successful v3 write.

## Files changed

- `src/features/workspace/types.ts`
- `src/features/workspace/lib/workspace-storage.ts`
- `src/features/workspace/lib/workspace-storage.test.ts`
- `src/features/workspace/lib/exams.ts`
- `src/features/workspace/lib/exams.test.ts`
- `src/features/workspace/lib/habits.ts`
- `src/features/workspace/lib/habits.test.ts`
- `src/features/workspace/components/student-workspace.tsx`
- `src/app/globals.css`
- `docs/CLASS_TRACK_FEATURE_SCOPE.md`

## Known limitations

- Exams and habits remain local to the current browser profile; they do not sync across accounts/devices.
- Exam reminders and push notifications are not connected yet. The live Supabase scheduler is not configured.
- The focus timer is not a guaranteed background alarm and does not survive closing the app.
- Habit reminders, reports and calendar integrations are not implemented yet.
- Admin opportunity moderation is currently a preview route only; no live publishing or data actions are enabled.
- Admin cannot publish or manage student exams/habits.
- Notes, flashcards, expenses and student opportunities remain in the approved roadmap.
- No grade/GPA calculator or AI study assistant has been added.

## Security review

- Supabase project security advisor returned a completed check with no findings at the time of review. This is not a substitute for reviewing application code, policies, Edge Functions and deployment configuration.
- New exam and habit records are stored in browser localStorage only. Do not store sensitive student records there; data is not yet account-bound or synchronized.
- No service-role key or privileged Supabase credential was added to browser code.
- Vitest was upgraded to 5.1.2 to address the identified vulnerable transitive packages. Await the next `npm audit --audit-level=high` result before considering the issue closed.
- A root package lockfile is committed and CI now uses `npm ci`; the next complete CI run must verify the lockfile and dependency audit together.
- Live Supabase review: the `dispatch-reminders` Edge Function is ACTIVE and reports `verify_jwt: true`; the project security advisor completed with no findings at review time. Keep this gateway JWT verification enabled. The function's decoded role check is only an additional role gate, not a substitute for signature verification.

## Verification status

The latest Student App CI run passed ESLint, TypeScript, Vitest and production build on commit `16eea6a`. A dedicated `npm audit --audit-level=high` gate has now been added to CI and is pending its first result. The dependency audit identified the findings in the development test toolchain: `@vitest/mocker` (moderate) and `tinypool` (critical, two advisories), both pulled in by Vitest 3.2.x. Vitest has been pinned to 5.1.2 to move beyond the affected ranges; the next CI audit must confirm the remediation. A root `package-lock.json` has now been generated and committed. Student CI has been switched to `npm ci` so it installs the exact reviewed dependency graph. The repository currently has no committed root package lockfile, so dependency resolution is not yet reproducible. Physical-device testing remains required for mobile layout and timer behaviour.
