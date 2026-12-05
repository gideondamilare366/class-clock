> **Legacy / inactive:** This Cloudflare Workers + Hono + Neon implementation is not the active Class Clock backend. The product owner selected the shared Supabase project instead. Do not extend, deploy, connect frontends to, or provision production resources for this legacy backend. The active architecture and migrations are in [../docs/SUPABASE_ARCHITECTURE.md](../docs/SUPABASE_ARCHITECTURE.md). Keep this folder only as historical work until the repository owner explicitly approves its removal.

# Class Clock API

The shared API for the separate student and administration frontends.

## Current status

The Worker API shell and PostgreSQL tenant foundation are implemented. The initial migration, runtime privilege hardening, transaction-local tenant context, and PostgreSQL RLS checks are verified in GitHub Actions.

The API does not yet expose authentication or student-data endpoints. Neon production and validation branches are provisioned, and the schema plus runtime hardening migrations are applied. The validation Hyperdrive configuration has now been created and verified against the restricted application role. The production Hyperdrive configuration and Worker deployment remain pending.

## Runtime and data platform

- Cloudflare Workers
- TypeScript and Hono
- Cloudflare Hyperdrive for pooled PostgreSQL connections
- Neon PostgreSQL for relational application data
- pg with parameterized SQL and reviewed SQL migrations
- PostgreSQL Row-Level Security (RLS) for defense in depth

## Local quality checks

From this directory:

~~~sh
npm install
npm test
npm run typecheck
npm run build
~~~

For the PostgreSQL integration tests, provide a disposable local database through TEST_DATABASE_URL and apply migrations in order: migrations/0001_initial.sql, then migrations/0002_harden_runtime_privileges.sql. The second migration removes accidental login-level grants, disables hard deletes for the runtime role, and forces RLS on every public application table.

## Tenant transaction rules

- The actor ID must come from a verified server-side session.
- The institution ID must be validated against an active membership.
- Tenant context is set with parameterized set_config(..., true) inside each transaction.
- Never use session-level tenant settings with Hyperdrive transaction pooling.
- All queries relying on transaction-local RLS context must use a cache-disabled Hyperdrive binding.
- A new pg.Client is created per Worker invocation; Hyperdrive owns the origin connection pool.

## Security boundary

All requests are untrusted. The API will enforce identity, role and institution/resource scope on the server. Frontend navigation and hidden controls are never authorization. Do not add real student records or credentials to this repository.

## Hyperdrive configuration

Never point a preview Worker at the production database.

| Configuration | Neon branch | Status | Caching |
| --- | --- | --- | --- |
| class-clock-validation | Validation branch | Created and connected | Disabled |
| class-clock-production | Production branch | Not created | Disabled when approved |

Both configurations must use the Neon direct endpoint hostname (not the Neon pooler hostname), database neondb, restricted role class_clock_app, port 5432, and PostgreSQL TLS mode require. Hyperdrive performs its own origin pooling, so do not use the Neon pooled hostname.

In Cloudflare Workers Builds, set these non-secret build variables for the backend Worker:

- CF_HYPERDRIVE_PREVIEW_ID: the ID of class-clock-validation.
- CF_HYPERDRIVE_PRODUCTION_ID: set only after the production Hyperdrive configuration is approved and created.

The typed cloudflare.config.ts selects the validation binding for Worker Previews and the production binding for production builds. If an ID is absent, the Worker is built without that binding and /ready correctly returns HTTP 503. Do not put database passwords or connection strings in build variables, source files, or frontend environment variables.

## Deployment status

- Neon production and validation branches: provisioned; 18 public application tables have RLS enabled and forced; runtime grants are hardened.
- Cloudflare validation Hyperdrive: created and connected to the validation branch with the restricted application role.
- Cloudflare production Hyperdrive: not created.
- Cloudflare Worker deployment: not deployed.
- Cloudflare GitHub Builds connection: pending one-time GitHub App authorization for the GitHub account.
- Authentication and student-data endpoints: not implemented.
- Custom domain and frontend API integration: not configured.
- No database password or production secret is stored in the repository.

## Authentication research

See the authentication compatibility review at docs/superpowers/research/2026-12-05-auth-compatibility-review.md. Better Auth is a candidate, not yet approved or implemented. In particular, verify its request-scoped database lifecycle on Cloudflare Workers and settle the matric-number, email/recovery, and account-provisioning decisions before implementing sign-up.
