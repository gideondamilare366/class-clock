# Class Clock API

The shared API for the separate student and administration frontends.

## Current status

The Worker API shell and PostgreSQL tenant foundation are implemented. The initial migration, RLS tests, and transaction-local tenant context are verified against a disposable PostgreSQL service in GitHub Actions.

The API does not yet expose authentication, student-data endpoints, or production database access. A real Neon database and Cloudflare Hyperdrive binding still need to be provisioned and verified.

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

For the PostgreSQL integration tests, provide a disposable local database through `TEST_DATABASE_URL` and apply migrations in order: `migrations/0001_initial.sql`, then `migrations/0002_harden_runtime_privileges.sql`. The second migration removes accidental login-level grants, disables hard deletes for the runtime role, and forces RLS on every public application table.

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

No Neon database, Hyperdrive configuration, Worker deployment, custom domain, or production secret has been created. Provision these only after the schema, authentication model, and environment separation have been reviewed.
