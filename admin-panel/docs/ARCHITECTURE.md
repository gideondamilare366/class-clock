# Current backend decision: Supabase
The product owner has selected the shared Gideon-owned Supabase project. This supersedes the Cloudflare Workers/Hono/Hyperdrive/Neon backend described in older sections below. The standalone Admin and Super Admin frontend connects directly to the same Supabase project as the separate student application. Use Supabase Auth, PostgreSQL with RLS, Realtime, private Storage buckets and Edge Functions. The active implementation and migration status are documented in [../../docs/SUPABASE_ARCHITECTURE.md](../../docs/SUPABASE_ARCHITECTURE.md).

# Class Clock Admin Architecture

## 1. Product boundary

The Admin Panel and Super Admin Panel are developed as a standalone application under `admin-panel/`. They are not routes or components inside the student application. The student application remains owned by the co-developer and is not modified by this project.

The applications use one shared, versioned Cloudflare Workers API backed by PostgreSQL through Hyperdrive. They retain separate frontend deployments and explicit data contracts. A shared backend does not imply shared UI ownership or unrestricted data access.

## 2. Role model

| Role | Intended authority | Explicit boundary |
|---|---|---|
| Super Admin | Platform-wide governance, institution provisioning, administrator identity and role policy | Highest application authority; sensitive actions must be audited and confirmed |
| Admin | Operational academic administration, student records, departments, courses, timetables, examinations and announcements | Cannot change platform-wide security policy or grant Super Admin |
| Course Representative | Course-scoped operational tasks for courses assigned to that identity | No access to unrelated courses or institution-wide administration |
| Student | Own profile and student workspace | No administrative access; access to own records only |

A role name alone is insufficient. Authorization must also evaluate the actor's institution and resource scope. A Course Representative is authorized only for an explicit assignment, not every course in a department.

## 3. Application structure

- `src/app`: route composition for Admin and Super Admin.
- `src/components`: shared shell and presentational workspace components.
- `src/lib/navigation.ts`: route metadata only; it is not an authorization source.
- `public/icons`: original, platform-specific source artwork.
- `docs`: architecture, security and release decisions.

The Admin and Super Admin routes share visual primitives but have separate navigation and distinct responsibility boundaries. The interface does not provide a client-side role switch that grants authority.

## 4. Backend integration gate

The shared backend is being built as Cloudflare Workers + Hono + Hyperdrive + Neon PostgreSQL. Before connecting either frontend:

1. Provision separate development and production database environments.
2. Review migrations and the identity schema.
3. Map student and administrative identities without duplicating accounts.
4. Agree canonical institution, department, course, semester and timetable identifiers.
5. Enforce least-privilege server authorization and PostgreSQL RLS.
6. Add integration tests for allowed and denied access, including cross-institution and cross-course attempts.

No production credentials or student records are committed to the repository.

## 5. Security architecture

- Treat every browser request as untrusted.
- Enforce permissions in trusted server code and PostgreSQL RLS.
- Do not rely on route hiding, navigation filtering or client role state.
- Keep service-role credentials server-only and use the narrowest credential for each operation.
- Record actor, action, target, scope and timestamp for sensitive operations.
- Use deliberate confirmation for destructive or high-impact changes.
- Protect audit records against alteration by ordinary administrators.
- Use synthetic data only in development and tests.

## 6. Data ownership and publication

Student-owned workspace records remain under student ownership. Institution-managed reference data (departments, courses, academic calendars, timetable publications and official announcements) is governed by the approved institutional policy. Publishing is distinct from drafting and must be an authorized, attributable action.

## 7. Rendering and deployment

The Admin Panel is a separate Next.js App Router application. Its own build, environment variables, deployment configuration and release checks must be maintained independently from the student application. Do not register a production domain, connect a production database or deploy publicly without owner approval.

## 8. Current limitations

This foundation contains navigation, responsive console layouts, role-separated route areas and architecture-backed empty states. Authentication, Supabase access, server-side authorization, persistent audit events, CRUD operations, production assets and deployment are not yet implemented.
