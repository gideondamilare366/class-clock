# Class Clock API

The shared API for the separate student and administration frontends.

## Current status

The Worker API shell and PostgreSQL tenant foundation are implemented. The initial migration, RLS tests, and transaction-local tenant context are verified against a disposable PostgreSQL service in GitHub Actions.

The API does not yet expose authentication or student-data endpoints. Neon production and validation branches are provisioned and the schema plus runtime hardening migrations are applied. Cloudflare Hyperdrive configurations and the Worker deployment are still pending.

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

## Hyperdrive deployment setup

Create two separate Cloudflare Hyperdrive configurations. Never point a preview Worker at the production branch.

| Configuration | Neon branch | Cloudflare caching |
| --- | --- | --- |
| `class-clock-validation` | Validation branch | Disabled |
| `class-clock-production` | Production branch | Disabled |

For each configuration, use the Neon **direct endpoint hostname** (not the Neon pooler hostname), database `neondb`, role `class_clock_app`, port `5432`, and PostgreSQL TLS mode `require`. Obtain the role password from Neon and enter it directly in Cloudflare's Hyperdrive form. Do not commit it, paste it into GitHub, or place it in a frontend environment variable. Hyperdrive performs its own connection pooling, so do not use the Neon pooled hostname.

In Cloudflare Workers Builds, set these non-secret build variables for the backend project:

- `CF_HYPERDRIVE_PREVIEW_ID`: the ID of `class-clock-validation`.
- `CF_HYPERDRIVE_PRODUCTION_ID`: the ID of `class-clock-production`.

The typed `cloudflare.config.ts` selects the validation binding for Worker Previews and the production binding for production builds. If an ID is absent, the Worker is built without that binding and `/ready` correctly returns HTTP 503.

## Deployment status

- Neon production and validation branches: provisioned, schema migrations applied, runtime grants hardened.
- Cloudflare Hyperdrive: not yet provisioned.
- Cloudflare Worker deployment: not yet deployed.
- Custom domain and frontend API integration: not yet configured.
- No database password or production secret is stored in the repository.
