# Class Clock API

The shared API for the separate student and administration frontends.

## Current status

The Worker API shell and PostgreSQL tenant foundation are implemented. The initial migration, RLS tests, and transaction-local tenant context are verified against a disposable PostgreSQL service in GitHub Actions.

The production Neon database and core schema are provisioned. The restricted application role has been verified. Cloudflare Hyperdrive is not yet created, so the Worker does not have production database connectivity. The API currently exposes liveness and readiness checks only; authentication and student-data endpoints are not yet implemented.

## Runtime and data platform

- Cloudflare Workers
- TypeScript and Hono
- Cloudflare Hyperdrive for pooled PostgreSQL connections
- Neon PostgreSQL for relational application data
- `pg` with parameterized SQL and reviewed SQL migrations
- PostgreSQL Row-Level Security (RLS) for defense in depth

## Local quality checks

From this directory:

```sh
npm install
npm test
npm run typecheck
npm run build
```

For the PostgreSQL integration tests, provide a disposable local database through `TEST_DATABASE_URL` and apply `migrations/0001_initial.sql` before running the test suite.

## Tenant transaction rules

- The actor ID must come from a verified server-side session.
- The institution ID must be validated against an active membership.
- Tenant context is set with parameterized `set_config(..., true)` inside each transaction.
- Never use session-level tenant settings with Hyperdrive transaction pooling.
- All queries relying on RLS session context must use a cache-disabled Hyperdrive binding.
- A new `pg.Client` is created per Worker invocation; Hyperdrive owns the origin connection pool.

## Security boundary

All requests are untrusted. The API will enforce identity, role and institution/resource scope on the server. Frontend navigation and hidden controls are never authorization. Do not add real student records or credentials to this repository.

## Deployment status

- Neon PostgreSQL schema and restricted application role: provisioned and verified.
- Cloudflare account: connected; no Hyperdrive configuration exists yet.
- Worker binding: conditionally declared in `cloudflare.config.ts`; set `CLOUDFLARE_HYPERDRIVE_ID` after provisioning.
- Worker deployment and custom API domain: not yet completed.
- Student authentication and data routes: not yet implemented.

The `GET /health/ready` route returns HTTP 503 until the Hyperdrive binding is configured, then runs a harmless `SELECT 1` check. Never use the database owner role or enable Hyperdrive query caching for tenant-context transactions.
