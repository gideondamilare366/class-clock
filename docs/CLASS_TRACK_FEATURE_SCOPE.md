# Class Clock feature scope — ClassTrack-inspired

**Status:** Approved product scope for implementation planning  
**Visual reference:** https://classtracks.app/  
**Product:** Class Clock  
**Target milestone:** 13 December 2026  
**Backend:** Existing shared Supabase project. Do not use the legacy Cloudflare/Neon backend.

## Product direction

Use ClassTrack as the reference for the student experience: a useful student dashboard, clear timetable presentation, compact navigation, readable cards, strong hierarchy, useful empty states, responsive layouts and purposeful interaction. Reuse the design principles and interaction patterns, not ClassTrack's logo, brand assets, copy or exact proprietary screens. Preserve Class Clock's identity.

Build the student experience first, with matching Admin workflows for institution-managed content. Keep Admin and Super Admin as separate role scopes and separate application routes. Every action must be enforced by Supabase RLS and trusted server-side checks, not merely hidden in the UI.

## Explicit exclusions

- No grade calculator.
- No GPA or CGPA calculation.
- No AI study assistant or chat assistant.
- No AI-generated study plan.
- Do not add features that promise examination success or a guaranteed GPA.

## Student-facing feature catalogue

### Core academic workspace
- [ ] Student dashboard: today's classes, next class, upcoming deadlines, next exam, attendance snapshot and shortcuts.
- [ ] Courses: course list, course details, semester grouping and timetable links.
- [ ] Timetable: day/week/month views, recurring weekly classes, room/venue, lecturer and conflict detection.
- [ ] Timetable import: upload image/PDF or enter text; parse into a review screen; user confirms before timetable records are saved.
- [ ] Class reminders: configurable lead times (5, 10, 15, 30, 60 minutes), multiple reminders per class, per-course defaults and per-class overrides.
- [ ] Reminder lifecycle: reschedule/cancel reminders when a class is edited, moved, deleted or cancelled; avoid duplicate delivery.
- [ ] Notifications: in-app inbox, read/unread, class/deadline/exam categories and delivery preferences.
- [ ] Offline access: cache only safe, user-scoped data; show freshness and sync status; queue permitted edits carefully.
- [ ] Backup and restore: export and restore the student's own timetable and planner data with validation.

### Attendance
- [ ] Mark attendance per class occurrence: present, absent, late or excused.
- [ ] Attendance history by course and calendar.
- [ ] Attendance percentage and target threshold configured by the student or institution.
- [ ] Attendance calculator: estimate allowable future absences and sessions needed to reach a selected attendance target. This is attendance mathematics only, not a grade/GPA calculator.
- [ ] Clear distinction between student-entered attendance and institution-verified attendance.

### Exams, assignments and study planning
- [ ] Exam calendar and countdowns, with course, venue, time and reminder settings.
- [ ] Assignment/task tracker with due date, priority, status, course and attachments where supported.
- [ ] Study planner with manual study blocks, weekly planning and completion tracking.
- [ ] Focus timer with configurable work/break intervals and session history.
- [ ] Habit tracker for student-selected academic routines and streaks.
- [ ] Subject-based notes with formatting and image/PDF attachments where supported.
- [ ] Flashcard decks with manual card creation, review sessions and progress tracking.

### Student life and opportunities
- [ ] Student opportunities directory: scholarships, internships, hackathons, competitions, fellowships, conferences, volunteering and student discounts.
- [ ] Search and filters by type, eligibility, location/remote, deadline and academic level.
- [ ] Opportunity details with provider, eligibility, deadline, official application link and last-verified date.
- [ ] Save/bookmark opportunities and track application status.
- [ ] Admin moderation and publishing workflow; expire or archive stale listings.
- [ ] Student expenses tracker: private personal expense entries, categories, budget period and simple spending summaries. Do not expose private expense records to institution Admins.

### Convenience and personalization
- [ ] Home-screen timetable widget where the platform supports it.
- [ ] Export timetable to ICS and attendance reports to PDF/CSV.
- [ ] Optional calendar integration (Google Calendar or supported device calendars) with explicit user consent.
- [ ] Notification actions for attendance or reminders where the platform supports them.
- [ ] Theme preference (light/dark/system), notification preferences, timezone and week-start preference.
- [ ] Responsive desktop, tablet and mobile experience.
- [ ] Accessible keyboard navigation, focus states, readable contrast, reduced-motion support and touch-friendly controls.

## Admin and Super Admin responsibilities

### Institution Admin
- [ ] Manage institution departments, courses, class groups, lecturers and approved timetable records.
- [ ] Build, validate, publish and revise official timetables.
- [ ] Manage examination schedules and official academic announcements.
- [ ] Manage attendance policy and inspect institution-approved attendance summaries, with clear student privacy boundaries.
- [ ] Create, edit, approve, publish, expire and archive student opportunities.
- [ ] Manage assignments or academic notices only where the institution has an approved workflow.
- [ ] View operational audit events for their institution.
- [ ] No access to students' private expenses or personal study habits by default.

### Course Representative
- [ ] Access only assigned courses/classes.
- [ ] Submit proposed timetable changes, course notices or attendance corrections where authorized.
- [ ] Cannot publish institution-wide changes or grant roles.

### Super Admin
- [ ] Manage institutions, administrator identities, platform-level settings and access policy.
- [ ] Review privileged audit events.
- [ ] No automatic access to students' private expenses or personal study data.

## Delivery priority

**P0 — must be real and dependable**
1. Audit and fix existing student workspace, shared design system and responsive navigation.
2. Supabase authentication/session handling and secure student data access.
3. Courses and recurring timetable with create/edit/delete and conflict checks.
4. Class reminder preferences and reminder lifecycle; in-app notifications first.
5. Admin timetable/course management and safe publication.
6. CI for student, Admin and Supabase migration/RLS checks.

**P1 — next release slice**
7. Attendance records, calendar, summaries and attendance calculator.
8. Exams and countdowns.
9. Assignments/deadlines and study planner.
10. Admin exam/announcement workflows.

**P2 — distinctive student utility**
11. Student opportunities directory, moderation, bookmarks and application tracking.
12. Focus timer and habit tracker.
13. Timetable import with human review.
14. Offline improvements and backup/restore.
15. Expense tracker with strict student-only privacy.
16. Home-screen widget and deeper notification delivery.

This prioritization is a delivery order, not permission to silently omit approved features. Report any feature not completed by the target date with its remaining dependencies and acceptance tests.

## Acceptance rule

A feature is not complete because its route or button exists. Each feature needs:
- a defined user journey and empty/loading/success/error states;
- validated data model and migrations where required;
- RLS and role tests for all sensitive data;
- unit/integration tests for its business rules;
- responsive and accessibility checks;
- end-to-end verification where practical;
- a feature report with changed files, test results, known limits and follow-up work.

Do not merge to `main` until all required checks for the affected applications and database changes pass, review is complete, and the PR diff is verified.
