# Role-Based Access Control — Security Audit

**Repository:** gideondamilare366/class-clock  
**Audit date:** 6 December 2026  
**Scope:** Student, Course Representative, Institution Admin and Super Admin access  
**Environment:** GitHub source review plus read-only inspection of the connected Supabase project. No production database writes or migrations were performed.

## Executive summary

The repository has useful Supabase foundations, but application-wide role-based access is not yet complete. The student and admin Next.js applications had session-refresh proxies but no server-side role guards on their main application routes.

The matric-number login flow is deferred until the institution supplies verified student identity data. RBAC implementation can proceed using Supabase Auth user UUIDs and synthetic identities in isolated tests. Production provisioning and full login acceptance remain blocked until the institution's identity process is agreed.

## Findings

### 1. Route protection was incomplete — implementation started

Before this branch:
- `src/app/page.tsx` rendered `StudentWorkspace` without an authentication or membership guard.
- The Admin home route redirected to `/admin`, but did not verify an Admin/Super Admin role.
- Both Supabase proxies called `getClaims()` to refresh/validate claims, but did not make route authorization decisions.

Changes now on `feat/class-clock-rbac`:
- Added a Student server-side guard that verifies claims and requires an active `student` or `course_rep` institution membership.
- Added an Admin server-side guard that requires an active institution Admin membership or active Super Admin platform role.
- Added a separate Super Admin guard that requires an active `super_admin` platform role.
- Applied guards in the Student home route and Admin/Super Admin route layouts.
- Added explicit sign-in-pending and access-denied pages. They do not collect passwords or pretend authentication is available before identity provisioning.
- Protected routes are marked dynamic so Supabase cookie-dependent checks are not attempted during static prerender.

All guards fail closed: invalid claims, query errors or missing active roles result in denial/redirect rather than access.

**Important limitation:** these are route-level guards, not a replacement for RLS. Every future Server Action, Route Handler and data mutation must independently enforce authorization. The database remains the final data boundary.

### 2. Course Representative scope is not implemented — release blocker

- The schema has a `course_rep` membership role.
- No course-representative-to-course assignment table was found in the reviewed schema.
- Existing course/class read policies use institution membership, so a representative may see institution-wide course/class data rather than only assigned courses.

**Required fix:** add explicit, institution-scoped representative assignments and corresponding RLS policies. Verify this with negative cross-course and cross-institution tests before claiming representative access is secure.

### 3. Role grant and membership mutation require careful governance — release blocker

- `platform_roles` is readable only by Super Admin through the reviewed policy. No authenticated client write policy was found.
- Super Admin provisioning therefore needs a controlled, audited operator process. Do not add a public client-side role-grant function.
- Institution Admin membership policies need negative tests for self-promotion, Admin-to-Super-Admin escalation, cross-institution edits and changing the acting user's own role.

**Required fix:** preserve server-only/platform-controlled Super Admin provisioning and test role escalation.

### 4. Student academic records are not yet represented in the database

The reviewed schema has courses, classes, enrollments, timetables, reminders and notifications. It does not yet define dedicated attendance, exam or assignment tables. Existing workspace attendance, exams and tasks are stored in browser local storage.

**Required fix:** design separate, user/institution-scoped tables and RLS policies before connecting the UI to persistent records.

### 5. Live Supabase read-only check

The connected project was confirmed `ACTIVE_HEALTHY` on Postgres 17.12. A read-only table inspection found 17 public tables, all with RLS enabled; all 17 reported zero rows. The Security Issues check completed with no reported findings at the time of inspection.

This is not proof that the policies are correct. An empty database cannot demonstrate real cross-user isolation, and an advisor scan cannot replace adversarial RLS tests. No production data was inserted or changed.

### 6. CI verification

- Student app CI passed on commit `d7afac94e28d8f3080fffa5563dd938bd4f14ef3`: lint, typecheck, unit tests, production build and dependency audit. [Run 47657678877](https://github.com/gideondamilare366/class-clock/actions/runs/47657678877)
- Admin panel CI passed on commit `f38b4f8b0be5f4e2eaa125459ccc149e9104e61e`: lint, typecheck, production build and dependency audit. [Run 47657642543](https://github.com/gideondamilare366/class-clock/actions/runs/47657642543)

These are application quality checks. They do not test live RLS isolation or course representative scope.

## Target role model

| Role | Intended authority |
|---|---|
| Student | Read published institution academic information; manage only their own attendance, exam reminders and assignment progress |
| Course Representative | Access only explicitly assigned courses/classes and only approved representative workflows |
| Institution Admin | Manage academic operations within their own institution; no access to private student-only data unless specifically authorized |
| Super Admin | Platform governance and institution administration; privileged actions must be audited |

A role label in the UI is never an authorization control. The database and trusted server must enforce every protected operation.

## Front-end work in this branch

- Existing StudentWorkspace UI and Admin/Super Admin dashboards were preserved.
- Student and Admin access-denied screens were added.
- Student and Admin sign-in holding pages were added to explain that account activation is pending verified institution identity data.
- No matric-number/password form was connected to a fake or unsafe lookup.
- No attendance, exam or assignment interface was redesigned or newly built in this RBAC slice.

The existing Student workspace includes basic attendance, exam/test and task screens, but they currently use local browser storage and are not yet secure, cloud-backed multi-user features. Focus timer and habit tracker remain deferred, not expanded or deleted.

## Delivery sequence

1. Finish RBAC: server-side route guards, role resolver, course-representative assignments, membership governance and local Supabase RLS tests.
2. Attendance: calendar/history, status model, student-owned records, calculator and verified-vs-student-entered distinction.
3. Exams and tests: course-linked schedule, student-owned records, calendar/countdown and reminders.
4. Assignments and deadlines: course-linked records, due dates, status and student-specific progress.

The matric-number sign-in mapping and first real-user provisioning remain deferred until verified institution identity data is supplied. Synthetic Auth UUIDs may be used only in isolated automated tests.

## Release gates

- No production database migration is applied during development.
- SQL migrations and RLS policies must be tested against an isolated local database in CI.
- Course Representative assignment and scoped RLS must be implemented and tested.
- Student/Admin/Super Admin route checks must fail closed.
- Every future Server Action and Route Handler must enforce authorization independently.
- Type checks, lint, unit/integration tests, production builds and dependency audits must pass.
- Security tests must include forbidden-access cases, not only successful flows.
- No merge to `main` until all release gates, review and the feature report pass.
