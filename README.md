# Class Clock

Class Clock is an academic organisation platform for students and the people responsible for managing academic operations. It brings course and class information, timetables, attendance, assessments, assignments and institution-level administration into one system.

The repository contains two separately maintained Next.js applications that share one Supabase backend:

- **Student application** at the repository root.
- **Admin and Super Admin application** in `admin-panel/`.

The applications have separate route trees, build pipelines and access boundaries. They are not one shared dashboard with a role selector. The existing Super Admin role, platform governance routes, schema and authorization policies are retained; the FUADSI pilot does not remove or weaken them.

> **Project status (10 December 2026):** Gideon's live Supabase project has 16 recorded migrations, including the additive timetable Admin-RPC hardening migration applied after the isolated database suite passed. All 19 public tables have RLS and FORCE RLS; all three Storage buckets are private; `dispatch-reminders` Edge Function is ACTIVE (version 2) and matches the repository source. Student and Admin verification previews are deployed, and the Admin app's Vercel SSO gate is disabled so its own Supabase login can be reached. This is not a production release: there are still zero institutions, Auth users, institution memberships or platform roles. FUADSI/Computer Science provisioning, Auth provider/email/redirect configuration, initial Admin/Super Admin account grants, and `NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID` remain outstanding. `pg_cron` and `pg_net` are available but not installed, the Vault contains zero secrets, and `cron.job` does not exist, so scheduled push dispatch is not operational. Read-only inspection also finds 24 broad default-privilege entries owned by `supabase_admin`; only the project owner can remove them. Neither `NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID` nor the Admin pilot institution/department IDs are configured. Department timetable PR #26 has been merged into `integration/student-backend-frontend`. The release PR #18 from that integration branch to `main` remains a draft and currently has merge conflicts; no release merge has occurred. Do not treat preview deployment as a production release.

## Contents

- [Product areas](#product-areas)
- [Repository structure](#repository-structure)
- [Technology stack](#technology-stack)
- [Architecture and security](#architecture-and-security)
- [Authentication design](docs/AUTH_DESIGN.md)
- [Migration readiness](docs/MIGRATION_READINESS.md)
- [Production backend activation runbook](docs/PRODUCTION_ACTIVATION_RUNBOOK.md)
- [Delivery progress report](docs/PROGRESS_REPORT.md)
- [Getting started](#getting-started)
- [Environment configuration](#environment-configuration)
- [Development commands](#development-commands)
- [Database development and tests](#database-development-and-tests)
- [Current implementation status](#current-implementation-status)
- [Engineering rules](#engineering-rules)
- [Contributing](#contributing)

## Product areas

### Student application

The student-facing application is designed to support:

- Course and class organisation.
- Weekly timetable management and class-conflict checks.
- Attendance tracking and attendance summaries.
- Exams/tests, assignments and deadline tracking.
- A responsive student home/workspace.
- Installable Progressive Web App (PWA) behaviour and a basic offline recovery screen.

The workspace uses authenticated, user-scoped cloud persistence in the current implementation. Browser-local storage support exists for validated legacy-data recovery; it should not be treated as the cloud source of truth.

### Admin and Super Admin application

The separate application provides institution-level administration and platform governance. The current RBAC work includes:

- Server-side protection for Admin and Super Admin routes.
- Institution-scoped administrative access.
- A Course Representative management page at `/admin/course-representatives`.
- Assignment of existing, active Course Representative memberships to active classes.
- Revocation with a recorded timestamp and administrator identity.
- Retention of revoked assignment history instead of destructive deletion.

The assignment workflow does **not** create accounts, invent matric numbers or provision memberships. It operates on existing verified memberships only.

The Admin app contains a matric-verification queue at `/admin/students`. Authorized AAL2 administrators can review pending matric submissions and verify or reject them through a database-enforced, institution-scoped RPC with audit logging. Privileged routes and mutations require AAL2 verification. Super Admin remains a distinct platform role with its existing architecture and permissions.

## Repository structure

```text
.
├── src/                         # Student Next.js application
│   ├── app/                     # Student routes and API Route Handlers
│   ├── components/              # Shared student UI
│   ├── features/                # Student feature modules
│   ├── lib/                     # Auth, authorization and Supabase clients
│   └── types/                   # Generated/shared TypeScript types
├── admin-panel/                 # Separate Admin and Super Admin Next.js app
│   └── src/
│       ├── app/                 # Admin routes and API handlers
│       ├── components/           # Admin UI
│       └── lib/                 # Admin auth and Supabase clients
├── supabase/
│   ├── migrations/              # Ordered SQL schema and policy migrations
│   └── tests/                   # Database and RLS tests (pgTAP)
├── scripts/security/             # Frontend secret scanning
├── docs/                        # Product, architecture and engineering docs
├── public/                       # Student PWA assets and service worker
├── .github/workflows/            # Student, database and Admin CI
├── AGENTS.md
├── DEVELOPMENT_CHECKLIST.md
└── README.md
```

## Technology stack

| Area | Technology |
|---|---|
| Web framework | Next.js App Router |
| UI | React and TypeScript |
| Styling | Tailwind CSS |
| Authentication | Supabase Auth |
| Database | Supabase PostgreSQL |
| Authorization | PostgreSQL Row Level Security (RLS) and server-side checks |
| Realtime and file storage | Supabase Realtime and private Storage |
| Server workflows | Supabase Edge Functions where required |
| Testing | Vitest and pgTAP |
| CI | GitHub Actions |

The active backend is Gideon's existing Supabase project. The older Cloudflare Workers/Hono/Neon implementation is legacy and is not the backend to extend for current Class Clock work.

## Architecture and security

Security is enforced at more than the UI layer:

1. Protected routes and mutations verify the authenticated user on the server.
2. Roles and institution scope are derived from trusted Supabase claims/database membership, not from client-supplied role or user ID fields.
3. PostgreSQL RLS enforces tenant, class, membership and record-ownership boundaries.
4. API handlers validate request bodies, constrain payload sizes and protect cookie-authenticated writes against cross-origin requests.
5. Privileged service-role credentials must never be exposed to browser code or `NEXT_PUBLIC_*` variables.
6. Administrative changes preserve audit history. Course Representative revocation is a one-way status transition with actor and timestamp; assignment deletion is denied.

**Supabase project:** Gideon's Class Clock project, reference `mcpaofxjxtardiqiajvr`, region `eu-west-2`. Use this project only. Do not substitute a personal Supabase project.

The candidate migration sequence implements the approved email/password + Google design, verified matric access gate, class-scoped Storage rules, private-bucket MIME/size limits, and runtime privilege restrictions. The application candidate passed its latest full CI run, including 120 database assertions and Student/Admin/Edge Function quality checks. Production is still blocked on Auth configuration, approved FUADSI identity and matric-verification procedures, owner-approved account provisioning, backup/restore readiness, and explicit release approval. Supabase's hosted `supabase_admin` default ACL is not a customer-runnable release step. See [Authentication Design](docs/AUTH_DESIGN.md), [Migration Readiness](docs/MIGRATION_READINESS.md), and the [Production Activation Runbook](docs/PRODUCTION_ACTIVATION_RUNBOOK.md). The candidate migration sequence is:

1. `supabase/migrations/20261206150000_scope_course_representatives_and_cloud_workspace.sql`
2. `supabase/migrations/20261206160000_email_first_student_identity.sql`
3. `supabase/migrations/20261206170000_require_mfa_for_privileged_rls.sql`
4. `supabase/migrations/20261206180000_require_verified_matric_and_class_storage_scope.sql`
5. `supabase/migrations/20261206190000_restrict_runtime_default_privileges.sql`
6. `supabase/migrations/20261206200000_restrict_storage_bucket_upload_types.sql`

None has been applied to the live project. The latest application candidate head `a0b7ae62b5dbaebab5f7c2d9ac459eae9e57334c` passed the isolated migration/pgTAP suite (120 assertions) and the Student, Admin, Edge Function, dependency and secret-scan workflows. Documentation-only commits were subsequently added to the integration branch; rerun CI if application or migration files change. Production application requires explicit approval naming the target project and exact migration sequence.

Read [Supabase Architecture](docs/SUPABASE_ARCHITECTURE.md) and [Architecture](docs/ARCHITECTURE.md) for the detailed design and rollout notes.

## Getting started

### Prerequisites

- Node.js 22 or a compatible Node 22 environment.
- npm.
- Git.
- Access to the authorised Gideon-owned Supabase project for connected development.
- Supabase CLI and Docker only when running the local database/migration test stack.

### 1. Clone the repository

```bash
git clone https://github.com/gideondamilare366/class-clock.git
cd class-clock
```

### 2. Configure the student application

```bash
cp .env.example .env.local
npm ci
npm run dev
```

The student app runs locally at [http://localhost:3000](http://localhost:3000). Configure `NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID` only after the FUADSI institution record exists.

### 3. Configure the Admin application

In a second terminal:

```bash
cd admin-panel
cp .env.example .env.local
npm ci
npm run dev
```

The Admin app uses its own Next.js development server. If port 3000 is already occupied by the student app, Next.js will select another available port and print it in the terminal. Set the two `CLASS_CLOCK_PILOT_*_ID` variables only after the owner-approved FUADSI and Computer Science records exist.

Both applications use the same Supabase project URL and publishable key, but keep separate environment files. Do not commit either `.env.local` file.

## Environment configuration

Each app has its own `.env.example`. Set these values in the corresponding local `.env.local` file:

| Variable | Purpose |
|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Supabase project URL |
| `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` | Supabase publishable/anon client key |
| `NEXT_PUBLIC_CLASS_CLOCK_INSTITUTION_ID` | Student app institution identifier; set only after FUADSI provisioning |
| `CLASS_CLOCK_PILOT_INSTITUTION_ID` | Admin server-side FUADSI scope; set only after owner-approved provisioning |
| `CLASS_CLOCK_PILOT_DEPARTMENT_ID` | Admin server-side Computer Science scope; set only after owner-approved provisioning |

The example files contain placeholders and the selected project URL. Obtain the publishable key through the authorised project dashboard or project owner.

A Supabase publishable key is designed to be public; it does **not** replace authentication or RLS. Never put a Supabase secret key, legacy `service_role` key, database password, signing secret or other privileged credential in a `NEXT_PUBLIC_*` variable, source file, log or public build artifact.

## Development commands

Run commands from the relevant application directory.

### Student application (repository root)

| Command | Purpose |
|---|---|
| `npm ci` | Install locked dependencies |
| `npm run dev` | Start local development server |
| `npm run lint` | Run ESLint |
| `npm run typecheck` | Run TypeScript checks |
| `npm test` | Run Vitest unit tests |
| `npm run build` | Create production build |
| `npm start` | Serve the production build locally |

### Admin application (`admin-panel/`)

| Command | Purpose |
|---|---|
| `npm ci` | Install locked dependencies |
| `npm run dev` | Start local development server |
| `npm run lint` | Run ESLint |
| `npm run typecheck` | Run TypeScript checks |
| `npm run build` | Create production build |
| `npm start` | Serve the production build locally |

## Database development and tests

Database tests must run against an isolated local Supabase stack, never as an accidental write to production.

With Supabase CLI and Docker installed:

```bash
supabase start
supabase test db
supabase stop --no-backup
```

If the local Supabase configuration has not yet been initialized, initialize the local CLI configuration before starting the stack. Review the migration sequence and test environment before running database commands.

The CI database job starts an isolated Supabase environment, applies repository migrations and runs the pgTAP suite. The candidate pgTAP suites declare 120 assertions across RBAC, email-first authentication, Storage isolation and runtime privileges, including checks for:

- Assigned Course Representative access scope.
- Cross-institution and cross-user denial.
- Student and administrator privilege boundaries.
- Revocation and loss of class access.
- Revocation after representative suspension.
- Correct recording of the revoking administrator.
- Denial of assignment deletion.
- Optional matric onboarding, duplicate matric denial, email confirmation and AAL2 verification.
- Pending/unverified Student academic-data denial and institution-scoped verification.
- Class-scoped Storage reads, Admin write-path validation, cross-institution denial and anonymous access denial.
- Private-bucket MIME allowlists and 5/10/20 MiB upload limits.
- Runtime table, sequence, function, schema and default ACL restrictions, including PostgreSQL 17 MAINTAIN denial, trigger-only function denial and SECURITY DEFINER search_path checks.

**Never apply migrations to the live Supabase project without explicit approval naming the target project and exact migration sequence.** A passing local test is not production approval. The old public roster/claim/matric-login Edge Functions have been removed. The remaining reminder dispatcher has its own operational configuration and is not part of the Student authentication flow.

## Current implementation status

| Area | Status |
|---|---|
| Student Next.js application | Implemented; ongoing feature development |
| Separate Admin/Super Admin application | Implemented; ongoing feature development |
| Supabase clients and shared backend foundation | Integrated |
| Server-side role and route protection | Implemented in the current RBAC branch |
| Course Representative assign/revoke workflow | Implemented in the current RBAC branch; awaits live migration |
| Student workspace cloud persistence | Implemented in the current RBAC branch; awaits live migration |
| RBAC, auth, Storage and privilege tests | 120 pgTAP assertions passed on application candidate `a0b7ae6` |
| Student and Admin CI checks | Student, Admin and Edge Function workflows passed on application candidate `a0b7ae6`; rerun after source/migration changes |
| Frontend secret scanning | Included in both application CI workflows |
| Email-first Student authentication and optional matric verification | Candidate UI/database implementation present; Auth provider settings and institution evidence pending |
| Production RBAC/auth migrations | Six candidate migrations not applied; owner approval required |
| Production launch | Not declared ready |

For the latest review and verification details, see [Pull Request #14](https://github.com/gideondamilare366/class-clock/pull/14) and the [Delivery Progress Report](docs/PROGRESS_REPORT.md).

## Engineering rules

All contributors and coding agents must read:

- [AGENTS.md](AGENTS.md) for repository workflow and boundaries.
- [Development Checklist](DEVELOPMENT_CHECKLIST.md) for product requirements and deferred work.
- [Product Scope](docs/PRODUCT_SCOPE.md) for feature scope and non-goals.
- [Architecture](docs/ARCHITECTURE.md) and [Supabase Architecture](docs/SUPABASE_ARCHITECTURE.md) for system design.
- [Website Engineering Standard](docs/WEBSITE_ENGINEERING_STANDARD.md) for mandatory security, UX, performance, testing and delivery rules.

Core rules:

- Inspect existing code, architecture, dependencies and tests before editing.
- Work on a feature branch. Do not commit directly to `main` or merge without explicit owner approval.
- Keep Student and Admin/Super Admin applications separate.
- Preserve existing work and avoid unrelated refactors.
- Do not fabricate students, matric numbers, memberships or institutional records.
- Enforce permissions server-side and in RLS. Never trust client-supplied identity or role.
- Use synthetic data in development and tests.
- Design mobile-first and account for low-end Android devices, limited memory, network and battery.
- Do not use AI-generated visual assets in the product.
- Run relevant lint, type, test, build, security and accessibility checks before declaring work complete.
- Do not deploy, link, preview, promote or otherwise operate Vercel for this project. This restriction remains in force unless the product owner explicitly changes it.
- Do not make production database changes without separate explicit approval.

## Contributing

1. Read the project documentation listed above.
2. Inspect the current branch and open pull requests before making changes.
3. Create a focused feature branch from the appropriate reviewed base.
4. Implement only the approved scope and add tests for changed behaviour and security boundaries.
5. Run the checks for every affected application and database component.
6. Update documentation to reflect what is actually implemented, tested and still pending.
7. Open a pull request for review. Keep it unmerged until the product owner explicitly approves the merge.

Do not claim a feature, integration, test, deployment or production change is complete unless it has actually been verified.


**Current migration security note:** a live read-only audit found broad runtime/default privileges for `anon` and `authenticated` on public database objects. The candidate least-privilege migration and class-scoped Storage policies are now in `feat/class-clock-rbac` with pgTAP coverage. The postgres defaults are restricted in the candidate migration. Supabase's hosted platform reserves `supabase_admin`; its default privileges cannot be changed by the customer `postgres` role. Do not attempt to grant or assume that role. The prepared operation SQL remains an audit artifact, not a production release step. The candidate migration hardens defaults for Class Clock application objects created by `postgres`. No production changes have been made.
