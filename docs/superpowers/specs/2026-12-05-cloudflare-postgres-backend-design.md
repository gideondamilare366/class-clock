# Class Clock Cloudflare + PostgreSQL Backend Design

## Intent

Build one secure backend API and one shared relational data store for the existing separate Student and Admin/Super Admin applications. Keep both frontends independently owned and deployed while making them consume the same versioned API.

## What exists today

- The student-facing Next.js application lives at the repository root.
- The Admin and Super Admin Next.js application lives in `admin-panel/`.
- The applications have separate TypeScript configurations and separate CI workflows.
- The current student workspace persists in browser local storage. It is not cloud-synchronized.
- The Admin/Super Admin interface is a frontend foundation only.
- There is no production authentication, API, database, or deployed backend in this repository.
- The previous architecture documents named Supabase as a candidate. The product owner has chosen Cloudflare instead.

## Goals

- One shared API for student and administration clients.
- Multi-institution data model, initially seeded for FUADSI only after the schema is verified.
- Server-enforced authentication, authorization, and institution/resource scoping.
- PostgreSQL constraints and Row-Level Security (RLS) as a second enforcement boundary.
- Append-only audit events for sensitive administrative actions.
- Free-tier development and early testing where practical.
- Every backend change goes through a feature branch, CI, review, and pull request.

## Non-goals for the first backend milestone

- Do not redesign either frontend.
- Do not deploy or connect a production domain yet.
- Do not import real student records.
- Do not implement attendance, payments, phone-usage tracking, behavioural profiling, or the future Personalized Behaviour Learning System.
- Do not add Redis, queues, object storage, or analytics until a concrete requirement needs them.
- Do not place database credentials or privileged secrets in browser code or Git.

## Approaches considered

### 1. Cloudflare Workers + D1

This is the simplest all-Cloudflare option and has a generous prototype free tier. D1 is SQLite-based and does not provide PostgreSQL Row-Level Security. That would leave tenant isolation dependent almost entirely on application code.

### 2. Cloudflare Workers + Hyperdrive + Neon PostgreSQL (selected)

Cloudflare Workers hosts the API. Hyperdrive provides pooled connections to a standard PostgreSQL database. Neon provides a free PostgreSQL development database. PostgreSQL gives us mature relational constraints, transaction semantics, and RLS policies that can provide a second authorization boundary.

Trade-off: this uses two providers and adds database connection/RLS configuration. It is a better fit for the product's multi-institution and administrative permission model.

### 3. NestJS service hosted outside Workers

NestJS provides a strong conventional backend structure, but it adds a separate always-running service and is less native to the Workers runtime. Hono is the smaller, Workers-native HTTP framework for this deployment model.

## Selected architecture

- **Runtime/API:** Cloudflare Workers.
- **HTTP framework:** Hono with TypeScript.
- **Database:** Neon PostgreSQL.
- **Database connectivity:** Cloudflare Hyperdrive.
- **Data access:** node-postgres (`pg`) with parameterized SQL and reviewed SQL migrations. Add an ORM only if a concrete maintenance need justifies it.
- **Authentication:** evaluate Better Auth with PostgreSQL and Workers compatibility before implementation. Do not hand-roll password hashing, sessions, or token signing.
- **Authorization:** server-side role and resource-scope checks, with PostgreSQL RLS as defense in depth.
- **Frontends:** existing student Next.js app and separate Admin/Super Admin Next.js app. Both call the same API.
- **Deployment:** Cloudflare Workers Builds / supported Cloudflare deployment workflow after a compatibility check. Do not migrate either frontend as part of the initial API scaffold.

## Security model

1. The browser never connects directly to PostgreSQL.
2. Every request must have a verified server-side session before protected data access.
3. Roles are not trusted from browser-supplied JSON, query parameters, or local storage.
4. A normal user is scoped to their own user identity and institution.
5. Course Representatives are restricted to explicit course-offering assignments.
6. Admins are restricted to their institution and cannot grant Super Admin privileges.
7. Super Admin is a platform-level role and must be provisioned through a controlled process with audit events.
8. For protected database work, the API opens a transaction and sets transaction-local actor and institution context. RLS policies use this context and independently verify that the actor has an active membership in the selected institution. Never use a persistent session-level tenant variable with Hyperdrive transaction pooling.
9. All tenant-scoped queries that rely on transaction-local RLS context must use a cache-disabled Hyperdrive binding. Hyperdrive cache keys cannot be assumed to include PostgreSQL session settings. Use cached bindings only for explicitly public or non-sensitive reads whose tenant scope is part of the query parameters and whose cache isolation has been tested.
10. The API database role must not own protected tables and must not have BYPASSRLS. Migrations use a separate privileged role. RLS is enabled on every tenant-scoped table and forced on application data tables. Membership/role/assignment lookup tables use narrowly scoped, fixed-search-path SECURITY DEFINER predicates; the runtime role remains subject to their RLS policies.
11. Audit events are append-only to the application role. Destructive or high-impact actions require explicit confirmation and audit attribution.
12. CORS allows only configured frontend origins. Do not use wildcard origins with credentialed requests.
13. Rate limits, request validation, safe error responses, secure headers, and structured logs are required before public launch.
14. Enable multi-factor authentication on the Cloudflare and Neon owner accounts before production credentials or student data are provisioned.

## Initial domain model

- Institutions, campuses, faculties, departments.
- Academic sessions and semesters.
- Authenticated user profiles, institution memberships, and platform roles.
- Student profiles and institution-scoped matric numbers.
- Courses, course offerings, enrollments, and course-representative assignments.
- Venues and timetable entries.
- Announcements with explicit audience and publication state.
- Append-only audit events.

Every institution-owned record carries an institution scope or is connected through a parent record whose institution scope is constrained by database relationships. Cross-institution foreign-key combinations must be rejected, not merely hidden in the UI.

## Data and identity decisions still requiring verification

- Confirm the exact login identifier flow. The current product concept is matric number plus password. Because matric numbers may repeat across institutions, the sign-in flow must also identify the institution or use a canonical institution-scoped username.
- Confirm the account recovery channel and who can provision the first Super Admin.
- Confirm whether Admins can invite students or whether student accounts are imported/provisioned by another process.
- Confirm retention rules for audit events and student records.
- Confirm the Neon region and measured latency from Nigeria before production. Cloudflare Hyperdrive improves connection setup and pooling; it does not move the PostgreSQL primary to Africa.

## Free-tier operating assumptions

- Cloudflare Workers Free includes up to 100,000 requests/day.
- Hyperdrive Free includes up to 100,000 database queries/day.
- Neon Free currently includes 100 compute-hours and 1 GB PostgreSQL storage per project per month.
- Free-tier limits can stop new requests or database compute when exceeded. This is suitable for development and a controlled pilot, not a reliability guarantee for a national rollout.
- Monitor request, query, compute, storage, and egress usage. Do not promise a permanently free production service.

## Rollout

1. Verify the API foundation and CI.
2. Verify the PostgreSQL schema and RLS behavior using isolated test tenants.
3. Integrate and test authentication.
4. Implement scoped read APIs.
5. Implement student writes.
6. Implement Admin operations and publication workflows.
7. Implement Super Admin provisioning and platform governance.
8. Connect the two frontends independently.
9. Deploy staging, run end-to-end authorization tests, then consider production.

## Acceptance criteria

- Student and admin frontends use the same versioned API without sharing UI ownership.
- Cross-user, cross-course, and cross-institution access is denied in tests.
- Admin cannot grant Super Admin.
- RLS is enabled on every tenant-scoped table and forced on application data tables; the runtime role is not a table owner and has no BYPASSRLS privilege.
- Migration role and runtime role are separate.
- No secret or live student record is committed.
- CI runs tests and type checks for the backend.
- No production resource is created or deployed without a separate verification and approval step.
