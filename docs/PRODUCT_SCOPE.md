# Class Clock Student Application — Product Scope

## Product goal
Build the student-facing Class Clock application: an academic companion that helps students organise courses, class timetables, study sessions, deadlines, and their academic routines.

## Explicit ownership boundary
This project area covers the student application only. The Admin Panel and Super Admin Panel are excluded and are being handled by a co-developer. Do not build their routes, dashboards, permissions, or data-management interfaces in this branch.

## Initial product areas
1. **Student account and profile** — identity, academic level, institution, preferences, and account settings.
2. **Courses** — create and manage a student's own courses, course codes, units, lecturers (optional), and semester.
3. **Class timetable** — weekly schedule, recurring classes, locations, conflict detection, and clear empty states.
4. **Study planner** — personal study blocks, goals, deadlines, and completion tracking.
5. **Student home** — a concise view of today's classes, upcoming work, and next useful action.
6. **Reminders** — opt-in reminders for classes, study sessions, and deadlines.

## Delivery sequence
### Foundation (current milestone)
- Establish the student-only application repository structure.
- Establish the design and accessibility baseline.
- Establish lint, type-check, and production-build automation.
- Document architecture and data/security decisions.
- Do not pretend that authentication or a database is connected until it is configured and tested.

### MVP
- Authentication and student profile.
- Course management.
- Weekly timetable creation and viewing.
- Study planner and deadline tracking.
- Responsive student home with useful empty, loading, success, and error states.

### Later, after separate approval
- Cross-device reminders and calendar integrations.
- Analytics and academic progress insights.
- Personalized Behaviour Learning System. This is explicitly a future feature and must not be started without product-owner authorization.

## Non-goals
- Admin Panel and Super Admin Panel.
- Staff management or institution-wide administration.
- Secret or background monitoring of student device activity.
- Guaranteed GPA, examination, or academic outcomes.

## Product constraints
- Do not use real student data in development.
- Collect only data required for a stated student-facing purpose.
- Student-owned records must be protected by backend authorization and database row-level security where applicable.
- Optional permissions must be explained and may be declined.
- Interfaces must support mobile, tablet, and desktop, keyboard navigation, visible focus, readable contrast, and reduced motion.

## Acceptance criteria for the foundation
- Student application is isolated from the co-developer's admin work.
- The chosen framework and folder boundaries are documented.
- A production build, lint, and type-check can run in CI.
- No secrets or live student records are present.
- The first page clearly communicates the student product and its core workflows without claiming unavailable integrations.
