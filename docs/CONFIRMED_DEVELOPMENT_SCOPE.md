# Class Clock — Confirmed Development Scope

**Decision date:** 6 December 2026  
**Repository:** gideondamilare366/class-clock  
**Backend:** Gideon's existing Supabase project. No paid Supabase development branch.

## Confirmed priorities

The next development work is limited to these features, in this order:

1. **Role-Based Access Control (RBAC):** Student, Course Representative, Institution Admin and Super Admin; enforce permissions on the server and through Supabase RLS.
2. **Attendance:** calendar/history, attendance records, attendance calculator, target percentage, allowable absences and sessions needed to reach a target.
3. **Exams and tests:** course-linked assessment calendar, dates, venues, countdowns and reminders.
4. **Assignments and deadlines:** course-linked assignments, due dates, status and student progress.

Each feature must be completed, tested, security-reviewed, documented and merged before the next feature begins.

## Login dependency

The institution's matric-number data is not yet available. Do not invent, fabricate or seed real-looking matric numbers. The roster-first claim and matric-login implementation is now present on the feature branch, but activation and real account provisioning remain blocked until FUADSI supplies an approved roster source and confirms exact matric normalization rules.

RBAC and authentication development may proceed using synthetic identities only inside isolated automated tests. Do not use synthetic identities or test data in production. No real roster rows, student accounts or claim codes have been created.

## Pilot boundary and retained platform architecture

The FUADSI pilot's active operational workflows are Student, Course Representative and Institution Admin for the Computer Science department. Admin privileged routes and database mutations require verified AAL2 MFA. The existing Super Admin role, database schema, platform-level authorization policies, separate Super Admin routes and existing UI are retained. Super Admin is not deleted, disabled, weakened or converted into an ordinary Admin; its existing platform scope also requires AAL2. Institution-management UI and new Super Admin workflows are not part of the pilot build unless separately authorized. The underlying schema remains institution-scoped and capable of supporting multiple institutions.

## Explicitly not in the current delivery scope

Do not build or expand:
- Study planning / study planner
- Focus timer
- Habit tracker
- Expense tracker
- Student opportunities directory
- GPA/CGPA or grade calculator
- AI study assistant

Existing merged code for excluded features should not be deleted as part of unrelated work. Do not spend time extending it unless the scope is changed explicitly.

## Security and delivery rules

- No paid Supabase branch or other avoidable paid infrastructure.
- No production database writes or migrations during feature development.
- Use GitHub feature branches and isolated local/CI database testing.
- Protect every sensitive route server-side; UI visibility is not authorization.
- Enforce data isolation using Supabase RLS and trusted server checks.
- Never expose service-role credentials to browser code.
- Test cross-user, cross-course, cross-institution and role-escalation denial cases.
- Fail closed when auth configuration or authorization context is missing.
- Complete one feature at a time. No merge until all tests, security checks, review and the feature report pass.
- Delete the temporary GitHub feature branch after a successful merge; never delete or replace `main`.

## Feature completion standard

A feature is complete only when its user journeys and edge cases work, database design and RLS are verified, tests pass, accessibility/responsive checks pass, and a feature report records changed files, test results, limitations and remaining release gates.
