# Feature report — Attendance tracker

**Branch:** `feat/class-clock-core-experience`  
**Status:** Implemented in the feature branch; awaiting final CI and PR review  
**Design reference:** ClassTrack's attendance summary and attendance calculator  
**Persistence:** Browser-local prototype storage only

## Delivered

- Student can record a class occurrence as Present, Absent or Cancelled.
- Records are unique by class session and date. Re-saving an occurrence updates its status instead of counting it twice.
- Future dates and dates that do not match the class's scheduled weekday are rejected.
- Overall attendance percentage and Present/Absent/Cancelled totals are displayed.
- Per-course attendance percentage and class counts are displayed.
- The target can be selected from 60% to 100%.
- The attendance calculator estimates remaining safe absences and the number of consecutive classes needed to recover to the selected target.
- Cancelled classes are excluded from the attendance denominator.
- Empty history has a separate explanatory state; a 100% target that cannot be recovered after an absence is reported honestly.
- Responsive summary cards, progress indicators, entry form, course breakdown and recent history have been added.
- The existing v1 local workspace is migrated to v2 without dropping courses, weekly classes or study tasks. Attendance starts empty after migration.

## Files changed

- `src/features/workspace/types.ts`
- `src/features/workspace/lib/attendance.ts`
- `src/features/workspace/lib/attendance.test.ts`
- `src/features/workspace/lib/workspace-storage.ts`
- `src/features/workspace/lib/workspace-storage.test.ts`
- `src/features/workspace/components/student-workspace.tsx`
- `src/app/globals.css`

## Tests added

- Cancelled sessions excluded from percentage.
- Safe-absence calculation at a selected target.
- Recovery calculation below target.
- Empty history and divide-by-zero boundary.
- Unrecoverable 100% target after an absence.
- Target boundary clamping.
- v1-to-v2 storage migration.
- Recovery from valid v1 data when the v2 value is malformed.
- Invalid course and attendance records rejected.
- Storage write failures do not crash the UI.

## Known limitations

- Records are still stored in the current browser profile. They do not sync across devices or accounts.
- Admin cannot verify or correct attendance yet.
- No institution attendance policy or per-course target is persisted yet; the selected target is currently a UI preference for this view.
- No attendance reports/export yet.
- This is not a grade or GPA feature.

## Verification status

The feature is not complete for release until the latest Student App CI run passes ESLint, TypeScript, Vitest and production build, and the pull request passes review. Real-device mobile layout testing remains required.
