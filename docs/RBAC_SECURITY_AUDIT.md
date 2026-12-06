# Role-Based Access Control — Security Audit

**Repository:** gideondamilare366/class-clock  
**Audit date:** 6 December 2026  
**Scope:** Student, Course Representative, Institution Admin and Super Admin access  
**Environment:** GitHub source review only. No production database writes were performed.

## Executive summary

The repository has useful Supabase foundations, but it is not ready to claim that application-wide role-based access is complete. The existing database schema contains institution memberships, platform roles and several RLS policies. The student and admin Next.js applications currently refresh/validate Supabase claims in their proxies, but their home routes do not enforce authentication or role authorization.

The matric-number login flow is being deferred until the institution supplies verified student identity data. This does not prevent RBAC design or testing: authorization can be developed against Supabase Auth user UUIDs and synthetic local test identities. Production provisioning and full login acceptance remain blocked until the institution's identity process is agreed.

## Findings

### 1. Route protection is incomplete — high priority

- `src/app/page.tsx` renders `StudentWorkspace` without an authentication or membership guard.
- `admin-panel/src/app/page.tsx` redirects to `/admin`, but this alone does not authenticate the requester or verify an Admin/Super Admin role.
- Both Supabase proxies call `getClaims()` to refresh/validate claims, but do not make route authorization decisions.
- Missing Supabase environment variables cause the proxy to pass the request through. Protected pages must fail closed when configuration is missing; public routes may remain available.

**Required fix:** enforce identity and role checks in server-side layouts/pages or a trusted server authorization layer. The proxy may refresh sessions, but must not be the only security boundary.

### 2. Course Representative scope is not implemented — high priority

- The schema has a `course_rep` membership role.
- No course-representative-to-course assignment table was found in the reviewed initial schema.
- Existing course/class read policies use institution membership, so a course representative can read institution-wide course/class records rather than only assigned courses.
- Existing admin helpers distinguish institution Admin and Super Admin, but no helper was found to authorize a representative for a specific assigned course.

**Required fix:** introduce explicit, institution-scoped course representative assignments and enforce them in RLS for every course/class operation that should be assignment-limited. Test cross-course and cross-institution access.

### 3. Role grant and membership mutation require careful governance — high priority

- `platform_roles` is readable only by Super Admin through the reviewed policy. No authenticated client write policy is present, which is safer than allowing self-promotion.
- Super Admin provisioning therefore needs a controlled, audited operator process. Do not add a public client-side role-grant function.
- Institution Admin membership policies allow Admins to create/update lower roles, while Super Admin can manage all memberships. These policies need negative tests for self-promotion, Admin-to-Super-Admin escalation, cross-institution edits and changing the acting user's own role.

**Required fix:** preserve server-only/platform-controlled Super Admin provisioning; explicitly test role escalation and institution boundaries.

### 4. Student academic records are not yet represented in the database

The reviewed initial schema has courses, classes, enrollments, timetables, reminders and notifications. It does not yet define dedicated attendance, exam or assignment tables. The current workspace stores attendance, exams and study tasks in browser local storage.

**Required fix:** design separate, user/institution-scoped tables and RLS policies before connecting the UI to persistent records. Do not store student academic records in a shared client-controlled collection.

### 5. Existing data access needs regression tests

The current schema includes RLS on the reviewed core tables and uses SECURITY DEFINER helper functions with an empty search_path. These are useful foundations, not proof of complete isolation.

Required negative tests include:
- anonymous user cannot read protected records;
- Student A cannot read or modify Student B's private records;
- Course Representative cannot access unassigned courses/classes or mutate institution-wide settings;
- Institution Admin cannot access another institution;
- Institution Admin cannot grant Admin or Super Admin privileges beyond approved policy;
- no user can grant themselves Super Admin;
- revoked/suspended memberships immediately lose access;
- changing a record's institution/course cannot bypass policy checks.

## Target role model

| Role | Intended authority |
|---|---|
| Student | Read published institution academic information; manage only their own attendance, exam reminders and assignment progress |
| Course Representative | Access only explicitly assigned courses/classes and only approved representative workflows |
| Institution Admin | Manage academic operations within their own institution; no access to private student-only data unless specifically authorized |
| Super Admin | Platform governance and institution administration; privileged actions must be audited |

A role label in the UI is never an authorization control. The database and trusted server must enforce every protected operation.

## Delivery sequence

1. RBAC foundation: trusted server-side identity checks, protected Student/Admin routes, role resolver, explicit course-representative assignments and RLS tests.
2. Attendance: calendar/history, status model, student-owned records, calculator and verified-vs-student-entered distinction.
3. Exams and tests: course-linked schedule, secure student data ownership, calendar/countdown and reminders.
4. Assignments and deadlines: course-linked records, due dates, status and student-specific progress.

The matric-number sign-in mapping and first real-user provisioning are deferred until verified institution identity data is supplied. Synthetic Auth UUIDs may be used only in isolated automated tests.

## Release gates

- No production database migration is applied during development.
- SQL migrations and RLS policies must be tested against an isolated local database in CI.
- Student and Admin route checks must fail closed.
- Type checks, lint, unit/integration tests, production builds and dependency audits must pass.
- Security tests must include forbidden-access cases, not only successful flows.
- No merge to `main` until the feature report, review and all required checks pass.
