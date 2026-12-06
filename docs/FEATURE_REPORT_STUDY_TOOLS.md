# Feature report — Exams, focus timer and habits

**Branch:** `feat/class-clock-study-tools`  
**Status:** Implemented in the feature branch; awaiting final CI and PR review  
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
- Admin cannot publish or manage student exams/habits.
- Notes, flashcards, expenses and student opportunities remain in the approved roadmap.
- No grade/GPA calculator or AI study assistant has been added.

## Verification status

The feature is not complete for release until the latest Student App CI run passes ESLint, TypeScript, Vitest and production build, and the pull request passes review. Physical-device testing remains required for mobile layout and timer behaviour.
